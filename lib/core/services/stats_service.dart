import '../models/csv_data.dart';
import '../models/exercise_stats.dart';
import '../models/workout.dart';
import '../models/exercise.dart';
import '../utils/load_model.dart';
import '../utils/workout_metrics.dart';

class StatsService {
  // Stats aggregation
  /// [load] : avec des pesées importées, les exercices au poids du corps sont
  /// calculés en charge effective (poids du corps + lest - assistance).
  List<ExerciseStats> calculateExerciseStats(List<CsvData> csvDataList, {LoadModel? load}) {
    final LoadModel model = load ?? LoadModel.none;
    if (csvDataList.isEmpty) return [];

    final Map<String, _ExerciseAggregator> exerciseMap = {};

    for (final csvData in csvDataList) {
      for (final Workout workout in csvData.workouts) {
        for (final Exercise exercise in workout.exercises) {
          final aggregator = exerciseMap.putIfAbsent(
            exercise.name,
            () => _ExerciseAggregator(
              name: exercise.name,
              bodyweightIncluded: model.isBodyweightExercise(exercise.name),
            ),
          );

          aggregator.addExercise(exercise, workout.dateStart, model);
        }
      }
    }

    final List<ExerciseStats> statsList = exerciseMap.values
        .map((aggregator) => aggregator.toStats())
        .toList();

    statsList.sort((a, b) => b.totalWorkouts.compareTo(a.totalWorkouts));

    return statsList;
  }
}

class _ExerciseAggregator {
  final String name;
  double? maxWeight;
  double lastWeight = 0.0;
  int totalSets = 0;
  double totalWeight = 0.0;
  final Set<DateTime> workoutDates = {};
  DateTime? firstDate;
  DateTime? lastDate;
  DateTime? lastWeightDate;

  final bool bodyweightIncluded;

  _ExerciseAggregator({required this.name, required this.bodyweightIncluded});

  void addExercise(Exercise exercise, DateTime workoutDate, LoadModel load) {
    totalSets += exercise.sets.length;
    totalWeight += WorkoutMetrics.exerciseVolume(exercise, workoutDate, load);

    // Séries de travail uniquement (échec et dégressives comprises)
    final double? sessionMax = WorkoutMetrics.maxWorkingWeight(exercise, workoutDate, load);
    if (sessionMax != null) {
      if (maxWeight == null || sessionMax > maxWeight!) {
        maxWeight = sessionMax;
      }

      // "Dernier" = charge la plus lourde de la séance la plus récente
      if (lastWeightDate == null || workoutDate.isAfter(lastWeightDate!)) {
        lastWeight = sessionMax;
        lastWeightDate = workoutDate;
      } else if (workoutDate == lastWeightDate && sessionMax > lastWeight) {
        lastWeight = sessionMax;
      }
    }

    workoutDates.add(workoutDate);

    if (firstDate == null || workoutDate.isBefore(firstDate!)) {
      firstDate = workoutDate;
    }
    if (lastDate == null || workoutDate.isAfter(lastDate!)) {
      lastDate = workoutDate;
    }
  }

  ExerciseStats toStats() {
    return ExerciseStats(
      name: name,
      maxWeight: maxWeight ?? 0.0,
      lastWeight: lastWeight,
      lastWeightDate: lastWeightDate,
      totalSets: totalSets,
      totalWorkouts: workoutDates.length,
      firstPerformed: firstDate ?? DateTime.now(),
      lastPerformed: lastDate ?? DateTime.now(),
      totalWeight: totalWeight,
      bodyweightIncluded: bodyweightIncluded,
    );
  }
}
