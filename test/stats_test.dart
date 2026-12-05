import 'package:flutter_test/flutter_test.dart';
import 'package:hevy_dashboard_app/core/models/csv_data.dart';
import 'package:hevy_dashboard_app/core/models/exercise.dart';
import 'package:hevy_dashboard_app/core/models/set.dart';
import 'package:hevy_dashboard_app/core/models/workout.dart';
import 'package:hevy_dashboard_app/core/services/stats_service.dart';
import 'package:hevy_dashboard_app/core/utils/exercise_utils.dart';
import 'package:hevy_dashboard_app/core/utils/workout_metrics.dart';

Set _set(double? kg, int reps, [SetType type = SetType.classic]) =>
    Set(type: type, repetitions: reps, weight: kg);

Workout _workout(DateTime date, String exercise, List<Set> sets) => Workout(
      name: 'W',
      description: '',
      dateStart: date,
      dateEnd: date.add(const Duration(hours: 1)),
      exercises: <Exercise>[Exercise(name: exercise, comment: '', sets: sets)],
    );

void main() {
  group('ExerciseUtils', () {
    test('détecte lesté / assisté quelle que soit la casse et la forme', () {
      for (final name in <String>[
        'Dips Torse (Lesté)',
        'Extension Dos (Hyperextension Lestée)',
        'Pull Up (Weighted)',
      ]) {
        expect(ExerciseUtils.isWeighted(name), isTrue, reason: name);
        expect(ExerciseUtils.isAssisted(name), isFalse, reason: name);
      }
      for (final name in <String>[
        'Dips Torse (Assisté)',
        'Traction (Assistée)',
        'Pull Up (Assisted)',
      ]) {
        expect(ExerciseUtils.isAssisted(name), isTrue, reason: name);
        expect(ExerciseUtils.isWeighted(name), isFalse, reason: name);
      }
      expect(ExerciseUtils.isClassic('Développé Couché (Barre)'), isTrue);
    });
  });

  group('WorkoutMetrics', () {
    test('volume = poids × reps, hors échauffement, hors séries sans charge', () {
      final exercise = Exercise(name: 'Curl', comment: '', sets: <Set>[
        _set(10, 12, SetType.warmup), // exclu
        _set(20, 10), // 200
        _set(25, 8, SetType.failure), // 200
        _set(15, 10, SetType.drop), // 150
        _set(null, 10), // 0
      ]);
      expect(WorkoutMetrics.exerciseVolume(exercise, DateTime(2025)), 550);
    });

    test("l'assistance ne compte pas comme du volume", () {
      final exercise = Exercise(
        name: 'Dips Torse (Assisté)',
        comment: '',
        sets: <Set>[_set(-20, 10)],
      );
      expect(WorkoutMetrics.exerciseVolume(exercise, DateTime(2025)), 0);
    });
  });

  group('StatsService', () {
    test('le max inclut les séries échec et dégressives, pas l\'échauffement', () {
      final data = <CsvData>[
        CsvData(importedAt: DateTime(2025), workouts: <Workout>[
          _workout(DateTime(2025, 3, 1), 'Curl', <Set>[
            _set(60, 2, SetType.warmup),
            _set(40, 10),
            _set(50, 5, SetType.failure),
          ]),
        ]),
      ];
      final stats = StatsService().calculateExerciseStats(data).single;
      expect(stats.maxWeight, 50);
      expect(stats.totalWeight, 40 * 10 + 50 * 5);
    });

    test('"dernier" = charge la plus lourde de la séance la plus récente', () {
      final data = <CsvData>[
        CsvData(importedAt: DateTime(2025), workouts: <Workout>[
          _workout(DateTime(2025, 5, 1), 'Curl', <Set>[_set(30, 8), _set(25, 10)]),
          _workout(DateTime(2025, 3, 1), 'Curl', <Set>[_set(40, 8)]),
        ]),
      ];
      final stats = StatsService().calculateExerciseStats(data).single;
      expect(stats.lastWeight, 30);
      expect(stats.lastWeightDate, DateTime(2025, 5, 1));
      expect(stats.maxWeight, 40);
    });

    test('assisté : le max est la plus faible assistance', () {
      final data = <CsvData>[
        CsvData(importedAt: DateTime(2025), workouts: <Workout>[
          _workout(DateTime(2025, 3, 1), 'Traction (Assistée)', <Set>[_set(-30, 8)]),
          _workout(DateTime(2025, 4, 1), 'Traction (Assistée)', <Set>[_set(-15, 8)]),
        ]),
      ];
      expect(StatsService().calculateExerciseStats(data).single.maxWeight, -15);
    });
  });

  group('CsvData stockage', () {
    test('aller-retour JSON', () {
      final data = CsvData(importedAt: DateTime(2025), workouts: <Workout>[
        _workout(DateTime(2025, 3, 1), 'Traction (Assistée)', <Set>[_set(-30, 8)]),
      ]);
      final back = CsvData.fromJson(data.toJson());
      expect(back.workouts.single.exercises.single.sets.single.weight, -30);
    });

    test('migre les poids assistés stockés en positif (format v1)', () {
      final json = CsvData(importedAt: DateTime(2025), workouts: <Workout>[
        _workout(DateTime(2025, 3, 1), 'Traction (Assistée)', <Set>[_set(30, 8)]),
        _workout(DateTime(2025, 3, 2), 'Curl', <Set>[_set(30, 8)]),
      ]).toJson()
        ..remove('schemaVersion');
      final back = CsvData.fromJson(json);
      expect(back.workouts[0].exercises.single.sets.single.weight, -30);
      expect(back.workouts[1].exercises.single.sets.single.weight, 30);
    });
  });
}
