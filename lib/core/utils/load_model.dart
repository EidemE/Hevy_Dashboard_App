import '../models/csv_data.dart';
import '../models/measurement.dart';
import '../models/set.dart' as model;
import '../models/weight_unit.dart';
import 'exercise_utils.dart';

/// Poids du corps au fil du temps, issu des mesures importées, exprimé dans
/// l'unité des séances.
class BodyweightTimeline {
  static const double _kgPerLb = 0.45359237;

  final List<(DateTime, double)> _weights; // triés par date croissante, non vide

  BodyweightTimeline._(this._weights);

  /// null si aucune pesée n'a été importée.
  static BodyweightTimeline? fromMeasurements(MeasurementData? data, WeightUnit workoutUnit) {
    if (data == null) return null;
    final List<(DateTime, double)> weights = [
      for (final m in data.measurements)
        if (m[BodyMetric.weight] != null && m[BodyMetric.weight]! > 0)
          (m.date, _convert(m[BodyMetric.weight]!, data.weightUnit, workoutUnit)),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return weights.isEmpty ? null : BodyweightTimeline._(weights);
  }

  static double _convert(double value, WeightUnit from, WeightUnit to) {
    if (from == to) return value;
    return from == WeightUnit.lb ? value * _kgPerLb : value / _kgPerLb;
  }

  /// Dernière pesée connue à [date]. Avant la première pesée, la plus ancienne
  /// s'applique (elle couvre le début des enregistrements).
  double at(DateTime date) {
    double weight = _weights.first.$2;
    for (final (DateTime measuredAt, double value) in _weights) {
      if (measuredAt.isAfter(date)) break;
      weight = value;
    }
    return weight;
  }
}

/// Règles de charge d'une série : avec des pesées importées, les exercices au
/// poids du corps (sans charge, lestés, assistés) comptent 100 % du poids du
/// corps à la date de la séance. Sans pesée, seules les charges saisies comptent.
class LoadModel {
  final BodyweightTimeline? bodyweight;
  final Set<String> _bodyweightExercises;

  LoadModel._(this.bodyweight, this._bodyweightExercises);

  /// Aucune pesée : comportement historique.
  static final LoadModel none = LoadModel._(null, const {});

  factory LoadModel.build(List<CsvData> data, MeasurementData? measurements) {
    final WeightUnit unit = data.isNotEmpty ? data.first.weightUnit : WeightUnit.kg;
    final BodyweightTimeline? timeline = BodyweightTimeline.fromMeasurements(measurements, unit);
    if (timeline == null) return none;

    // Exercice au poids du corps : lesté / assisté, ou jamais chargé dans l'historique
    final Set<String> names = {};
    final Set<String> loaded = {};
    for (final csv in data) {
      for (final workout in csv.workouts) {
        for (final exercise in workout.exercises) {
          names.add(exercise.name);
          if (exercise.sets.any((s) => s.type != model.SetType.warmup && (s.weight ?? 0) != 0)) {
            loaded.add(exercise.name);
          }
        }
      }
    }
    final Set<String> bodyweightExercises = {
      for (final name in names)
        if (ExerciseUtils.isDualChart(name) || !loaded.contains(name)) name,
    };
    return LoadModel._(timeline, bodyweightExercises);
  }

  bool get usesBodyweight => bodyweight != null;

  bool isBodyweightExercise(String exerciseName) =>
      usesBodyweight && _bodyweightExercises.contains(exerciseName);

  /// Charge d'une série pour le max, les courbes et le volume.
  /// Exercice au poids du corps avec pesées : poids du corps + lest - assistance
  /// (null sans répétition : gainage, cardio). Sinon : la charge saisie.
  double? effectiveWeight(String exerciseName, model.Set set, DateTime date) {
    if (!isBodyweightExercise(exerciseName)) return set.weight;
    if (set.repetitions <= 0) return null;
    return bodyweight!.at(date) + (set.weight ?? 0);
  }
}
