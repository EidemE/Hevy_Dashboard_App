import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevy_dashboard_app/core/models/csv_data.dart';
import 'package:hevy_dashboard_app/core/models/exercise.dart';
import 'package:hevy_dashboard_app/core/models/set.dart';
import 'package:hevy_dashboard_app/core/models/workout.dart';
import 'package:hevy_dashboard_app/features/dashboard/monthly_stats_page.dart';
import 'package:hevy_dashboard_app/features/import/providers/import_provider.dart';
import 'package:hevy_dashboard_app/l10n/app_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

Workout _workout(DateTime date) => Workout(
      name: 'W',
      description: '',
      dateStart: date,
      dateEnd: date.add(const Duration(hours: 1)),
      exercises: <Exercise>[
        Exercise(name: 'Curl', comment: '', sets: <Set>[
          Set(type: SetType.classic, repetitions: 10, weight: 20),
        ]),
      ],
    );

Future<void> _pumpPage(WidgetTester tester, List<Workout> workouts) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final provider = ImportProvider()
    ..setDataForTesting(<CsvData>[CsvData(workouts: workouts, importedAt: DateTime(2026))]);
  await tester.pumpWidget(
    ChangeNotifierProvider<ImportProvider>.value(
      value: provider,
      child: MaterialApp(
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const MonthlyStatsPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

LineChartData _chart(WidgetTester tester) =>
    tester.widget<LineChart>(find.byType(LineChart)).data;

void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr_FR', null);
    await initializeDateFormatting('en_US', null);
  });

  testWidgets('filtre par année : année la plus récente par défaut, "Toutes" disponible',
      (tester) async {
    await _pumpPage(tester, <Workout>[
      _workout(DateTime(2025, 3, 10)),
      _workout(DateTime(2025, 11, 10)),
      _workout(DateTime(2026, 2, 10)),
      _workout(DateTime(2026, 4, 10)),
    ]);

    // 2026 : janvier (mois vide intermédiaire) → avril
    expect(_chart(tester).lineBarsData.single.spots.length, 4);

    await tester.tap(find.text('2026'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Toutes').last);
    await tester.pumpAndSettle();

    // mars 2025 → avril 2026
    expect(_chart(tester).lineBarsData.single.spots.length, 14);
    expect(tester.takeException(), isNull);
  });

  testWidgets('un seul mois de données : axe X non dégénéré', (tester) async {
    await _pumpPage(tester, <Workout>[_workout(DateTime(2026, 2, 10))]);
    final chart = _chart(tester);
    expect(chart.minX < chart.maxX, isTrue);
    expect(chart.maxY > 0, isTrue);
    expect(tester.takeException(), isNull);
  });
}
