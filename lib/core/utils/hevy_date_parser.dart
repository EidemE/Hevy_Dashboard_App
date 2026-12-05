import 'package:intl/intl.dart';

/// Dates des exports Hevy : leur format dépend de la langue et du réglage
/// 12 h / 24 h du téléphone ("4 déc. 2026, 11:46", "4 Dec 2026, 11:46 AM",
/// "Dec 4, 2026, 11:46 AM", ISO 8601...).
class HevyDateParser {
  HevyDateParser._();

  static const List<String> _patterns = <String>[
    'd MMM yyyy, HH:mm',
    'd MMM yyyy, h:mm a',
    'MMM d, yyyy, h:mm a',
    'MMM d, yyyy, HH:mm',
    'd MMM yyyy',
    'MMM d, yyyy',
  ];

  /// Langues des traductions de l'app, essayées avant toutes les autres.
  static const List<String> _preferredLocales = <String>['fr', 'en', 'en_US', 'en_GB'];

  // Toutes les lignes d'un export partagent le même format : on réessaie
  // d'abord celui qui a fonctionné, au lieu de parcourir toutes les langues.
  static DateFormat? _lastFormat;

  static DateTime parse(String dateStr) {
    final String raw = dateStr
        .replaceAll(' ', ' ') // espace fine insécable (heure 12 h ICU)
        .replaceAll(' ', ' ')
        .trim();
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

    final DateFormat? cached = _lastFormat;
    if (cached != null) {
      for (final String candidate in candidates) {
        final DateTime? date = _tryParse(cached, candidate);
        if (date != null) return date;
      }
    }

    final List<String> locales = <String>[
      ..._preferredLocales,
      ...DateFormat.allLocalesWithSymbols().where((l) => !_preferredLocales.contains(l)),
    ];
    for (final String locale in locales) {
      for (final String pattern in _patterns) {
        final DateFormat format;
        try {
          format = DateFormat(pattern, locale);
        } catch (_) {
          continue; // langue sans données de date chargées
        }
        for (final String candidate in candidates) {
          final DateTime? date = _tryParse(format, candidate);
          if (date != null) {
            _lastFormat = format;
            return date;
          }
        }
      }
    }

    throw FormatException('Format de date non supporté: $dateStr');
  }

  static DateTime? _tryParse(DateFormat format, String value) {
    try {
      return format.parseStrict(value);
    } catch (_) {
      return null;
    }
  }
}
