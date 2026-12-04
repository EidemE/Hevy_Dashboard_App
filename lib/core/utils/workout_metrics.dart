import '../models/exercise.dart';
import '../models/set.dart';
import '../models/workout.dart';
import 'exercise_utils.dart';

/// Calculs partagés par le dashboard, les stats mensuelles et les stats par exercice.
class WorkoutMetrics {
  WorkoutMetrics._();

  /// Série de travail : tout sauf l'échauffement (normale, échec, dégressive).
  static bool isWorkingSet(Set set) => set.type != SetType.warmup;

  /// Volume d'une série (poids × répétitions), comme dans Hevy.
  /// Exclut l'échauffement, les séries sans charge et l'assistance (poids négatif),
  /// qui n'est pas une charge soulevée.
  static double setVolume(Set set) {
    if (!isWorkingSet(set)) return 0;
    final double weight = set.weight ?? 0;
    if (weight <= 0 || set.repetitions <= 0) return 0;
    return weight * set.repetitions;
  }

  static double exerciseVolume(Exercise exercise) {
    if (ExerciseUtils.isAssisted(exercise.name)) return 0;
    return exercise.sets.fold<double>(0, (sum, set) => sum + setVolume(set));
  }

  static double workoutVolume(Workout workout) {
    return workout.exercises.fold<double>(0, (sum, e) => sum + exerciseVolume(e));
  }

  static double totalVolume(Iterable<Workout> workouts) {
    return workouts.fold<double>(0, (sum, w) => sum + workoutVolume(w));
  }

  /// Charge maximale des séries de travail, ou null si aucune série n'a de poids.
  static double? maxWorkingWeight(Exercise exercise) {
    double? max;
    for (final set in exercise.sets) {
      if (!isWorkingSet(set) || set.weight == null) continue;
      if (max == null || set.weight! > max) max = set.weight;
    }
    return max;
  }
}
