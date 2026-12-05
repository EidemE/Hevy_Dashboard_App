import '../models/exercise.dart';
import '../models/set.dart';
import '../models/workout.dart';
import 'exercise_utils.dart';
import 'load_model.dart';

/// Calculs partagés par le dashboard, les stats mensuelles et les stats par exercice.
/// [LoadModel] ajoute le poids du corps aux exercices concernés quand des
/// pesées ont été importées ; par défaut, seules les charges saisies comptent.
class WorkoutMetrics {
  WorkoutMetrics._();

  /// Série de travail : tout sauf l'échauffement (normale, échec, dégressive).
  static bool isWorkingSet(Set set) => set.type != SetType.warmup;

  /// Volume d'une série (charge × répétitions), comme dans Hevy.
  /// Exclut l'échauffement et les séries sans charge. Sans poids du corps,
  /// l'assistance (poids négatif) n'est pas une charge soulevée.
  static double setVolume(Set set, String exerciseName, DateTime date, [LoadModel? load]) {
    final LoadModel model = load ?? LoadModel.none;
    if (!isWorkingSet(set) || set.repetitions <= 0) return 0;
    if (!model.isBodyweightExercise(exerciseName) && ExerciseUtils.isAssisted(exerciseName)) {
      return 0;
    }
    final double weight = model.effectiveWeight(exerciseName, set, date) ?? 0;
    if (weight <= 0) return 0;
    return weight * set.repetitions;
  }

  static double exerciseVolume(Exercise exercise, DateTime date, [LoadModel? load]) {
    return exercise.sets.fold<double>(
      0,
      (sum, set) => sum + setVolume(set, exercise.name, date, load),
    );
  }

  static double workoutVolume(Workout workout, [LoadModel? load]) {
    return workout.exercises.fold<double>(
      0,
      (sum, e) => sum + exerciseVolume(e, workout.dateStart, load),
    );
  }

  static double totalVolume(Iterable<Workout> workouts, [LoadModel? load]) {
    return workouts.fold<double>(0, (sum, w) => sum + workoutVolume(w, load));
  }

  /// Charge maximale des séries de travail, ou null si aucune série n'a de charge.
  static double? maxWorkingWeight(Exercise exercise, DateTime date, [LoadModel? load]) {
    final LoadModel model = load ?? LoadModel.none;
    double? max;
    for (final set in exercise.sets) {
      if (!isWorkingSet(set)) continue;
      final double? weight = model.effectiveWeight(exercise.name, set, date);
      if (weight == null) continue;
      if (max == null || weight > max) max = weight;
    }
    return max;
  }
}
