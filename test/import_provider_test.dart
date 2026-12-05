import 'dart:io';
import 'package:hevy_dashboard_app/core/models/measurement.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hevy_dashboard_app/core/models/csv_data.dart';
import 'package:hevy_dashboard_app/core/models/exercise.dart';
import 'package:hevy_dashboard_app/core/models/set.dart';
import 'package:hevy_dashboard_app/core/models/workout.dart';
import 'package:hevy_dashboard_app/features/import/providers/import_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('des données illisibles ne sont pas effacées du stockage', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'csv_data': '{pas du json',
    });

    final provider = ImportProvider();
    await provider.loadSavedData();

    expect(provider.errorType, ImportErrorType.savedDataCorrupted);
    expect(provider.hasData, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('csv_data'), '{pas du json');
  });

  test('les stats sont recalculées depuis les données au chargement', () async {
    final data = CsvData(
      importedAt: DateTime(2025, 6, 1),
      workouts: <Workout>[
        Workout(
          name: 'W',
          description: '',
          dateStart: DateTime(2025, 5, 1),
          dateEnd: DateTime(2025, 5, 1, 1),
          exercises: <Exercise>[
            Exercise(
              name: 'Curl',
              comment: '',
              sets: <Set>[
                Set(type: SetType.failure, repetitions: 5, weight: 50),
              ],
            ),
          ],
        ),
      ],
    );
    SharedPreferences.setMockInitialValues(<String, Object>{
      'csv_data': jsonEncode(<Object>[data.toJson()]),
      // Stats obsolètes calculées par une ancienne version
      'exercise_stats': jsonEncode(<Object>[]),
    });

    final provider = ImportProvider();
    await provider.loadSavedData();

    expect(provider.exerciseStats.single.maxWeight, 50);
    expect(provider.lastImportDate, DateTime(2025, 6, 1));
  });

  group("import et effacement concurrents", () {
    late Directory tmp;
    late String csvPath;

    setUp(() async {
      await initializeDateFormatting("fr_FR", null);
      await initializeDateFormatting("en_US", null);
      tmp = await Directory.systemTemp.createTemp("hevy_test");
      csvPath = "${tmp.path}/workouts.csv";
      await File(csvPath).writeAsString(
        '"title","start_time","end_time","description","exercise_title","superset_id","exercise_notes","set_index","set_type","weight_kg","reps","distance_km","duration_seconds","rpe"\n'
        '"A","4 déc. 2026, 11:46","4 déc. 2026, 12:47","","Curl",,"",0,"normal","12,5",10,,,"8,5"\n',
      );
    });

    tearDown(() => tmp.delete(recursive: true));

    test("virgule décimale acceptée (poids, RPE)", () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final provider = ImportProvider();
      await provider.importCsvFromPath(csvPath);
      final set =
          provider.data.single.workouts.single.exercises.single.sets.single;
      expect(set.weight, 12.5);
      expect(set.rpe, 8.5);
    });

    test(
      "effacer pendant un import : rien ne réapparaît (mémoire ni stockage)",
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final provider = ImportProvider();
        final importing = provider.importCsvFromPath(csvPath);
        await provider.clearData();
        await importing;
        expect(provider.hasData, isFalse);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString("csv_data"), isNull);
      },
    );

    test(
      "des mesures arrivées pendant l'import sont prises en compte",
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final provider = ImportProvider();
        final importing = provider.importCsvFromPath(
          csvPath.replaceAll("workouts", "missing"),
        );
        provider.setBodyMeasurements(
          MeasurementData(
            importedAt: DateTime(2026),
            measurements: [
              Measurement(
                date: DateTime(2025),
                values: {BodyMetric.weight: 70},
              ),
            ],
          ),
        );
        await importing; // échoue (fichier absent) : les données restent vides
        expect(provider.hasData, isFalse);
        await provider.importCsvFromPath(csvPath);
        expect(provider.loadModel.usesBodyweight, isTrue);
      },
    );
  });
}
