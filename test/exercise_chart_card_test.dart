import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevy_dashboard_app/core/models/csv_data.dart';
import 'package:hevy_dashboard_app/core/models/exercise.dart';
import 'package:hevy_dashboard_app/core/models/set.dart';
import 'package:hevy_dashboard_app/core/models/workout.dart';
import 'package:hevy_dashboard_app/core/services/stats_service.dart';
import 'package:hevy_dashboard_app/features/exercises/widgets/exercise_chart_card.dart';
import 'package:hevy_dashboard_app/features/import/providers/import_provider.dart';
import 'package:hevy_dashboard_app/l10n/app_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

Workout _workout(DateTime date, List<Set> sets, {String exercise = 'Curl'}) => Workout(
      name: 'W',
      description: '',
      dateStart: date,
      dateEnd: date.add(const Duration(hours: 1)),
      exercises: <Exercise>[Exercise(name: exercise, comment: '', sets: sets)],
    );

Set _set(double? kg, int reps, [SetType type = SetType.classic]) =>
    Set(type: type, repetitions: reps, weight: kg);

Future<void> _pumpCard(WidgetTester tester, List<Workout> workouts, {Size size = const Size(1200, 900)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final data = <CsvData>[CsvData(workouts: workouts, importedAt: DateTime.now())];
  final stats = StatsService().calculateExerciseStats(data).first;
  await tester.pumpWidget(
    ChangeNotifierProvider<ImportProvider>(
      create: (_) => ImportProvider(),
      child: MaterialApp(
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ExerciseChartCard(stats: stats, csvData: data),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

List<FlSpot> _spots(WidgetTester tester, [int bar = 0]) =>
    tester.widget<LineChart>(find.byType(LineChart)).data.lineBarsData[bar].spots;

void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr_FR', null);
    await initializeDateFormatting('en_US', null);
  });

  testWidgets('mobile : année en cours avec une seule séance -> tout l\'historique, filtre visible',
      (tester) async {
    final int y = DateTime.now().year;
    await _pumpCard(tester, <Workout>[
      _workout(DateTime(y - 1, 3, 1), <Set>[_set(20, 10)]),
      _workout(DateTime(y - 1, 4, 1), <Set>[_set(22, 10)]),
      _workout(DateTime(y - 1, 5, 1), <Set>[_set(24, 10)]),
      _workout(DateTime(y, 1, 2), <Set>[_set(26, 10)]),
    ], size: const Size(400, 900));

    expect(find.byType(DropdownButton<String>), findsOneWidget);
    expect(find.byType(LineChart), findsOneWidget);
    expect(_spots(tester).length, 4);
  });

  testWidgets('une année à une seule séance garde le filtre et le graphique', (tester) async {
    await _pumpCard(tester, <Workout>[
      _workout(DateTime(2024, 3, 1), <Set>[_set(20, 10)]),
      _workout(DateTime(2025, 3, 1), <Set>[_set(22, 10)]),
      _workout(DateTime(2025, 4, 1), <Set>[_set(24, 10)]),
    ]);

    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2024').last);
    await tester.pumpAndSettle();

    expect(find.byType(DropdownButton<String>), findsOneWidget);
    expect(find.byType(LineChart), findsOneWidget);
    expect(_spots(tester).length, 1);
    final chart = tester.widget<LineChart>(find.byType(LineChart)).data;
    expect(chart.minX < chart.maxX, isTrue);
    expect(chart.minY < chart.maxY, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('"Toutes" affiche tout l\'historique (plus de limite à 30)', (tester) async {
    await _pumpCard(tester, <Workout>[
      for (int i = 0; i < 40; i++) _workout(DateTime(2025, 1, 1).add(Duration(days: i * 3)), <Set>[_set(20.0 + i, 10)]),
    ]);
    expect(_spots(tester).length, 40);
  });

  testWidgets('une séance sans charge ne fait pas chuter la courbe à 0', (tester) async {
    await _pumpCard(tester, <Workout>[
      _workout(DateTime(2025, 3, 1), <Set>[_set(40, 10)]),
      _workout(DateTime(2025, 4, 1), <Set>[_set(null, 10)]),
      _workout(DateTime(2025, 5, 1), <Set>[_set(10, 12, SetType.warmup), _set(42, 10)]),
    ]);
    expect(_spots(tester).map((s) => s.y), <double>[40, 42]);
  });

  testWidgets('poids identiques : plage Y non nulle', (tester) async {
    await _pumpCard(tester, <Workout>[
      _workout(DateTime(2025, 3, 1), <Set>[_set(20, 10)]),
      _workout(DateTime(2025, 4, 1), <Set>[_set(20, 10)]),
    ]);
    final chart = tester.widget<LineChart>(find.byType(LineChart)).data;
    expect(chart.minY < 20 && chart.maxY > 20, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('deux séances le même jour restent distinctes', (tester) async {
    await _pumpCard(tester, <Workout>[
      _workout(DateTime(2025, 3, 1, 9), <Set>[_set(40, 10)]),
      _workout(DateTime(2025, 3, 1, 18), <Set>[_set(45, 10)]),
    ]);
    final spots = _spots(tester);
    expect(spots[0].x < spots[1].x, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('assisté : graphique double, assistance en négatif', (tester) async {
    await _pumpCard(tester, <Workout>[
      _workout(DateTime(2025, 3, 1), <Set>[_set(-30, 8)], exercise: 'Traction (Assistée)'),
      _workout(DateTime(2025, 4, 1), <Set>[_set(-20, 6)], exercise: 'Traction (Assistée)'),
    ]);
    expect(tester.widget<LineChart>(find.byType(LineChart)).data.lineBarsData.length, 2);
    expect(_spots(tester).map((s) => s.y), <double>[-30, -20]);
    expect(find.text('Progression poids & reps'), findsOneWidget);
  });
}
