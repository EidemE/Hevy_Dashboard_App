/// Jours calendaires en heure locale.
///
/// Ne jamais faire `jour.subtract(Duration(days: n))` : une "journée" de 24 h
/// tombe à 23:00 ou 01:00 autour d'un changement d'heure, et les comparaisons
/// avec des dates à minuit échouent. Ces fonctions passent par le calendrier.
class DayUtils {
  DayUtils._();

  /// Minuit local du jour de [date].
  static DateTime dayOf(DateTime date) => DateTime(date.year, date.month, date.day);

  /// [days] jours calendaires après (ou avant si négatif) le jour de [date], à minuit.
  static DateTime addDays(DateTime date, int days) =>
      DateTime(date.year, date.month, date.day + days);

  /// Les [count] derniers jours jusqu'à [today] inclus, du plus ancien au plus récent.
  static List<DateTime> lastDays(DateTime today, int count) =>
      List<DateTime>.generate(count, (i) => addDays(today, i - (count - 1)));

  /// [date] tombe-t-elle entre les jours [firstDay] et [lastDay] inclus ?
  static bool isWithinDays(DateTime date, DateTime firstDay, DateTime lastDay) {
    final DateTime day = dayOf(date);
    return !day.isBefore(dayOf(firstDay)) && !day.isAfter(dayOf(lastDay));
  }
}
