import 'weight_unit.dart';

/// Type de valeur d'une mensuration : détermine son unité d'affichage.
enum MetricKind { mass, percent, length }

/// Mensurations exportées par Hevy ("Exporter les mesures").
/// [csvKey] est le nom de colonne sans son suffixe d'unité.
enum BodyMetric {
  weight('weight', MetricKind.mass),
  bodyFat('fat', MetricKind.percent),
  neck('neck', MetricKind.length),
  shoulders('shoulder', MetricKind.length),
  chest('chest', MetricKind.length),
  leftBicep('left_bicep', MetricKind.length),
  rightBicep('right_bicep', MetricKind.length),
  leftForearm('left_forearm', MetricKind.length),
  rightForearm('right_forearm', MetricKind.length),
  abdomen('abdomen', MetricKind.length),
  waist('waist', MetricKind.length),
  hips('hips', MetricKind.length),
  leftThigh('left_thigh', MetricKind.length),
  rightThigh('right_thigh', MetricKind.length),
  leftCalf('left_calf', MetricKind.length),
  rightCalf('right_calf', MetricKind.length);

  final String csvKey;
  final MetricKind kind;
  const BodyMetric(this.csvKey, this.kind);
}

enum LengthUnit {
  cm('cm'),
  inch('in');

  final String label;
  const LengthUnit(this.label);

  static LengthUnit fromStorageValue(String? value) =>
      value == LengthUnit.inch.name ? LengthUnit.inch : LengthUnit.cm;
}

class Measurement {
  final DateTime date;
  final Map<BodyMetric, double> values;

  const Measurement({required this.date, required this.values});

  double? operator [](BodyMetric metric) => values[metric];

  Map<String, dynamic> toJson() => {
        'date': date.toIso8601String(),
        'values': {
          for (final entry in values.entries) entry.key.name: entry.value,
        },
      };

  factory Measurement.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> rawValues = json['values'] as Map<String, dynamic>;
    return Measurement(
      date: DateTime.parse(json['date'] as String),
      values: {
        for (final metric in BodyMetric.values)
          if (rawValues[metric.name] != null)
            metric: (rawValues[metric.name] as num).toDouble(),
      },
    );
  }
}

/// Un import de mesures : les valeurs gardent les unités de l'export.
class MeasurementData {
  final List<Measurement> measurements; // triées par date croissante
  final WeightUnit weightUnit;
  final LengthUnit lengthUnit;
  final DateTime importedAt;

  const MeasurementData({
    required this.measurements,
    required this.importedAt,
    this.weightUnit = WeightUnit.kg,
    this.lengthUnit = LengthUnit.cm,
  });

  String unitLabel(BodyMetric metric) {
    switch (metric.kind) {
      case MetricKind.mass:
        return weightUnit.name;
      case MetricKind.percent:
        return '%';
      case MetricKind.length:
        return lengthUnit.label;
    }
  }

  Map<String, dynamic> toJson() => {
        'measurements': measurements.map((m) => m.toJson()).toList(),
        'weightUnit': weightUnit.name,
        'lengthUnit': lengthUnit.name,
        'importedAt': importedAt.toIso8601String(),
      };

  factory MeasurementData.fromJson(Map<String, dynamic> json) => MeasurementData(
        measurements: (json['measurements'] as List<dynamic>)
            .map((m) => Measurement.fromJson(m as Map<String, dynamic>))
            .toList(),
        weightUnit: WeightUnitParsing.fromStorageValue(json['weightUnit'] as String?),
        lengthUnit: LengthUnit.fromStorageValue(json['lengthUnit'] as String?),
        importedAt: DateTime.parse(json['importedAt'] as String),
      );
}
