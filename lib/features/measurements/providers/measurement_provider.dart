import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';
import '../../../core/models/measurement.dart';
import '../../../core/services/measurement_csv_service.dart';
import '../../../core/services/storage_service.dart';

enum MeasurementImportErrorType {
  savedDataCorrupted,
  notMeasurement,
  emptyCsv,
  noData,
  readFile,
  invalidFilePath,
  generic,
}

class MeasurementImportException implements Exception {
  final MeasurementImportErrorType type;

  MeasurementImportException(this.type);

  @override
  String toString() => 'MeasurementImportException($type)';
}

class MeasurementProvider extends ChangeNotifier {
  final MeasurementCsvService _csvService = MeasurementCsvService();
  final StorageService _storageService = StorageService();

  MeasurementData? _data;
  bool _isLoading = false;
  MeasurementImportErrorType? _errorType;
  // Un chargement lancé avant un import ne doit pas écraser les données importées
  int _importGeneration = 0;
  int _lastClearGeneration = 0;

  MeasurementData? get data => _data;
  List<Measurement> get measurements => _data?.measurements ?? const [];
  bool get isLoading => _isLoading;
  MeasurementImportErrorType? get errorType => _errorType;
  DateTime? get lastImportDate => _data?.importedAt;
  bool get hasData => measurements.isNotEmpty;

  @visibleForTesting
  void setDataForTesting(MeasurementData? data) {
    _data = data;
    notifyListeners();
  }

  Future<void> loadSavedData() async {
    final int generation = _importGeneration;
    _isLoading = true;
    _errorType = null;
    notifyListeners();

    try {
      final MeasurementData? data = await _storageService.loadMeasurementData();
      if (generation != _importGeneration) return;
      _data = data;
    } catch (e) {
      // Ne jamais effacer le stockage ici : un nouvel import écrasera les données illisibles
      debugPrint('Erreur lors du chargement des mesures: $e');
      if (generation == _importGeneration) {
        _errorType = MeasurementImportErrorType.savedDataCorrupted;
        _data = null;
      }
    } finally {
      if (generation == _importGeneration) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> importCsv() async {
    final PlatformFile? file;
    try {
      file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: <String>['csv'],
      );
    } catch (e) {
      debugPrint('Erreur lors de la sélection du fichier: $e');
      _errorType = MeasurementImportErrorType.readFile;
      notifyListeners();
      return;
    }

    if (file == null) return; // L'utilisateur a annulé

    final PlatformFile pickedFile = file;
    await _runImport(() async {
      try {
        return await pickedFile.readAsBytes();
      } catch (_) {
        throw MeasurementImportException(MeasurementImportErrorType.readFile);
      }
    });
  }

  Future<void> importCsvFromPath(String filePath) async {
    await _runImport(() async {
      if (filePath.trim().isEmpty) {
        throw MeasurementImportException(MeasurementImportErrorType.invalidFilePath);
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
      final MeasurementData parsed = await _csvService.parseCsv(csvContent);
      await _storageService.saveMeasurementData(parsed);
      // Mesures effacées pendant l'import : annuler l'écriture
      if (_lastClearGeneration > generation) {
        await _storageService.clearMeasurementData();
        return;
      }
      if (generation != _importGeneration) return; // un import plus récent l'emporte
      _data = parsed;
    } catch (e) {
      debugPrint('Erreur lors de l\'import des mesures: $e');
      _errorType = _mapException(e);
      // Les données existantes sont conservées en cas d'erreur
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> clearData() async {
    _lastClearGeneration = ++_importGeneration;
    _isLoading = true;
    notifyListeners();

    try {
      await _storageService.clearMeasurementData();
      _data = null;
      _errorType = null;
    } catch (e) {
      _errorType = MeasurementImportErrorType.generic;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void clearError() {
    _errorType = null;
    notifyListeners();
  }

  MeasurementImportErrorType _mapException(Object error) {
    if (error is MeasurementImportException) return error.type;
    if (error is FileSystemException || error is FormatException) {
      return MeasurementImportErrorType.readFile;
    }
    if (error is MeasurementCsvParseException) {
      switch (error.type) {
        case MeasurementCsvParseErrorType.emptyCsv:
          return MeasurementImportErrorType.emptyCsv;
        case MeasurementCsvParseErrorType.notMeasurement:
          return MeasurementImportErrorType.notMeasurement;
        case MeasurementCsvParseErrorType.noDataRows:
          return MeasurementImportErrorType.noData;
        case MeasurementCsvParseErrorType.parseFailed:
          return MeasurementImportErrorType.generic;
      }
    }
    return MeasurementImportErrorType.generic;
  }
}
