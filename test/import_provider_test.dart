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
    SharedPreferences.setMockInitialValues(<String, Object>{'csv_data': '{pas du json'});

    final provider = ImportProvider();
    await provider.loadSavedData();

    expect(provider.errorType, ImportErrorType.savedDataCorrupted);
    expect(provider.hasData, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('csv_data'), '{pas du json');
  });

  test('les stats sont recalculées depuis les données au chargement', () async {
    final data = CsvData(importedAt: DateTime(2025, 6, 1), workouts: <Workout>[
      Workout(
        name: 'W',
        description: '',
        dateStart: DateTime(2025, 5, 1),
        dateEnd: DateTime(2025, 5, 1, 1),
        exercises: <Exercise>[
          Exercise(name: 'Curl', comment: '', sets: <Set>[
            Set(type: SetType.failure, repetitions: 5, weight: 50),
          ]),
        ],
      ),
    ]);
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
}
