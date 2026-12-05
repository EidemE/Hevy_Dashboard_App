import 'package:intl/intl.dart';

/// Dates des exports Hevy : leur format dépend de la langue du téléphone
/// ("4 déc. 2026, 11:46", "4 Dec 2026, 11:46", ISO 8601...).
class HevyDateParser {
  HevyDateParser._();

  static const List<String> _patterns = <String>[
    'd MMM yyyy, HH:mm',
    'd MMM yyyy',
  ];

  static DateTime parse(String dateStr) {
    final String raw = dateStr.trim();
    if (raw.isEmpty) {
      throw const FormatException('Date vide');
    }

    final List<String> candidates = <String>{
      raw,
      raw.replaceAll('.', ''),
      raw.replaceAll(' at ', ', ').replaceAll(' à ', ', '),
    }.toList();

    for (final String candidate in candidates) {
      final DateTime? iso = DateTime.tryParse(candidate);
      if (iso != null) return iso;
    }

    for (final String candidate in candidates) {
      for (final String locale in DateFormat.allLocalesWithSymbols()) {
        for (final String pattern in _patterns) {
          try {
            return DateFormat(pattern, locale).parseStrict(candidate);
          } catch (_) {}
        }
      }
    }

    throw FormatException('Format de date non supporté: $dateStr');
  }
}
