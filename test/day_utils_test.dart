import 'package:flutter_test/flutter_test.dart';
import 'package:hevy_dashboard_app/core/utils/day_utils.dart';

void main() {
  // Ces tests sont significatifs dans un fuseau avec changement d'heure
  // (ex. Europe/Paris : 29 mars et 25 octobre 2026). Ils restent vrais partout.
  group('DayUtils', () {
    test('lastDays : jours consécutifs à minuit à travers le passage à l\'heure d\'été', () {
      final days = DayUtils.lastDays(DateTime(2026, 4, 2, 15, 30), 10);
      expect(days.first, DateTime(2026, 3, 24));
      expect(days.last, DateTime(2026, 4, 2));
      for (int i = 0; i < days.length; i++) {
        expect(days[i].hour, 0, reason: '${days[i]}');
        expect(days[i], DateTime(2026, 3, 24 + i));
      }
    });

    test('lastDays : à travers le passage à l\'heure d\'hiver', () {
      final days = DayUtils.lastDays(DateTime(2026, 11, 1), 10);
      expect(days.first, DateTime(2026, 10, 23));
      expect(days.every((d) => d.hour == 0), isTrue);
      expect(days.toSet().length, 10);
    });

    test('addDays traverse les mois et les années', () {
      expect(DayUtils.addDays(DateTime(2026, 3, 1), -1), DateTime(2026, 2, 28));
      expect(DayUtils.addDays(DateTime(2026, 12, 31, 23, 59), 1), DateTime(2027, 1, 1));
      expect(DayUtils.addDays(DateTime(2026, 4, 2), -30), DateTime(2026, 3, 3));
    });

    test('isWithinDays : bornes incluses, heure ignorée', () {
      final start = DateTime(2026, 3, 3);
      final end = DateTime(2026, 4, 1);
      expect(DayUtils.isWithinDays(DateTime(2026, 3, 3, 0, 1), start, end), isTrue);
      expect(DayUtils.isWithinDays(DateTime(2026, 4, 1, 23, 59), start, end), isTrue);
      expect(DayUtils.isWithinDays(DateTime(2026, 3, 2, 23, 59), start, end), isFalse);
      expect(DayUtils.isWithinDays(DateTime(2026, 4, 2), start, end), isFalse);
    });

    test('les deux fenêtres de 30 jours ne se chevauchent pas', () {
      final today = DateTime(2026, 4, 2);
      final lastStart = DayUtils.addDays(today, -29);
      final prevEnd = DayUtils.addDays(today, -30);
      expect(DayUtils.addDays(prevEnd, 1), lastStart);
    });
  });
}
