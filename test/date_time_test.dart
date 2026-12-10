import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:pictalk/core/utils/date_time.dart';

void main() {
  setUpAll(() {
    Intl.defaultLocale = 'en_US';
  });

  group('timeAgo', () {
    final now = DateTime(2026, 5, 10, 12, 0, 0);

    test('returns empty for a missing value', () {
      expect(timeAgo(null, now: now), '');
    });

    test('treats future and very recent times as just now', () {
      expect(
        timeAgo(now.add(const Duration(minutes: 1)), now: now),
        'just now',
      );
      expect(
        timeAgo(now.subtract(const Duration(seconds: 10)), now: now),
        'just now',
      );
      expect(
        timeAgo(now.subtract(const Duration(seconds: 44)), now: now),
        'just now',
      );
    });

    test('formats minutes, hours and days', () {
      expect(timeAgo(now.subtract(const Duration(minutes: 5)), now: now), '5m');
      expect(
        timeAgo(now.subtract(const Duration(minutes: 59)), now: now),
        '59m',
      );
      expect(timeAgo(now.subtract(const Duration(hours: 2)), now: now), '2h');
      expect(timeAgo(now.subtract(const Duration(days: 3)), now: now), '3d');
      expect(timeAgo(now.subtract(const Duration(days: 6)), now: now), '6d');
    });

    test('uses calendar labels for older values', () {
      final fortyDays = now.subtract(const Duration(days: 40));
      expect(
        timeAgo(fortyDays, now: now),
        DateFormat('d MMM').format(fortyDays),
      );

      final twoYears = now.subtract(const Duration(days: 400));
      expect(
        timeAgo(twoYears, now: now),
        DateFormat('d MMM yyyy').format(twoYears),
      );
    });
  });

  group('shortTime and monthKey', () {
    test('formats a local clock time', () {
      expect(shortTime(DateTime(2026, 1, 2, 3, 4)), '03:04');
      expect(shortTime(null), '');
    });

    test('formats a stable month key', () {
      expect(monthKey(DateTime(2026, 1, 31)), '2026-01');
      expect(monthKey(DateTime(2025, 12, 1)), '2025-12');
    });
  });

  group('dayLabel', () {
    test('labels today and yesterday', () {
      final now = DateTime.now();
      expect(dayLabel(now), 'Today');
      expect(dayLabel(now.subtract(const Duration(days: 1))), 'Yesterday');
    });

    test('uses a weekday for the last week and a date afterwards', () {
      final now = DateTime.now();
      final threeDaysAgo = now.subtract(const Duration(days: 3));
      expect(dayLabel(threeDaysAgo), DateFormat('EEEE').format(threeDaysAgo));

      final tenDaysAgo = now.subtract(const Duration(days: 10));
      expect(
        dayLabel(tenDaysAgo),
        DateFormat('d MMMM yyyy').format(tenDaysAgo),
      );
    });
  });

  group('initialsFor', () {
    test('handles empty, single and multi-word names', () {
      expect(initialsFor(''), '?');
      expect(initialsFor('   '), '?');
      expect(initialsFor('Jo'), 'JO');
      expect(initialsFor('A'), 'A');
      expect(initialsFor('Ada Lovelace'), 'AL');
      expect(initialsFor('  Ada   King   Lovelace  '), 'AL');
    });
  });

  group('online presence', () {
    test('is false without a heartbeat', () {
      expect(isOnlineAt(null), isFalse);
    });

    test('is true inside the five-minute window', () {
      expect(
        isOnlineAt(DateTime.now().subtract(const Duration(minutes: 1))),
        isTrue,
      );
      expect(
        isOnlineAt(DateTime.now().subtract(const Duration(minutes: 4))),
        isTrue,
      );
    });

    test('is false once the window expires', () {
      expect(
        isOnlineAt(DateTime.now().subtract(const Duration(minutes: 6))),
        isFalse,
      );
    });

    test('formats presence labels', () {
      expect(presenceLabel(null), 'Offline');
      expect(
        presenceLabel(DateTime.now().subtract(const Duration(minutes: 1))),
        'Online now',
      );
      expect(
        presenceLabel(DateTime.now().subtract(const Duration(minutes: 10))),
        'Active 10m ago',
      );
    });
  });
}
