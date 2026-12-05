import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:hevy_dashboard_app/features/exercises/widgets/exercise_chart_card.dart';
import 'package:hevy_dashboard_app/features/import/providers/import_provider.dart';
import 'package:hevy_dashboard_app/l10n/app_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevy_dashboard_app/core/models/csv_data.dart';
import 'package:hevy_dashboard_app/core/models/exercise.dart';
import 'package:hevy_dashboard_app/core/models/measurement.dart';
import 'package:hevy_dashboard_app/core/models/set.dart';
import 'package:hevy_dashboard_app/core/models/weight_unit.dart';
import 'package:hevy_dashboard_app/core/models/workout.dart';
import 'package:hevy_dashboard_app/core/services/stats_service.dart';
import 'package:hevy_dashboard_app/core/utils/load_model.dart';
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

MeasurementData _weights(
  Map<DateTime, double> weights, {
  WeightUnit unit = WeightUnit.kg,
}) => MeasurementData(
  importedAt: DateTime(2026),
  weightUnit: unit,
  measurements: [
    for (final e in weights.entries)
      Measurement(date: e.key, values: {BodyMetric.weight: e.value}),
  ]..sort((a, b) => a.date.compareTo(b.date)),
);

void main() {
  final workouts = <CsvData>[
    CsvData(
      importedAt: DateTime(2026),
      workouts: <Workout>[
        _workout(DateTime(2025, 1, 10, 12), 'Tractions', [_set(null, 8)]),
        _workout(DateTime(2025, 6, 10, 12), 'Dips Torse (Lesté)', [
          _set(10, 6),
        ]),
        _workout(DateTime(2025, 12, 1, 12), 'Traction (Assistée)', [
          _set(-20, 8),
        ]),
        _workout(DateTime(2025, 12, 1, 12), 'Planche', [_set(null, 0)]),
        _workout(DateTime(2025, 12, 1, 12), 'Curl', [_set(20, 10)]),
      ],
    ),
  ];

  group('BodyweightTimeline', () {
    final timeline = BodyweightTimeline.fromMeasurements(
      _weights({DateTime(2025, 5, 15): 67, DateTime(2025, 11, 25): 64}),
      WeightUnit.kg,
    )!;

    test('avant la première pesée : la pesée la plus ancienne', () {
      expect(timeline.at(DateTime(2024, 1, 1)), 67);
    });

    test('ensuite : la dernière pesée connue à la date de la séance', () {
      expect(timeline.at(DateTime(2025, 5, 15, 12)), 67); // même jour
      expect(timeline.at(DateTime(2025, 11, 24)), 67);
      expect(timeline.at(DateTime(2025, 11, 25, 18)), 64);
      expect(timeline.at(DateTime(2027, 1, 1)), 64);
    });

    test('sans pesée : pas de timeline', () {
      expect(BodyweightTimeline.fromMeasurements(null, WeightUnit.kg), isNull);
      expect(
        BodyweightTimeline.fromMeasurements(
          MeasurementData(
            importedAt: DateTime(2026),
            measurements: [
              Measurement(date: DateTime(2025), values: {BodyMetric.waist: 80}),
            ],
          ),
          WeightUnit.kg,
        ),
        isNull,
      );
    });

    test('convertit les mesures en lb vers l\'unité des séances (kg)', () {
      final lb = BodyweightTimeline.fromMeasurements(
        _weights({DateTime(2025): 150}, unit: WeightUnit.lb),
        WeightUnit.kg,
      )!;
      expect(lb.at(DateTime(2025, 6)), closeTo(68.04, 0.01));
    });
  });

  group('LoadModel', () {
    final load = LoadModel.build(
      workouts,
      _weights({DateTime(2025, 5, 15): 67, DateTime(2025, 11, 25): 64}),
    );

    test('exercices au poids du corps : sans charge, lestés et assistés', () {
      expect(load.isBodyweightExercise('Tractions'), isTrue);
      expect(load.isBodyweightExercise('Dips Torse (Lesté)'), isTrue);
      expect(load.isBodyweightExercise('Traction (Assistée)'), isTrue);
      expect(load.isBodyweightExercise('Curl'), isFalse);
    });

    test('charge effective = poids du corps + lest - assistance', () {
      expect(
        load.effectiveWeight('Tractions', _set(null, 8), DateTime(2025, 1, 10)),
        67,
      );
      expect(
        load.effectiveWeight(
          'Dips Torse (Lesté)',
          _set(10, 6),
          DateTime(2025, 6, 10),
        ),
        77,
      );
      expect(
        load.effectiveWeight(
          'Traction (Assistée)',
          _set(-20, 8),
          DateTime(2025, 12, 1),
        ),
        44,
      );
      expect(
        load.effectiveWeight('Curl', _set(20, 10), DateTime(2025, 12, 1)),
        20,
      );
      // pas de répétition (gainage, cardio) : pas de charge
      expect(
        load.effectiveWeight('Planche', _set(null, 0), DateTime(2025, 12, 1)),
        isNull,
      );
    });

    test('sans mesures : comportement actuel inchangé', () {
      final none = LoadModel.build(workouts, null);
      expect(none.usesBodyweight, isFalse);
      expect(
        none.effectiveWeight('Tractions', _set(null, 8), DateTime(2025)),
        isNull,
      );
      expect(
        none.effectiveWeight(
          'Traction (Assistée)',
          _set(-20, 8),
          DateTime(2025),
        ),
        -20,
      );
    });

    test('volume avec le poids du corps', () {
      final w = workouts.single.workouts;
      expect(WorkoutMetrics.workoutVolume(w[0], load), 67 * 8);
      expect(WorkoutMetrics.workoutVolume(w[1], load), 77 * 6);
      expect(WorkoutMetrics.workoutVolume(w[2], load), 44 * 8);
      expect(WorkoutMetrics.workoutVolume(w[3], load), 0);
      expect(WorkoutMetrics.workoutVolume(w[4], load), 200);
      // sans mesures : seules les charges réelles comptent
      expect(WorkoutMetrics.totalVolume(w, LoadModel.none), 10 * 6 + 200);
    });

    test('stats : max et dernier en charge effective', () {
      final stats = StatsService().calculateExerciseStats(workouts, load: load);
      final tractions = stats.firstWhere((s) => s.name == 'Tractions');
      expect(tractions.maxWeight, 67);
      expect(tractions.totalWeight, 67 * 8);
      expect(tractions.bodyweightIncluded, isTrue);
      final assisted = stats.firstWhere((s) => s.name == 'Traction (Assistée)');
      expect(assisted.maxWeight, 44);
      expect(
        stats.firstWhere((s) => s.name == 'Curl').bodyweightIncluded,
        isFalse,
      );
    });
  });

  group("Intégration", () {
    test(
      "le provider recalcule les stats quand les mesures arrivent ou disparaissent",
      () {
        final provider = ImportProvider()..setDataForTesting(workouts);
        String tractionsMax() => provider.exerciseStats
            .firstWhere((s) => s.name == "Tractions")
            .maxWeight
            .toString();
        expect(tractionsMax(), "0.0"); // système actuel
        provider.setBodyMeasurements(_weights({DateTime(2025, 5, 15): 67}));
        expect(tractionsMax(), "67.0");
        expect(provider.loadModel.usesBodyweight, isTrue);
        provider.setBodyMeasurements(null);
        expect(tractionsMax(), "0.0");
        expect(provider.loadModel.usesBodyweight, isFalse);
      },
    );

    testWidgets(
      "graphique : charge effective et répétitions pour un exercice au poids du corps",
      (tester) async {
        await initializeDateFormatting("fr_FR", null);
        final load = LoadModel.build(
          workouts,
          _weights({DateTime(2025, 1, 1): 70, DateTime(2025, 6, 1): 72}),
        );
        final data = <CsvData>[
          CsvData(
            importedAt: DateTime(2026),
            workouts: <Workout>[
              _workout(DateTime(2025, 2, 1), "Tractions", [_set(null, 8)]),
              _workout(DateTime(2025, 7, 1), "Tractions", [_set(null, 10)]),
            ],
          ),
        ];
        final stats = StatsService()
            .calculateExerciseStats(data, load: load)
            .single;
        await tester.pumpWidget(
          ChangeNotifierProvider<ImportProvider>(
            create: (_) => ImportProvider(),
            child: MaterialApp(
              locale: const Locale("fr"),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: ExerciseChartCard(
                    stats: stats,
                    csvData: data,
                    loadModel: load,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final bars = tester
            .widget<LineChart>(find.byType(LineChart))
            .data
            .lineBarsData;
        expect(bars.length, 2); // charge + répétitions
        expect(bars.first.spots.map((s) => s.y), <double>[70, 72]);
        expect(find.byIcon(Icons.accessibility_new), findsOneWidget);
      },
    );
  });
}
