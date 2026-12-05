import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/utils/day_utils.dart';

/// Utilitaires partagés par les graphiques temporels (exercices, mesures).

/// Jours (fractionnaires) entre deux dates : deux points le même jour
/// restent distincts sur l'axe.
double daysBetween(DateTime from, DateTime to) =>
    to.difference(from).inMinutes / Duration.minutesPerDay;

/// Axe X en jours depuis le premier point affiché. Une plage nulle
/// (un seul point) est élargie d'un jour de chaque côté.
class XRange {
  final DateTime first;
  final double totalDays;

  XRange(this.first, DateTime last) : totalDays = daysBetween(first, last);

  double get minX => totalDays == 0 ? -1 : 0;
  double get maxX => totalDays == 0 ? 1 : totalDays;
}

/// Plage Y avec marge de 10 %. Une plage nulle (valeurs identiques, point unique)
/// est élargie pour éviter une division par zéro et un axe dégénéré.
(double, double) paddedRange(double min, double max) {
  final double range = (max - min).abs();
  if (range == 0) {
    final double pad = math.max(1, min.abs() * 0.1);
    return (min - pad, max + pad);
  }
  return (min - range * 0.1, max + range * 0.1);
}

/// fl_chart affiche toujours les bornes min/max de l'axe, même hors graduation :
/// leur libellé chevauche alors celui de la graduation voisine.
bool isOffGridEdge(double value, TitleMeta meta) {
  if (value != meta.min && value != meta.max) return false;
  final double steps = value / meta.appliedInterval;
  return (steps - steps.round()).abs() > 1e-6;
}

/// Axe des dates : format adapté à la durée affichée, ~4 libellés.
AxisTitles dateBottomTitles(BuildContext context, XRange xRange, String localeName) {
  final DateFormat format = xRange.totalDays > 300
      ? DateFormat('MM/yy', localeName)
      : DateFormat.Md(localeName); // 04/12 en français, 12/4 en anglais (US)
  return AxisTitles(
    sideTitles: SideTitles(
      showTitles: true,
      reservedSize: 30,
      interval: math.max(1, xRange.totalDays / 4),
      getTitlesWidget: (value, meta) {
        // Pas de libellé sur la marge ajoutée autour d'un point unique
        if (value < 0 || value > xRange.totalDays) return const SizedBox.shrink();
        final date = DayUtils.addDays(xRange.first, value.round()); // jours calendaires
        return SideTitleWidget(
          meta: meta,
          child: Text(
            format.format(date),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10),
          ),
        );
      },
    ),
  );
}

/// Années présentes, de la plus récente à la plus ancienne.
List<String> availableYears(Iterable<DateTime> dates) =>
    dates.map((d) => d.year.toString()).toSet().toList()..sort((a, b) => b.compareTo(a));

/// Année affichée par défaut : sur mobile l'année en cours si elle contient
/// au moins 2 points, sinon tout l'historique.
String defaultYear({required bool isMobile, required Iterable<DateTime> dates, required String allValue}) {
  if (!isMobile) return allValue;
  final String currentYear = DateTime.now().year.toString();
  final int count = dates.where((d) => d.year.toString() == currentYear).length;
  return count >= 2 ? currentYear : allValue;
}
