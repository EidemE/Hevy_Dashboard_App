import 'package:csv/csv.dart';
import '../models/csv_data.dart';

enum CsvParseErrorType {
  emptyCsv,
  invalidHeaderCount,
  noDataRows,
  parseFailed,
}

class CsvParseException implements Exception {
  final CsvParseErrorType type;
  final Object? cause;

  CsvParseException(this.type, {this.cause});

  @override
  String toString() => 'CsvParseException($type)';
}

class CsvService {
  // Parser un fichier CSV depuis son contenu texte
  Future<List<CsvData>> parseCsv(String csvContent) async {
    try {
      // Convertir le CSV en liste de listes.
      // Les fins de ligne (\n, \r\n, \r) et le BOM UTF-8 sont gérés par le décodeur.
      // Pas de typage dynamique : les valeurs restent des chaînes et sont
      // converties explicitement lors du mapping (évite qu'un titre "123" devienne un int).
      final List<List<dynamic>> rows = const CsvDecoder(
        fieldDelimiter: ',',
        quoteCharacter: '"',
      ).convert(csvContent);

      if (rows.isEmpty) {
        throw CsvParseException(CsvParseErrorType.emptyCsv);
      }

      // La première ligne contient les en-têtes
      final List<String> headers = rows.first
          .map((dynamic e) => e.toString())
          .toList();
      if (headers.length != 14) {
        throw CsvParseException(CsvParseErrorType.invalidHeaderCount);
      }

      // Les autres lignes contiennent les données
      final List<List<dynamic>> dataRows = rows.skip(1).toList();

      if (dataRows.isEmpty) {
        throw CsvParseException(CsvParseErrorType.noDataRows);
      }

      // Parser toutes les lignes en une seule fois
      final CsvData csvData = CsvData.fromCsv(headers, dataRows);

      return <CsvData>[csvData];
    } catch (e) {
      if (e is CsvParseException) {
        rethrow;
      }
      throw CsvParseException(CsvParseErrorType.parseFailed, cause: e);
    }
  }

  // Valider qu'au moins une séance exploitable a été trouvée
  // (le parseur ne crée jamais de séance ou d'exercice vide).
  bool validateCsvFormat(List<CsvData> data) {
    return data.isNotEmpty && data.first.workouts.isNotEmpty;
  }
}
