import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';
import '../../../core/models/csv_data.dart';
import '../../../core/models/exercise_stats.dart';
import '../../../core/models/measurement.dart';
import '../../../core/models/weight_unit.dart';
import '../../../core/services/csv_service.dart';
import '../../../core/services/stats_service.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/utils/load_model.dart';
import '../../../l10n/app_localizations.dart';

enum ImportErrorType {
  savedDataCorrupted,
  notHevy,
  emptyCsv,
  noData,
  invalidFormat,
  readFile,
  invalidFilePath,
  generic,
}

class ImportException implements Exception {
  final ImportErrorType type;

  ImportException(this.type);

  @override
  String toString() => 'ImportException($type)';
}

class ImportProvider extends ChangeNotifier {
  final CsvService _csvService = CsvService();
  final StatsService _statsService = StatsService();
  final StorageService _storageService = StorageService();

  List<CsvData> _data = [];
  List<ExerciseStats> _exerciseStats = [];
  // Pesées importées (page Mesures) : charge effective des exercices au poids du corps
  MeasurementData? _bodyMeasurements;
  LoadModel _loadModel = LoadModel.none;
  bool _isLoading = false;
  ImportErrorType? _errorType;
  DateTime? _lastImportDate;
  WeightUnit _weightUnit = WeightUnit.kg;

  List<CsvData> get data => _data;
  List<ExerciseStats> get exerciseStats => _exerciseStats;
  bool get isLoading => _isLoading;
  ImportErrorType? get errorType => _errorType;
  DateTime? get lastImportDate => _lastImportDate;
  bool get hasData => _data.isNotEmpty;
  WeightUnit get weightUnit => _weightUnit;
  LoadModel get loadModel => _loadModel;
  String get weightUnitLabel => _weightUnit.name;
  double get tonsDivisor => _weightUnit == WeightUnit.lb ? 2000.0 : 1000.0;
  /// Tonne métrique (kg) ou tonne courte US de 2000 lb, libellé traduit.
  String tonsUnitLabel(AppLocalizations l10n) =>
      _weightUnit == WeightUnit.lb ? l10n.shortTons : l10n.tons;

  void _setWeightUnit(WeightUnit unit) {
    _weightUnit = unit;
  }

  /// Calcule les stats (et le modèle de charge) de [data] avec les pesées connues.
  List<ExerciseStats> _computeStats(List<CsvData> data) {
    _loadModel = LoadModel.build(data, _bodyMeasurements);
    return _statsService.calculateExerciseStats(data, load: _loadModel);
  }

  /// Appelé quand les mesures changent (import, effacement, chargement) :
  /// sans pesée, le calcul historique s'applique.
  void setBodyMeasurements(MeasurementData? measurements) {
    if (identical(measurements, _bodyMeasurements)) return;
    _bodyMeasurements = measurements;
    _exerciseStats = _computeStats(_data);
    notifyListeners();
  }

  // Incrémenté à chaque import : un chargement lancé avant un import
  // ne doit pas écraser les données fraîchement importées.
  int _importGeneration = 0;
  int _lastClearGeneration = 0;

  @visibleForTesting
  void setDataForTesting(List<CsvData> data) {
    _data = data;
    _exerciseStats = _computeStats(data);
    _lastImportDate = data.isNotEmpty ? data.first.importedAt : null;
    _setWeightUnit(data.isNotEmpty ? data.first.weightUnit : WeightUnit.kg);
    notifyListeners();
  }

  // Charger les données au démarrage
  Future<void> loadSavedData() async {
    final int generation = _importGeneration;
    _isLoading = true;
    _errorType = null;
    notifyListeners();

    try {
      final List<CsvData> data = await _storageService.loadCsvData();
      final WeightUnit weightUnit = await _storageService.loadWeightUnit();
      if (generation != _importGeneration) return; // un import a eu lieu entre-temps

      _data = data;
      _setWeightUnit(weightUnit);
      // Recalculées depuis les données : les règles de calcul peuvent évoluer
      // entre deux versions sans imposer un réimport.
      _exerciseStats = _computeStats(_data);
      _lastImportDate = _data.isNotEmpty ? _data.first.importedAt : null;
    } catch (e) {
      // Ne jamais effacer le stockage ici : une erreur passagère ferait perdre
      // l'import de l'utilisateur. Un nouvel import écrasera les données illisibles.
      debugPrint('Erreur lors du chargement des données: $e');
      if (generation == _importGeneration) {
        _errorType = ImportErrorType.savedDataCorrupted;
        _data = [];
        _exerciseStats = [];
        _loadModel = LoadModel.none;
        _lastImportDate = null;
        _setWeightUnit(WeightUnit.kg);
      }
    } finally {
      if (generation == _importGeneration) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  // Importer un nouveau fichier CSV
  Future<void> importCsv() async {
    final PlatformFile? file;
    try {
      // Sélectionner le fichier
      file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: <String>['csv'],
      );
    } catch (e) {
      debugPrint('Erreur lors de la sélection du fichier: $e');
      _errorType = ImportErrorType.readFile;
      notifyListeners();
      return;
    }

    if (file == null) {
      return; // L'utilisateur a annulé
    }

    final PlatformFile pickedFile = file;
    await _runImport(() async {
      try {
        return await pickedFile.readAsBytes();
      } catch (_) {
        throw ImportException(ImportErrorType.readFile);
      }
    });
  }

  // Importer depuis un chemin de fichier (pour le partage Android)
  Future<void> importCsvFromPath(String filePath) async {
    await _runImport(() async {
      if (filePath.trim().isEmpty) {
        throw ImportException(ImportErrorType.invalidFilePath);
      }
      return File(filePath).readAsBytes();
    });
  }

  Future<void> _runImport(Future<Uint8List> Function() readBytes) async {
    final int generation = ++_importGeneration;
    _isLoading = true;
    _errorType = null;
    notifyListeners();

    try {
      final String csvContent = utf8.decode(await readBytes());

      // Parser le CSV
      final List<CsvData> parsedData = await _csvService.parseCsv(csvContent);

      // Valider les données
      if (!_csvService.validateCsvFormat(parsedData)) {
        throw ImportException(ImportErrorType.invalidFormat);
      }

      // Sauvegarder (écrase les données précédentes)
      await _storageService.saveCsvData(parsedData);
      await _storageService.saveWeightUnit(parsedData.first.weightUnit);

      // Données effacées pendant l'import : annuler l'écriture, ne rien remettre en mémoire
      if (_lastClearGeneration > generation) {
        await _storageService.clearCsvData();
        return;
      }
      if (generation != _importGeneration) return; // un import plus récent l'emporte

      _data = parsedData;
      _setWeightUnit(parsedData.first.weightUnit);
      _lastImportDate = parsedData.first.importedAt;
      _errorType = null;
    } catch (e) {
      debugPrint('Erreur technique lors de l\'importation: $e');
      _errorType = _mapImportException(e);
      // Ne pas effacer les données existantes en cas d'erreur :
      // _data reste inchangé pour conserver l'import précédent
    } finally {
      // Toujours recalculer depuis les données en mémoire et les pesées actuelles
      // (des mesures peuvent être arrivées pendant l'import)
      _exerciseStats = _computeStats(_data);
      _isLoading = false;
      notifyListeners();
    }
  }


  // Effacer toutes les données
  Future<void> clearData() async {
    _lastClearGeneration = ++_importGeneration; // invalide un chargement ou un import en cours
    _isLoading = true;
    notifyListeners();

    try {
      await _storageService.clearCsvData();
      _data = [];
      _exerciseStats = [];
      _loadModel = LoadModel.none;
      _lastImportDate = null;
      _setWeightUnit(WeightUnit.kg);
      _errorType = null;
    } catch (e) {
      _errorType = ImportErrorType.generic;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Effacer l'erreur
  void clearError() {
    _errorType = null;
    notifyListeners();
  }

  ImportErrorType _mapImportException(Object error) {
    if (error is ImportException) {
      return error.type;
    }
    if (error is FileSystemException || error is FormatException) {
      return ImportErrorType.readFile;
    }
    if (error is CsvParseException) {
      switch (error.type) {
        case CsvParseErrorType.emptyCsv:
          return ImportErrorType.emptyCsv;
        case CsvParseErrorType.invalidHeaderCount:
          return ImportErrorType.notHevy;
        case CsvParseErrorType.noDataRows:
          return ImportErrorType.noData;
        case CsvParseErrorType.parseFailed:
          return ImportErrorType.generic;
      }
    }
    return ImportErrorType.generic;
  }
}
