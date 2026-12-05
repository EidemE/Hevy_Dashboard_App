import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevy_dashboard_app/core/models/measurement.dart';
import 'package:hevy_dashboard_app/core/models/weight_unit.dart';
import 'package:hevy_dashboard_app/core/services/measurement_csv_service.dart';
import 'package:hevy_dashboard_app/features/measurements/measurements_page.dart';
import 'package:hevy_dashboard_app/features/measurements/providers/measurement_provider.dart';
import 'package:hevy_dashboard_app/l10n/app_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _header =
    '"date","weight_kg","fat_percent","neck_cm","shoulder_cm","chest_cm","left_bicep_cm","right_bicep_cm","left_forearm_cm","right_forearm_cm","abdomen_cm","waist_cm","hips_cm","left_thigh_cm","right_thigh_cm","left_calf_cm","right_calf_cm"';

// Même forme qu'un export Hevy réel : poids seul, autres colonnes vides
const String _weightOnly = '$_header\n'
    '"15 mai 2025, 00:00",70,,,,,,,,,,,,,,,\n'
    '"25 nov. 2025, 00:00",68,,,,,,,,,,,,,,,\n'
    '"17 avr. 2026, 00:00",66.5,,,,,,,,,,,,,,,\n';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr_FR', null);
    await initializeDateFormatting('en_US', null);
  });

  group('MeasurementCsvService', () {
    test('parse un export Hevy (poids seul, dates FR)', () async {
      final data = await MeasurementCsvService().parseCsv(_weightOnly);
      expect(data.measurements.length, 3);
      expect(data.measurements.first.date, DateTime(2025, 5, 15));
      expect(data.measurements.map((m) => m[BodyMetric.weight]), <double>[70, 68, 66.5]);
      expect(data.measurements.first.values.keys, <BodyMetric>[BodyMetric.weight]);
      expect(data.weightUnit, WeightUnit.kg);
      expect(data.lengthUnit, LengthUnit.cm);
    });

    test('colonnes lues par nom, ordre libre, unités impériales, colonne inconnue ignorée', () async {
      const csv = '"date","waist_in","new_column","weight_lbs","fat_percent"\n'
          '"4 Dec 2026, 00:00",32,abc,150,18.5\n'
          '"1 Jan 2026, 00:00",33,,155,\n';
      final data = await MeasurementCsvService().parseCsv(csv);
      expect(data.weightUnit, WeightUnit.lb);
      expect(data.lengthUnit, LengthUnit.inch);
      expect(data.unitLabel(BodyMetric.waist), 'in');
      // trié par date croissante
      expect(data.measurements.first[BodyMetric.weight], 155);
      expect(data.measurements.last[BodyMetric.bodyFat], 18.5);
      expect(data.measurements.first[BodyMetric.bodyFat], isNull);
    });

    test('rejette un export d\'entraînements', () async {
      const csv = '"title","start_time","end_time","description","exercise_title","superset_id","exercise_notes","set_index","set_type","weight_kg","reps","distance_km","duration_seconds","rpe"\n'
          '"A","4 déc. 2026, 11:46","4 déc. 2026, 12:47","","Curl",,"",0,"normal",20,10,,,\n';
      expect(
        () => MeasurementCsvService().parseCsv(csv),
        throwsA(isA<MeasurementCsvParseException>()
            .having((e) => e.type, 'type', MeasurementCsvParseErrorType.notMeasurement)),
      );
    });

    test('rejette un export sans valeur', () async {
      expect(
        () => MeasurementCsvService().parseCsv('$_header\n"15 mai 2025, 00:00",,,,,,,,,,,,,,,,\n'),
        throwsA(isA<MeasurementCsvParseException>()
            .having((e) => e.type, 'type', MeasurementCsvParseErrorType.noDataRows)),
      );
    });

    test('aller-retour JSON', () async {
      final data = await MeasurementCsvService().parseCsv(_weightOnly);
      final back = MeasurementData.fromJson(jsonDecode(jsonEncode(data.toJson())) as Map<String, dynamic>);
      expect(back.measurements.map((m) => m[BodyMetric.weight]), <double>[70, 68, 66.5]);
      expect(back.importedAt, data.importedAt);
    });
  });

  group('MeasurementProvider', () {
    test('des mesures illisibles ne sont pas effacées du stockage', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{'measurement_data': '{pas du json'});
      final provider = MeasurementProvider();
      await provider.loadSavedData();
      expect(provider.errorType, MeasurementImportErrorType.savedDataCorrupted);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('measurement_data'), '{pas du json');
    });

    test('la date d\'import est restaurée au chargement', () async {
      final data = await MeasurementCsvService().parseCsv(_weightOnly);
      SharedPreferences.setMockInitialValues(<String, Object>{
        'measurement_data': jsonEncode(data.toJson()),
      });
      final provider = MeasurementProvider();
      await provider.loadSavedData();
      expect(provider.measurements.length, 3);
      expect(provider.lastImportDate, data.importedAt);
    });
  });

  testWidgets('page : valeurs traduites, graphique du poids avec filtre par année', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final data = await MeasurementCsvService().parseCsv(_weightOnly);
    final provider = MeasurementProvider()..setDataForTesting(data);
    await tester.pumpWidget(
      ChangeNotifierProvider<MeasurementProvider>.value(
        value: provider,
        child: MaterialApp(
          locale: const Locale('fr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const MeasurementsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('3 mesures importées'), findsOneWidget); // pas de "#" littéral
    expect(find.text('Poids'), findsWidgets);
    expect(find.text('66.5 kg'), findsOneWidget);
    expect(find.byType(LineChart), findsOneWidget);
    expect(find.byType(DropdownButton<String>), findsOneWidget); // 2025 + 2026
    expect(tester.widget<LineChart>(find.byType(LineChart)).data.lineBarsData.single.spots.length, 3);
    expect(tester.takeException(), isNull);
  });
}
