import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/models/measurement.dart';
import '../../l10n/app_localizations.dart';
import '../../widgets/charts/chart_utils.dart' as charts;
import '../../widgets/sidebar.dart';
import 'providers/measurement_provider.dart';

class MeasurementsPage extends StatefulWidget {
  const MeasurementsPage({super.key});

  @override
  State<MeasurementsPage> createState() => _MeasurementsPageState();
}

class _MeasurementsPageState extends State<MeasurementsPage> {
  bool _showInstructions = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context)!.measurements),
      ),
      drawer: const Sidebar(),
      body: Consumer<MeasurementProvider>(
        builder: (context, provider, child) {
          return SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(context, provider),
                  const SizedBox(height: 16),
                  if (provider.errorType != null) ...[
                    _buildErrorCard(provider.errorType!),
                    const SizedBox(height: 16),
                  ],
                  if (provider.hasData) ...[
                    _buildInfoCard(provider),
                    const SizedBox(height: 16),
                  ],
                  if ((!provider.hasData || provider.errorType != null) &&
                      !provider.isLoading &&
                      _showInstructions) ...[
                    _buildInstructionsCard(),
                    const SizedBox(height: 16),
                  ],
                  if (!provider.hasData && !provider.isLoading && provider.errorType == null)
                    _buildEmptyState(),
                  if (provider.hasData) _buildDataSection(provider.data!),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeader(BuildContext context, MeasurementProvider provider) {
    final l = AppLocalizations.of(context)!;
    return Wrap(
      spacing: 16,
      runSpacing: 12,
      children: [
        ElevatedButton.icon(
          onPressed: provider.isLoading ? null : () => provider.importCsv(),
          icon: provider.isLoading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.upload_file),
          label: Text(provider.hasData ? l.reimportMeasurementsCsv : l.importMeasurementsCsv),
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          ),
        ),
        if (provider.hasData)
          ElevatedButton.icon(
            onPressed: provider.isLoading ? null : () => _showClearConfirmation(context, provider),
            icon: const Icon(Icons.delete_outline),
            label: Text(l.clear),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            ),
          ),
      ],
    );
  }

  Widget _buildErrorCard(MeasurementImportErrorType errorType) {
    final l = AppLocalizations.of(context)!;
    final Color onError = Theme.of(context).colorScheme.onErrorContainer;
    return Card(
      color: Theme.of(context).colorScheme.errorContainer,
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            Icon(Icons.error_outline, color: onError, size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.importError,
                    style: TextStyle(color: onError, fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 4),
                  Text(_localizeError(l, errorType), style: TextStyle(color: onError)),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => Provider.of<MeasurementProvider>(context, listen: false).clearError(),
              color: onError,
            ),
          ],
        ),
      ),
    );
  }

  String _localizeError(AppLocalizations l, MeasurementImportErrorType errorType) {
    switch (errorType) {
      case MeasurementImportErrorType.savedDataCorrupted:
        return l.importErrorSavedDataCorrupted;
      case MeasurementImportErrorType.notMeasurement:
        return l.measurementImportErrorNotMeasurement;
      case MeasurementImportErrorType.emptyCsv:
        return l.importErrorEmptyCsv;
      case MeasurementImportErrorType.noData:
        return l.importErrorNoData;
      case MeasurementImportErrorType.readFile:
        return l.importErrorReadFile;
      case MeasurementImportErrorType.invalidFilePath:
        return l.importErrorInvalidFilePath;
      case MeasurementImportErrorType.generic:
        return l.importErrorGeneric;
    }
  }

  Widget _buildInfoCard(MeasurementProvider provider) {
    final l = AppLocalizations.of(context)!;
    final dateFormat = DateFormat.yMd(l.localeName).add_Hm();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Card(
      color: isDark ? Colors.green[900]!.withValues(alpha: 0.2) : Colors.green[50],
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            const Icon(Icons.check_circle_outline, color: Colors.green),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.measurementsImported(provider.measurements.length),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.green[300] : Colors.green[700],
                    ),
                  ),
                  if (provider.lastImportDate != null)
                    Text(
                      l.importedOn(dateFormat.format(provider.lastImportDate!)),
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.green[400] : Colors.green[700],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInstructionsCard() {
    final l = AppLocalizations.of(context)!;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.info_outline, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l.howToImportMeasurements,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => setState(() => _showInstructions = false),
                  tooltip: l.hideInstructions,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(l.measurementsImportInstructions, style: const TextStyle(fontSize: 14)),
            const SizedBox(height: 16),
            _buildStep('1', l.step1),
            const SizedBox(height: 12),
            _buildStep('2', l.step2),
            const SizedBox(height: 12),
            _buildStep('3', l.step3),
            const SizedBox(height: 12),
            _buildStep('4', l.step4),
            const SizedBox(height: 12),
            _buildStep('5', l.measurementStep5),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.lightbulb_outline,
                    size: 20,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(l.importMeasurementsWay, style: const TextStyle(fontSize: 13)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep(String number, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(
              number,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(text, style: const TextStyle(fontSize: 14)),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    final Color? base = Theme.of(context).textTheme.bodyMedium?.color;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.monitor_weight_outlined, size: 64, color: base?.withValues(alpha: 0.3)),
          const SizedBox(height: 16),
          Text(
            AppLocalizations.of(context)!.noMeasurementsImported,
            style: TextStyle(fontSize: 18, color: base?.withValues(alpha: 0.6)),
          ),
          const SizedBox(height: 8),
          Text(
            AppLocalizations.of(context)!.importMeasurementsHint,
            textAlign: TextAlign.center,
            style: TextStyle(color: base?.withValues(alpha: 0.5)),
          ),
        ],
      ),
    );
  }

  Widget _buildDataSection(MeasurementData data) {
    final l = AppLocalizations.of(context)!;
    final metrics = _buildMetrics(data);
    final chartsWithData = metrics.where((m) => m.points.length >= 2).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (metrics.isNotEmpty) ...[
          Text(
            l.latestValues,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          _buildLatestValuesGrid(metrics),
          const SizedBox(height: 24),
        ],
        if (chartsWithData.isNotEmpty) ...[
          Text(
            l.progressionCharts,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          ...chartsWithData.map((metric) => Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: MeasurementChartCard(
                  // L'état (année choisie) suit la mensuration
                  key: ValueKey(metric.metric),
                  metric: metric,
                ),
              )),
        ],
      ],
    );
  }

  Widget _buildLatestValuesGrid(List<MetricSeries> metrics) {
    final String localeName = AppLocalizations.of(context)!.localeName;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: metrics.map((m) {
        final (DateTime date, double value) = m.points.last;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: m.color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: m.color.withValues(alpha: 0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                m.label,
                style: TextStyle(fontSize: 11, color: m.color, fontWeight: FontWeight.w600),
              ),
              Text(
                '${formatMeasurement(value)} ${m.unit}',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              // Chaque mensuration a sa propre date : toutes ne sont pas prises à chaque fois
              Text(
                DateFormat.yMMMd(localeName).format(date),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  /// Séries non vides, dans l'ordre de l'export Hevy.
  List<MetricSeries> _buildMetrics(MeasurementData data) {
    final l = AppLocalizations.of(context)!;
    final List<MetricSeries> series = [];
    for (final metric in BodyMetric.values) {
      final points = <(DateTime, double)>[
        for (final m in data.measurements)
          if (m[metric] != null) (m.date, m[metric]!),
      ];
      if (points.isEmpty) continue;
      series.add(MetricSeries(
        metric: metric,
        label: metricLabel(l, metric),
        unit: data.unitLabel(metric),
        color: _metricColors[metric]!,
        points: points,
      ));
    }
    return series;
  }

  void _showClearConfirmation(BuildContext context, MeasurementProvider provider) {
    final l = AppLocalizations.of(context)!;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.confirmation),
        content: Text(l.confirmClearMeasurements),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l.cancel),
          ),
          TextButton(
            onPressed: () {
              provider.clearData();
              Navigator.of(context).pop();
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(l.clear),
          ),
        ],
      ),
    );
  }
}

const Map<BodyMetric, Color> _metricColors = {
  BodyMetric.weight: Colors.blue,
  BodyMetric.bodyFat: Colors.orange,
  BodyMetric.neck: Colors.teal,
  BodyMetric.shoulders: Colors.indigo,
  BodyMetric.chest: Colors.purple,
  BodyMetric.leftBicep: Colors.green,
  BodyMetric.rightBicep: Colors.lightGreen,
  BodyMetric.leftForearm: Colors.cyan,
  BodyMetric.rightForearm: Colors.lightBlue,
  BodyMetric.abdomen: Colors.red,
  BodyMetric.waist: Colors.deepOrange,
  BodyMetric.hips: Colors.pink,
  BodyMetric.leftThigh: Colors.amber,
  BodyMetric.rightThigh: Color(0xFFFFA000), // ambre foncé (le jaune est illisible sur fond clair)
  BodyMetric.leftCalf: Colors.brown,
  BodyMetric.rightCalf: Colors.blueGrey,
};

String metricLabel(AppLocalizations l, BodyMetric metric) {
  switch (metric) {
    case BodyMetric.weight:
      return l.metricWeight;
    case BodyMetric.bodyFat:
      return l.metricBodyFat;
    case BodyMetric.neck:
      return l.metricNeck;
    case BodyMetric.shoulders:
      return l.metricShoulders;
    case BodyMetric.chest:
      return l.metricChest;
    case BodyMetric.leftBicep:
      return l.metricLeftBicep;
    case BodyMetric.rightBicep:
      return l.metricRightBicep;
    case BodyMetric.leftForearm:
      return l.metricLeftForearm;
    case BodyMetric.rightForearm:
      return l.metricRightForearm;
    case BodyMetric.abdomen:
      return l.metricAbdomen;
    case BodyMetric.waist:
      return l.metricWaist;
    case BodyMetric.hips:
      return l.metricHips;
    case BodyMetric.leftThigh:
      return l.metricLeftThigh;
    case BodyMetric.rightThigh:
      return l.metricRightThigh;
    case BodyMetric.leftCalf:
      return l.metricLeftCalf;
    case BodyMetric.rightCalf:
      return l.metricRightCalf;
  }
}

/// 65 -> "65", 65.25 -> "65.3"
String formatMeasurement(double value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(1);

class MetricSeries {
  final BodyMetric metric;
  final String label;
  final String unit;
  final Color color;
  final List<(DateTime, double)> points; // triés par date croissante

  const MetricSeries({
    required this.metric,
    required this.label,
    required this.unit,
    required this.color,
    required this.points,
  });
}

class MeasurementChartCard extends StatefulWidget {
  final MetricSeries metric;

  const MeasurementChartCard({super.key, required this.metric});

  @override
  State<MeasurementChartCard> createState() => _MeasurementChartCardState();
}

class _MeasurementChartCardState extends State<MeasurementChartCard> {
  static const String _allYears = 'all';

  String? _selectedYear;
  bool _isMobile = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isMobile = MediaQuery.sizeOf(context).width < 600;
    _selectedYear ??= charts.defaultYear(
      isMobile: _isMobile,
      dates: widget.metric.points.map((p) => p.$1),
      allValue: _allYears,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final List<String> years = charts.availableYears(widget.metric.points.map((p) => p.$1));
    String selectedYear = _selectedYear ?? _allYears;
    if (selectedYear != _allYears && !years.contains(selectedYear)) selectedYear = _allYears;
    final List<(DateTime, double)> points = selectedYear == _allYears
        ? widget.metric.points
        : widget.metric.points.where((p) => p.$1.year.toString() == selectedYear).toList();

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
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(color: widget.metric.color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.metric.label,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                // Le filtre reste visible même si l'année choisie n'a qu'un point
                if (years.length > 1)
                  DropdownButton<String>(
                    value: selectedYear,
                    isDense: true,
                    underline: Container(),
                    items: [
                      DropdownMenuItem(
                        value: _allYears,
                        child: Text(l.all, style: const TextStyle(fontSize: 12)),
                      ),
                      ...years.map((y) => DropdownMenuItem(
                            value: y,
                            child: Text(y, style: const TextStyle(fontSize: 12)),
                          )),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedYear = v);
                    },
                  )
                else
                  Text(years.first, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 180,
              child: Padding(
                padding: const EdgeInsets.only(right: 8.0),
                child: _buildChart(points, l.localeName),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChart(List<(DateTime, double)> points, String localeName) {
    final charts.XRange xRange = charts.XRange(points.first.$1, points.last.$1);
    final values = points.map((p) => p.$2);
    final (double yMin, double yMax) = charts.paddedRange(values.reduce(math.min), values.reduce(math.max));
    final String unit = widget.metric.unit;

    return LineChart(
      LineChartData(
        lineTouchData: LineTouchData(
          enabled: true,
          touchTooltipData: LineTouchTooltipData(
            tooltipMargin: _isMobile ? 40 : 0,
            getTooltipItems: (touchedSpots) => touchedSpots.map((spot) {
              final (DateTime date, double value) = points[spot.spotIndex];
              return LineTooltipItem(
                '${DateFormat('dd MMM yyyy', localeName).format(date)}\n${formatMeasurement(value)} $unit',
                const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
              );
            }).toList(),
          ),
        ),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (value) => FlLine(
            color: Theme.of(context).dividerColor.withValues(alpha: 0.2),
            strokeWidth: 1,
          ),
        ),
        titlesData: FlTitlesData(
          show: true,
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: charts.dateBottomTitles(context, xRange, localeName),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 45,
              getTitlesWidget: (value, meta) {
                if (charts.isOffGridEdge(value, meta)) return const SizedBox.shrink();
                return Text(
                  '${formatMeasurement(value)} $unit',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10),
                );
              },
            ),
          ),
        ),
        borderData: FlBorderData(
          show: true,
          border: Border(
            bottom: BorderSide(color: Theme.of(context).dividerColor),
            left: BorderSide(color: Theme.of(context).dividerColor),
          ),
        ),
        minX: xRange.minX,
        maxX: xRange.maxX,
        minY: yMin,
        maxY: yMax,
        lineBarsData: [
          LineChartBarData(
            spots: [
              for (final (date, value) in points) FlSpot(charts.daysBetween(xRange.first, date), value),
            ],
            isCurved: false,
            color: widget.metric.color,
            barWidth: 3,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
                radius: 4,
                color: widget.metric.color,
                strokeWidth: 2,
                strokeColor: Colors.white,
              ),
            ),
            belowBarData: BarAreaData(
              show: true,
              color: widget.metric.color.withValues(alpha: 0.1),
            ),
          ),
        ],
      ),
    );
  }
}
