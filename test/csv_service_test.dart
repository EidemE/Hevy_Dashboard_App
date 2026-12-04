import 'package:flutter_test/flutter_test.dart';
import 'package:hevy_dashboard_app/core/models/set.dart';
import 'package:hevy_dashboard_app/core/models/weight_unit.dart';
import 'package:hevy_dashboard_app/core/services/csv_service.dart';
import 'package:intl/date_symbol_data_local.dart';

const String _header =
    '"title","start_time","end_time","description","exercise_title","superset_id","exercise_notes","set_index","set_type","weight_kg","reps","distance_km","duration_seconds","rpe"';

// Extrait synthétique au format d'un export Hevy récent (dates FR, note multi-lignes,
// exercice cardio sans répétitions, poids vides, RPE).
const List<String> _rows = <String>[
  '"Mix + marche","4 déc. 2026, 11:46","4 déc. 2026, 12:47","","Marche",,"",0,"normal",,,3.62,2700,',
  '"Mix + marche","4 déc. 2026, 11:46","4 déc. 2026, 12:47","","Tractions",0,"Note sur\nplusieurs lignes",0,"normal",,5,,,9',
  '"Mix + marche","4 déc. 2026, 11:46","4 déc. 2026, 12:47","","Tractions",0,"Note sur\nplusieurs lignes",1,"failure",,5,,,10',
  '"Push","1 févr. 2025, 11:25","1 févr. 2025, 12:25","Séance","Développé Couché (Haltère)",,"",0,"warmup",12.5,12,,,',
  '"Push","1 févr. 2025, 11:25","1 févr. 2025, 12:25","Séance","Développé Couché (Haltère)",,"",1,"normal",30,8,,,8.5',
  '"Legs","10 Jun 2025, 12:43","10 Jun 2025, 13:25","","Squat (Barbell)",,"",0,"normal",100,5,,,',
];

Future<void> _initLocales() async {
  // Identique à main.dart
  await initializeDateFormatting('fr_FR', null);
  await initializeDateFormatting('en_US', null);
}

void main() {
  setUpAll(_initLocales);

  group('CsvService.parseCsv', () {
    test('parse un export Hevy récent (LF)', () async {
      final String csv = '$_header\n${_rows.join('\n')}\n';
      final data = await CsvService().parseCsv(csv);
      final workouts = data.single.workouts;

      expect(CsvService().validateCsvFormat(data), isTrue);
      expect(data.single.weightUnit, WeightUnit.kg);
      expect(workouts.map((w) => w.name), <String>['Mix + marche', 'Push', 'Legs']);

      final mix = workouts[0];
      expect(mix.dateStart, DateTime(2026, 12, 4, 11, 46));
      expect(mix.dateEnd, DateTime(2026, 12, 4, 12, 47));
      // La marche (cardio, sans reps) est conservée avec 0 répétition
      expect(mix.exercises.map((e) => e.name), <String>['Marche', 'Tractions']);
      expect(mix.exercises.first.sets.single.repetitions, 0);
      final tractions = mix.exercises.last;
      expect(tractions.comment, 'Note sur\nplusieurs lignes');
      expect(tractions.sets.map((s) => s.type),
          <SetType>[SetType.classic, SetType.failure]);
      expect(tractions.sets.last.rpe, 10);
      expect(tractions.sets.first.weight, isNull);

      final push = workouts[1];
      expect(push.dateStart, DateTime(2025, 2, 1, 11, 25));
      expect(push.description, 'Séance');
      expect(push.exercises.single.sets.map((s) => s.weight), <double>[12.5, 30]);
      expect(push.exercises.single.sets.map((s) => s.repetitions), <int>[12, 8]);
      expect(push.exercises.single.sets.last.rpe, 8.5);

      expect(workouts[2].dateStart, DateTime(2025, 6, 10, 12, 43));
    });

    test('sépare deux séances consécutives portant le même titre', () async {
      const String csv = '$_header\n'
          '"Mix","16 nov. 2026, 11:49","16 nov. 2026, 12:49","","Curl",,"",0,"normal",20,10,,,\n'
          '"Mix","6 nov. 2026, 11:50","6 nov. 2026, 12:50","","Curl",,"",0,"normal",22,10,,,\n';
      final workouts = (await CsvService().parseCsv(csv)).single.workouts;
      expect(workouts.length, 2);
      expect(workouts.map((w) => w.dateStart.day), <int>[16, 6]);
      expect(workouts.map((w) => w.exercises.single.sets.single.weight), <double>[20, 22]);
    });

    test('poids d\'assistance négatifs pour les exercices assistés', () async {
      const String csv = '$_header\n'
          '"A","1 févr. 2025, 11:25","1 févr. 2025, 12:25","","Dips Torse (Assisté)",,"",0,"normal",20,8,,,\n'
          '"A","1 févr. 2025, 11:25","1 févr. 2025, 12:25","","Traction (Assistée)",,"",0,"normal",15,6,,,\n'
          '"A","1 févr. 2025, 11:25","1 févr. 2025, 12:25","","Dips Torse (Lesté)",,"",0,"normal",10,8,,,\n';
      final exercises = (await CsvService().parseCsv(csv)).single.workouts.single.exercises;
      expect(exercises.map((e) => e.sets.single.weight), <double>[-20, -15, 10]);
    });

    test('accepte CRLF et BOM UTF-8', () async {
      final String csv = '﻿$_header\r\n${_rows.join('\r\n')}\r\n';
      final data = await CsvService().parseCsv(csv);
      expect(data.single.workouts.length, 3);
      expect(CsvService().validateCsvFormat(data), isTrue);
    });

    test('détecte les lb', () async {
      final String csv =
          '${_header.replaceFirst('weight_kg', 'weight_lbs')}\n${_rows.join('\n')}';
      final data = await CsvService().parseCsv(csv);
      expect(data.single.weightUnit, WeightUnit.lb);
    });

    test('rejette un CSV vide', () async {
      expect(
        () => CsvService().parseCsv(''),
        throwsA(isA<CsvParseException>()
            .having((e) => e.type, 'type', CsvParseErrorType.emptyCsv)),
      );
    });

    test('rejette un CSV non Hevy', () async {
      expect(
        () => CsvService().parseCsv('a,b,c\n1,2,3\n'),
        throwsA(isA<CsvParseException>()
            .having((e) => e.type, 'type', CsvParseErrorType.invalidHeaderCount)),
      );
    });

    test('rejette un CSV sans données', () async {
      expect(
        () => CsvService().parseCsv('$_header\n'),
        throwsA(isA<CsvParseException>()
            .having((e) => e.type, 'type', CsvParseErrorType.noDataRows)),
      );
    });
  });
}
