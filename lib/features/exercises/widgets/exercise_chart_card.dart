import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:provider/provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/models/exercise_stats.dart';
import '../../../core/models/csv_data.dart';
import '../../../widgets/exercise_stats_header.dart';
import '../../../core/utils/exercise_utils.dart';
import '../../../core/utils/workout_metrics.dart';
import '../../import/providers/import_provider.dart';

enum _ChartKind { weight, reps, dual }

class ExerciseChartCard extends StatefulWidget {
  final ExerciseStats stats;
  final List<CsvData> csvData;
  final VoidCallback? onTap;

  const ExerciseChartCard({
    super.key,
    required this.stats,
    required this.csvData,
    this.onTap,
  });

  @override
  State<ExerciseChartCard> createState() => _ExerciseChartCardState();
}

class _ExerciseChartCardState extends State<ExerciseChartCard> {
  static const String _allYears = 'all';

  String? _selectedYear;
  bool _isMobile = false;

  // Historique mémoïsé : recalculé seulement si les données ou l'exercice changent.
  late _ChartKind _kind;
  late List<_ExerciseDataPoint> _points;
  late List<String> _availableYears;

  @override
  void initState() {
    super.initState();
    _computeHistory();
  }

  @override
  void didUpdateWidget(covariant ExerciseChartCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.csvData, widget.csvData) ||
        oldWidget.stats.name != widget.stats.name ||
        oldWidget.stats.maxWeight != widget.stats.maxWeight) {
      _computeHistory();
      if (_selectedYear != _allYears && !_availableYears.contains(_selectedYear)) {
        _selectedYear = _defaultYear();
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isMobile = MediaQuery.sizeOf(context).width < 600;
    _selectedYear ??= _defaultYear();
  }

  /// Sur mobile, l'année en cours si elle contient assez de points pour une courbe,
  /// sinon tout l'historique.
  String _defaultYear() {
    if (!_isMobile) return _allYears;
    final currentYear = DateTime.now().year.toString();
    final pointsThisYear = _points.where((p) => p.date.year.toString() == currentYear).length;
    return pointsThisYear >= 2 ? currentYear : _allYears;
  }

  String _weightUnitLabel(BuildContext context) {
    final provider = Provider.of<ImportProvider>(context, listen: false);
    return provider.weightUnitLabel;
  }

  void _computeHistory() {
    final String name = widget.stats.name;
    if (ExerciseUtils.isDualChart(name)) {
      _kind = _ChartKind.dual;
    } else if (widget.stats.maxWeight == 0) {
      _kind = _ChartKind.reps; // poids du corps
    } else {
      _kind = _ChartKind.weight;
    }

    final List<_ExerciseDataPoint> points = [];
    for (final csv in widget.csvData) {
      for (final workout in csv.workouts) {
        for (final exercise in workout.exercises) {
          if (exercise.name != name) continue;

          final workingSets = exercise.sets.where(WorkoutMetrics.isWorkingSet).toList();
          if (workingSets.isEmpty) continue;

          final double? maxWeight = WorkoutMetrics.maxWorkingWeight(exercise);
          int maxReps = 0;
          if (_kind == _ChartKind.dual) {
            // Répétitions réalisées à la charge (ou assistance) la plus favorable
            final double reference = maxWeight ?? 0;
            for (final set in workingSets) {
              if ((set.weight ?? 0) == reference && set.repetitions > maxReps) {
                maxReps = set.repetitions;
              }
            }
          } else {
            for (final set in workingSets) {
              if (set.repetitions > maxReps) maxReps = set.repetitions;
            }
          }

          final _ExerciseDataPoint point = _ExerciseDataPoint(
            date: workout.dateStart,
            // Pour lesté / assisté, une séance sans charge vaut 0 (poids du corps)
            maxWeight: _kind == _ChartKind.dual ? (maxWeight ?? 0) : maxWeight,
            maxReps: maxReps,
          );

          // Ne garder que les points qui ont une valeur pour le graphique affiché :
          // une séance sans charge ne doit pas faire chuter la courbe de poids à 0.
          final bool relevant = switch (_kind) {
            _ChartKind.weight => point.maxWeight != null,
            _ChartKind.reps => point.maxReps > 0,
            _ChartKind.dual => point.maxReps > 0 || point.maxWeight != 0,
          };
          if (relevant) points.add(point);
        }
      }
    }

    points.sort((a, b) => a.date.compareTo(b.date));
    _points = points;
    _availableYears = points.map((p) => p.date.year.toString()).toSet().toList()
      ..sort((a, b) => b.compareTo(a));
  }

  List<_ExerciseDataPoint> _filterByYear(String year) {
    if (year == _allYears) return _points;
    return _points.where((point) => point.date.year.toString() == year).toList();
  }

  @override
  Widget build(BuildContext context) {
    String selectedYear = _selectedYear ?? _allYears;
    if (selectedYear != _allYears && !_availableYears.contains(selectedYear)) {
      selectedYear = _allYears;
    }
    final filteredHistory = _filterByYear(selectedYear);

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 4,
            offset: const Offset(2, 2),
          ),
        ],
      ),
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              ExerciseStatsHeader(stats: widget.stats),

              // Un graphique n'a de sens qu'à partir de 2 séances au total.
              // Le filtre reste toujours visible, même si l'année choisie n'a qu'un point.
              if (_points.length > 1) ...[
                const SizedBox(height: 10),
                const Divider(),
                const SizedBox(height: 10),

                // Title + year filter
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        _getChartTitle(),
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (_availableYears.length > 1) ...[
                      const SizedBox(width: 8),
                      DropdownButton<String>(
                        value: selectedYear,
                        isDense: true,
                        underline: Container(),
                        items: [
                          DropdownMenuItem(
                            value: _allYears,
                            child: Text(
                              AppLocalizations.of(context)!.all,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          ..._availableYears.map((year) => DropdownMenuItem(
                                value: year,
                                child: Text(year, style: const TextStyle(fontSize: 12)),
                              )),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setState(() {
                              _selectedYear = value;
                            });
                          }
                        },
                      ),
                    ] else if (_availableYears.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Text(
                        _availableYears.first,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500
                        ),
                      ),
                    ],
                  ],
                ),

                const SizedBox(height: 16),

                // Chart
                SizedBox(
                  height: 200,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: _buildChart(context, filteredHistory),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _getChartTitle() {
    switch (_kind) {
      case _ChartKind.reps:
        return AppLocalizations.of(context)!.repsProgressionTitle;
      case _ChartKind.dual:
        return AppLocalizations.of(context)!.weightRepsProgressionTitle;
      case _ChartKind.weight:
        return AppLocalizations.of(context)!.maxWeightProgressionTitle;
    }
  }

  Widget _buildChart(BuildContext context, List<_ExerciseDataPoint> history) {
    if (history.isEmpty) return const SizedBox();

    final firstDate = history.first.date;
    final lastDate = history.last.date;
    final xRange = _XRange(firstDate, lastDate);

    switch (_kind) {
      case _ChartKind.dual:
        return _buildDualChart(context, history, xRange);
      case _ChartKind.reps:
        return _buildRepsOnlyChart(context, history, xRange);
      case _ChartKind.weight:
        return _buildWeightOnlyChart(context, history, xRange);
    }
  }

  // Helpers

  /// Plage Y avec marge de 10 %. Une plage nulle (valeurs identiques, point unique)
  /// est élargie pour éviter une division par zéro et un axe dégénéré.
  static (double, double) _paddedRange(double min, double max) {
    final double range = (max - min).abs();
    if (range == 0) {
      final double pad = math.max(1, min.abs() * 0.1);
      return (min - pad, max + pad);
    }
    return (min - range * 0.1, max + range * 0.1);
  }

  /// fl_chart affiche toujours les bornes min/max de l'axe, même hors graduation :
  /// leur libellé chevauche alors celui de la graduation voisine.
  static bool _isOffGridEdge(double value, TitleMeta meta) {
    if (value != meta.min && value != meta.max) return false;
    final double steps = value / meta.appliedInterval;
    return (steps - steps.round()).abs() > 1e-6;
  }

  _ExerciseDataPoint? _findClosestPoint(List<_ExerciseDataPoint> history, DateTime firstDate, double daysSinceFirst) {
    _ExerciseDataPoint? closestPoint;
    double minDiff = double.infinity;

    for (final point in history) {
      final pointDays = _daysBetween(firstDate, point.date);
      final diff = (pointDays - daysSinceFirst).abs();
      if (diff < minDiff) {
        minDiff = diff;
        closestPoint = point;
      }
    }

    return closestPoint;
  }

  FlGridData _buildGridData(BuildContext context) {
    return FlGridData(
      show: true,
      drawVerticalLine: false,
      getDrawingHorizontalLine: (value) {
        return FlLine(
          color: Theme.of(context).dividerColor.withValues(alpha: 0.2),
          strokeWidth: 1,
        );
      },
    );
  }

  AxisTitles _buildBottomTitles(BuildContext context, _XRange xRange) {
    final localeName = AppLocalizations.of(context)!.localeName;
    // Format adapté à la durée affichée, ~4 libellés pour éviter les doublons
    final DateFormat format = xRange.totalDays > 300
        ? DateFormat('MM/yy', localeName)
        : DateFormat('dd/MM', localeName);
    return AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 30,
        interval: math.max(1, xRange.totalDays / 4),
        getTitlesWidget: (value, meta) {
          // Pas de libellé sur la marge ajoutée autour d'un point unique
          if (value < 0 || value > xRange.totalDays) return const SizedBox.shrink();
          final date = xRange.first.add(Duration(days: value.round()));
          return SideTitleWidget(
            meta: meta,
            child: Text(
              format.format(date),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 10,
                  ),
            ),
          );
        },
      ),
    );
  }

  FlBorderData _buildBorderData(BuildContext context, {bool showRight = false}) {
    return FlBorderData(
      show: true,
      border: Border(
        bottom: BorderSide(color: Theme.of(context).dividerColor),
        left: BorderSide(color: Theme.of(context).dividerColor),
        right: showRight ? BorderSide(color: Theme.of(context).dividerColor) : BorderSide.none,
      ),
    );
  }

  LineChartBarData _buildLineChartBarData({
    required List<FlSpot> spots,
    required Color color,
    bool showBelowBar = true,
  }) {
    return LineChartBarData(
      spots: spots,
      isCurved: false,
      color: color,
      barWidth: 3,
      dotData: FlDotData(
        show: true,
        getDotPainter: (spot, percent, barData, index) {
          return FlDotCirclePainter(
            radius: 4,
            color: color,
            strokeWidth: 2,
            strokeColor: Colors.white,
          );
        },
      ),
      belowBarData: BarAreaData(
        show: showBelowBar,
        color: showBelowBar ? color.withValues(alpha: 0.1) : Colors.transparent,
      ),
    );
  }

  LineTouchData _buildTouchData(
    List<_ExerciseDataPoint> history,
    _XRange xRange,
    String Function(_ExerciseDataPoint point) valueText,
  ) {
    return LineTouchData(
      enabled: true,
      touchTooltipData: LineTouchTooltipData(
        tooltipMargin: _isMobile ? 40 : 0,
        getTooltipItems: (touchedSpots) {
          return touchedSpots.map((spot) {
            final closestPoint = _findClosestPoint(history, xRange.first, spot.x);
            if (closestPoint == null) return null;
            final date = DateFormat(
              'dd MMM yyyy',
              AppLocalizations.of(context)!.localeName,
            ).format(closestPoint.date);
            return LineTooltipItem(
              '$date\n${valueText(closestPoint)}',
              const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            );
          }).toList();
        },
      ),
    );
  }

  Widget _buildRepsOnlyChart(BuildContext context, List<_ExerciseDataPoint> history, _XRange xRange) {
    final maxReps = history.map((e) => e.maxReps).reduce(math.max);
    final yMax = math.max(1.0, maxReps * 1.1);

    final repsSpots = [
      for (final point in history)
        FlSpot(_daysBetween(xRange.first, point.date), point.maxReps.toDouble()),
    ];

    return LineChart(
      LineChartData(
        lineTouchData: _buildTouchData(
          history,
          xRange,
          (point) => '${point.maxReps} ${AppLocalizations.of(context)!.reps}',
        ),
        gridData: _buildGridData(context),
        titlesData: FlTitlesData(
          show: true,
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: _buildBottomTitles(context, xRange),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 45,
              getTitlesWidget: (value, meta) {
                if (_isOffGridEdge(value, meta)) return const SizedBox.shrink();
                return Text(
                  '${value.toStringAsFixed(0)} ${AppLocalizations.of(context)!.reps}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10),
                );
              },
            ),
          ),
        ),
        borderData: _buildBorderData(context),
        minX: xRange.minX,
        maxX: xRange.maxX,
        minY: 0,
        maxY: yMax,
        lineBarsData: [_buildLineChartBarData(spots: repsSpots, color: Colors.green)],
      ),
    );
  }

  Widget _buildDualChart(BuildContext context, List<_ExerciseDataPoint> history, _XRange xRange) {
    final weights = history.map((e) => e.maxWeight ?? 0);
    final (yMinWeight, yMaxWeight) = _paddedRange(weights.reduce(math.min), weights.reduce(math.max));
    final maxReps = history.map((e) => e.maxReps).reduce(math.max);
    final double yMaxReps = math.max(1.0, maxReps * 1.1);
    final double weightSpan = yMaxWeight - yMinWeight; // > 0 grâce à _paddedRange

    final weightSpots = <FlSpot>[];
    final normalizedRepsSpots = <FlSpot>[];
    for (final point in history) {
      final x = _daysBetween(xRange.first, point.date);
      weightSpots.add(FlSpot(x, point.maxWeight ?? 0));
      // Les reps sont projetées sur l'échelle des poids (axe de droite)
      normalizedRepsSpots.add(FlSpot(x, (point.maxReps / yMaxReps) * weightSpan + yMinWeight));
    }

    return LineChart(
      LineChartData(
        lineTouchData: LineTouchData(
          enabled: true,
          touchTooltipData: LineTouchTooltipData(
            tooltipMargin: _isMobile ? 40 : 0,
            getTooltipItems: (touchedSpots) {
              if (touchedSpots.isEmpty) return [];

              final closestPoint = _findClosestPoint(history, xRange.first, touchedSpots.first.x);
              if (closestPoint == null) return [];
              final date = DateFormat(
                'dd MMM yyyy',
                AppLocalizations.of(context)!.localeName,
              ).format(closestPoint.date);
              return touchedSpots.map((spot) {
                if (spot.barIndex != 0) return null;
                return LineTooltipItem(
                  '$date\n',
                  const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                  children: [
                    TextSpan(
                      text: '${(closestPoint.maxWeight ?? 0).toStringAsFixed(1)} ${_weightUnitLabel(context)}\n',
                      style: const TextStyle(color: Colors.blue, fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                    TextSpan(
                      text: '${closestPoint.maxReps} ${AppLocalizations.of(context)!.reps}',
                      style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ],
                );
              }).toList();
            },
          ),
        ),
        gridData: _buildGridData(context),
        titlesData: FlTitlesData(
          show: true,
          rightTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 50,
              getTitlesWidget: (value, meta) {
                if (_isOffGridEdge(value, meta)) return const SizedBox.shrink();
                final realReps = ((value - yMinWeight) / weightSpan) * yMaxReps;
                return Text(
                  '${realReps.toStringAsFixed(0)} ${AppLocalizations.of(context)!.reps}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10, color: Colors.green),
                );
              },
            ),
          ),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: _buildBottomTitles(context, xRange),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 45,
              getTitlesWidget: (value, meta) {
                if (_isOffGridEdge(value, meta)) return const SizedBox.shrink();
                return Text(
                  '${value.toStringAsFixed(0)} ${_weightUnitLabel(context)}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10, color: Colors.blue),
                );
              },
            ),
          ),
        ),
        borderData: _buildBorderData(context, showRight: true),
        minX: xRange.minX,
        maxX: xRange.maxX,
        minY: yMinWeight,
        maxY: yMaxWeight,
        lineBarsData: [
          _buildLineChartBarData(spots: weightSpots, color: Colors.blue),
          _buildLineChartBarData(spots: normalizedRepsSpots, color: Colors.green),
        ],
      ),
    );
  }

  Widget _buildWeightOnlyChart(BuildContext context, List<_ExerciseDataPoint> history, _XRange xRange) {
    final weights = history.map((e) => e.maxWeight!);
    final (yMin, yMax) = _paddedRange(weights.reduce(math.min), weights.reduce(math.max));

    final weightSpots = [
      for (final point in history)
        FlSpot(_daysBetween(xRange.first, point.date), point.maxWeight!),
    ];

    return LineChart(
      LineChartData(
        lineTouchData: _buildTouchData(
          history,
          xRange,
          (point) => '${point.maxWeight!.toStringAsFixed(1)} ${_weightUnitLabel(context)}',
        ),
        gridData: _buildGridData(context),
        titlesData: FlTitlesData(
          show: true,
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: _buildBottomTitles(context, xRange),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 45,
              getTitlesWidget: (value, meta) {
                if (_isOffGridEdge(value, meta)) return const SizedBox.shrink();
                return Text(
                  '${value.toStringAsFixed(0)} ${_weightUnitLabel(context)}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10),
                );
              },
            ),
          ),
        ),
        borderData: _buildBorderData(context),
        minX: xRange.minX,
        maxX: xRange.maxX,
        minY: yMin,
        maxY: yMax,
        lineBarsData: [_buildLineChartBarData(spots: weightSpots, color: Colors.blue)],
      ),
    );
  }
}

/// Jours (fractionnaires) entre deux dates : deux séances le même jour
/// restent distinctes sur l'axe.
double _daysBetween(DateTime from, DateTime to) =>
    to.difference(from).inMinutes / Duration.minutesPerDay;

/// Axe X en jours depuis la première séance affichée. Une plage nulle
/// (un seul point) est élargie d'un jour de chaque côté.
class _XRange {
  final DateTime first;
  final double totalDays;

  _XRange(this.first, DateTime last) : totalDays = _daysBetween(first, last);

  double get minX => totalDays == 0 ? -1 : 0;
  double get maxX => totalDays == 0 ? 1 : totalDays;
}

class _ExerciseDataPoint {
  final DateTime date;
  final double? maxWeight;
  final int maxReps;

  _ExerciseDataPoint({
    required this.date,
    required this.maxWeight,
    required this.maxReps,
  });
}
