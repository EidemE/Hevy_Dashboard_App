import 'package:intl/intl.dart';
import 'workout.dart';
import 'exercise.dart';
import 'set.dart';
import 'weight_unit.dart';
import '../utils/exercise_utils.dart';

class CsvData {
  /// Version du format stocké. v2 : poids d'assistance négatifs (exercices assistés).
  static const int schemaVersion = 2;

  final List<Workout> workouts;
  final DateTime importedAt;
  final WeightUnit weightUnit;

  CsvData({
    required this.workouts,
    required this.importedAt,
    this.weightUnit = WeightUnit.kg,
  });

  // JSON serialization
  Map<String, dynamic> toJson() {
    return {
      'workouts': workouts
          .map(
            (Workout workout) => {
              'name': workout.name,
              'description': workout.description,
              'dateStart': workout.dateStart.toIso8601String(),
              'dateEnd': workout.dateEnd.toIso8601String(),
              'exercises': workout.exercises
                  .map(
                    (Exercise exercise) => {
                      'name': exercise.name,
                      'comment': exercise.comment,
                      'sets': exercise.sets
                          .map(
                            (Set set) => {
                              'type': set.type.toString().split('.').last,
                              'repetitions': set.repetitions,
                              'weight': set.weight,
                              'rpe': set.rpe,
                            },
                          )
                          .toList(),
                    },
                  )
                  .toList(),
            },
          )
          .toList(),
      'importedAt': importedAt.toIso8601String(),
      'schemaVersion': schemaVersion,
      'weightUnit': weightUnit.name,
    };
  }

  // JSON parsing
  factory CsvData.fromJson(Map<String, dynamic> json) {
    final int storedVersion = (json['schemaVersion'] as num?)?.toInt() ?? 1;
    // v1 : la détection des exercices assistés ne fonctionnait pas, les poids
    // d'assistance étaient stockés en positif.
    final bool migrateAssisted = storedVersion < 2;
    return CsvData(
      workouts: (json['workouts'] as List<dynamic>).map((dynamic workoutJson) {
        final Map<String, dynamic> workoutMap =
            workoutJson as Map<String, dynamic>;
        return Workout(
          name: workoutMap['name'] as String,
          description: workoutMap['description'] as String,
          dateStart: DateTime.parse(workoutMap['dateStart'] as String),
          dateEnd: DateTime.parse(workoutMap['dateEnd'] as String),
          exercises: (workoutMap['exercises'] as List<dynamic>).map((
            dynamic exerciseJson,
          ) {
            final Map<String, dynamic> exerciseMap =
                exerciseJson as Map<String, dynamic>;
            final String exerciseName = exerciseMap['name'] as String;
            final bool negateWeights =
                migrateAssisted && ExerciseUtils.isAssisted(exerciseName);
            return Exercise(
              name: exerciseMap['name'] as String,
              comment: exerciseMap['comment'] as String,
              sets: (exerciseMap['sets'] as List<dynamic>).map((
                dynamic setJson,
              ) {
                final Map<String, dynamic> setMap =
                    setJson as Map<String, dynamic>;
                return Set(
                  type: SetType.values.firstWhere(
                    (SetType type) =>
                        type.toString().split('.').last == setMap['type'],
                  ),
                  repetitions: setMap['repetitions'] as int,
                  weight: _readStoredWeight(setMap['weight'], negate: negateWeights),
                  rpe: setMap['rpe'] != null ? (setMap['rpe'] as num).toDouble() : null,
                );
              }).toList(),
            );
          }).toList(),
        );
      }).toList(),
      importedAt: DateTime.parse(json['importedAt'] as String),
      weightUnit: WeightUnitParsing.fromStorageValue(json['weightUnit'] as String?),
    );
  }

  static double? _readStoredWeight(Object? raw, {required bool negate}) {
    if (raw == null) return null;
    final double weight = (raw as num).toDouble();
    return negate && weight > 0 ? -weight : weight;
  }

  // Date parsing (exports may vary by device language/locale)
  static DateTime _parseLocalizedDate(String dateStr) {
    final String raw = dateStr.trim();
    if (raw.isEmpty) {
      throw FormatException('Date vide');
    }

    final List<String> candidates = <String>{
      raw,
      raw.replaceAll('.', ''),
      raw.replaceAll(' at ', ', ').replaceAll(' à ', ', '),
    }.toList();

    for (final String candidate in candidates) {
      try {
        return DateTime.parse(candidate);
      } catch (_) {}
    }

    final List<String> locales = DateFormat.allLocalesWithSymbols();

    const List<String> patterns = <String>[
      'd MMM yyyy, HH:mm',
    ];

    for (final String candidate in candidates) {
      for (final String locale in locales) {
        for (final String pattern in patterns) {
          try {
            return DateFormat(pattern, locale).parseStrict(candidate);
          } catch (_) {}
        }
      }
    }

    throw FormatException('Format de date non supporté: $dateStr');
  }

  // CSV parsing
  factory CsvData.fromCsv(List<String> headers, List<List<dynamic>> dataRows) {
    final WeightUnit weightUnit = WeightUnitParsing.fromCsvWeightHeader(
      headers[9],
    );

    List<Workout> workouts = [];
    Workout? currentWorkout;
    // Une séance est identifiée par son titre ET son heure de début :
    // deux séances consécutives peuvent porter le même titre.
    String? currentWorkoutKey;

    for (final List<dynamic> row in dataRows) {
      if (row.length >= 14) {
        final String workoutKey = '${row[0]}\u0000${row[1]}';
        if (workoutKey != currentWorkoutKey) {
          if (currentWorkout != null && currentWorkout.exercises.isNotEmpty) {
            workouts.add(currentWorkout);
          }

          currentWorkoutKey = workoutKey;
          currentWorkout = Workout(
            name: row[0].toString(),
            description: row[3].toString(),
            dateStart: _parseLocalizedDate(row[1].toString()),
            dateEnd: _parseLocalizedDate(row[2].toString()),
            exercises: [],
          );
        }

        // Séries sans répétitions (cardio, gainage, marche du fermier...) :
        // conservées avec 0 répétition pour ne pas perdre la séance ni l'exercice.
        final int repetitions = int.tryParse(row[10].toString().trim()) ??
            double.tryParse(row[10].toString().trim())?.round() ??
            0;

        if (currentWorkout!.exercises.isEmpty || row[4].toString() != currentWorkout.exercises.last.name) {
          currentWorkout.exercises.add(
            Exercise(
              name: row[4].toString(),
              comment: row[6].toString(),
              sets: [],
            ),
          );
        }

        // Assisted weight normalization
        double? weight;
        final weightStr = row[9].toString().trim();
        if (weightStr.isNotEmpty) {
          weight = double.tryParse(weightStr);
          if (weight != null && weight != 0.0 && ExerciseUtils.isAssisted(currentWorkout.exercises.last.name)) {
            weight = -weight;
          }
        }

        final Set currentSet = Set(
          type: SetType.fromCsv(row[8].toString()),
          repetitions: repetitions,
          weight: weight,
          rpe: double.tryParse(row[13].toString()),
        );
        currentWorkout.exercises.last.sets.add(currentSet);
      }
    }

    if (currentWorkout != null && currentWorkout.exercises.isNotEmpty) {
      workouts.add(currentWorkout);
    }

    return CsvData(
      workouts: workouts,
      importedAt: DateTime.now(),
      weightUnit: weightUnit,
    );
  }
}
