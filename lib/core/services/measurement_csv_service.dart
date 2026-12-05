import 'package:csv/csv.dart';
import '../models/measurement.dart';
import '../models/weight_unit.dart';
import '../utils/hevy_date_parser.dart';

enum MeasurementCsvParseErrorType {
  emptyCsv,
  notMeasurement,
  noDataRows,
  parseFailed,
}

class MeasurementCsvParseException implements Exception {
  final MeasurementCsvParseErrorType type;
  final Object? cause;

  MeasurementCsvParseException(this.type, {this.cause});

  @override
  String toString() => 'MeasurementCsvParseException($type)';
}

/// Parse l'export "mesures" de Hevy : date,weight_kg,fat_percent,neck_cm,...
/// Les colonnes sont identifiées par leur nom (pas leur position) et leurs
/// unités par leur suffixe (_kg/_lbs, _cm/_in) : une colonne inconnue est ignorée.
class MeasurementCsvService {
  static const List<String> _unitSuffixes = ['_kg', '_lbs', '_lb', '_cm', '_in', '_percent'];

  Future<MeasurementData> parseCsv(String csvContent) async {
    try {
      final List<List<dynamic>> rows = const CsvDecoder(
        fieldDelimiter: ',',
        quoteCharacter: '"',
      ).convert(csvContent);

      if (rows.isEmpty) {
        throw MeasurementCsvParseException(MeasurementCsvParseErrorType.emptyCsv);
      }

      final List<String> headers =
          rows.first.map((dynamic h) => h.toString().trim().toLowerCase()).toList();
      final int dateIndex = headers.indexOf('date');

      WeightUnit weightUnit = WeightUnit.kg;
      LengthUnit lengthUnit = LengthUnit.cm;
      final Map<int, BodyMetric> columns = {};
      for (int i = 0; i < headers.length; i++) {
        final BodyMetric? metric = _metricForHeader(headers[i]);
        if (metric == null) continue;
        columns[i] = metric;
        if (metric.kind == MetricKind.mass &&
            (headers[i].endsWith('_lbs') || headers[i].endsWith('_lb'))) {
          weightUnit = WeightUnit.lb;
        }
        if (metric.kind == MetricKind.length && headers[i].endsWith('_in')) {
          lengthUnit = LengthUnit.inch;
        }
      }

      // Pas de colonne date ou aucune mensuration connue : pas un export de mesures
      if (dateIndex < 0 || columns.isEmpty) {
        throw MeasurementCsvParseException(MeasurementCsvParseErrorType.notMeasurement);
      }

      final List<Measurement> measurements = [];
      for (final List<dynamic> row in rows.skip(1)) {
        if (row.length <= dateIndex || row[dateIndex].toString().trim().isEmpty) continue;

        final Map<BodyMetric, double> values = {};
        columns.forEach((index, metric) {
          if (index >= row.length) return;
          final double? value = double.tryParse(row[index].toString().trim().replaceAll(',', '.'));
          if (value != null) values[metric] = value;
        });
        if (values.isEmpty) continue; // ligne sans aucune valeur

        measurements.add(Measurement(
          date: HevyDateParser.parse(row[dateIndex].toString()),
          values: values,
        ));
      }

      if (measurements.isEmpty) {
        throw MeasurementCsvParseException(MeasurementCsvParseErrorType.noDataRows);
      }

      measurements.sort((a, b) => a.date.compareTo(b.date));
      return MeasurementData(
        measurements: measurements,
        weightUnit: weightUnit,
        lengthUnit: lengthUnit,
        importedAt: DateTime.now(),
      );
    } catch (e) {
      if (e is MeasurementCsvParseException) rethrow;
      throw MeasurementCsvParseException(MeasurementCsvParseErrorType.parseFailed, cause: e);
    }
  }

  static BodyMetric? _metricForHeader(String header) {
    String key = header;
    for (final suffix in _unitSuffixes) {
      if (key.endsWith(suffix)) {
        key = key.substring(0, key.length - suffix.length);
        break;
      }
    }
    if (key == 'shoulders') key = 'shoulder';
    if (key == 'body_fat') key = 'fat';
    for (final metric in BodyMetric.values) {
      if (metric.csvKey == key) return metric;
    }
    return null;
  }
}
