import 'package:flutter_test/flutter_test.dart';
import 'package:hevy_dashboard_app/core/utils/hevy_date_parser.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() async {
    // Comme main.dart
    await initializeDateFormatting('fr_FR', null);
    await initializeDateFormatting('en_US', null);
  });

  group('HevyDateParser', () {
    test('formats 24 h FR et EN', () {
      expect(HevyDateParser.parse('4 déc. 2026, 11:46'), DateTime(2026, 12, 4, 11, 46));
      expect(HevyDateParser.parse('15 mai 2025, 00:00'), DateTime(2025, 5, 15));
      expect(HevyDateParser.parse('1 févr. 2025, 18:07'), DateTime(2025, 2, 1, 18, 7));
      expect(HevyDateParser.parse('18 Feb 2026, 12:54'), DateTime(2026, 2, 18, 12, 54));
    });

    test('formats 12 h (téléphone réglé en 12 h)', () {
      expect(HevyDateParser.parse('4 Dec 2026, 11:46 AM'), DateTime(2026, 12, 4, 11, 46));
      expect(HevyDateParser.parse('4 Dec 2026, 1:05 PM'), DateTime(2026, 12, 4, 13, 5));
      expect(HevyDateParser.parse('Dec 4, 2026, 11:46 PM'), DateTime(2026, 12, 4, 23, 46));
      expect(HevyDateParser.parse('Dec 4, 2026, 11:46 AM'), DateTime(2026, 12, 4, 11, 46));
    });

    test('ISO 8601 et formes "at" / "à"', () {
      expect(HevyDateParser.parse('2026-12-04T11:46:00'), DateTime(2026, 12, 4, 11, 46));
      expect(HevyDateParser.parse('4 Dec 2026 at 11:46'), DateTime(2026, 12, 4, 11, 46));
    });

    test('alternance de formats : le cache ne fausse pas le résultat', () {
      expect(HevyDateParser.parse('4 déc. 2026, 11:46'), DateTime(2026, 12, 4, 11, 46));
      expect(HevyDateParser.parse('Dec 5, 2026, 9:00 AM'), DateTime(2026, 12, 5, 9));
      expect(HevyDateParser.parse('6 déc. 2026, 10:00'), DateTime(2026, 12, 6, 10));
    });

    test('date vide ou illisible : FormatException', () {
      expect(() => HevyDateParser.parse('  '), throwsFormatException);
      expect(() => HevyDateParser.parse('pas une date'), throwsFormatException);
    });

    test('rapide : 1000 dates FR en moins d\'une seconde', () {
      final watch = Stopwatch()..start();
      for (int i = 0; i < 1000; i++) {
        HevyDateParser.parse('${1 + i % 28} déc. 2026, 11:46');
      }
      expect(watch.elapsedMilliseconds, lessThan(1000));
    });
  });
}
