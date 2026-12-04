import 'package:flutter_test/flutter_test.dart';
import 'package:focusnet/core/utils/format.dart';
import 'package:focusnet/data/models/models.dart';
import 'package:focusnet/domain/focus_stats.dart';

SessionRecord rec(DateTime start, int minutes, {String reason = 'expired', List<String> pkgs = const ['com.whatsapp']}) =>
    SessionRecord(
      id: '${start.millisecondsSinceEpoch}',
      name: 'Focus',
      startedAt: start,
      endedAt: start.add(Duration(minutes: minutes)),
      focused: Duration(minutes: minutes),
      packages: pkgs,
      endReason: reason,
    );

void main() {
  final now = DateTime(2026, 12, 4, 15); // Friday

  test('totals, completion and average', () {
    final s = FocusStats.compute([
      rec(DateTime(2026, 12, 4, 9), 30),
      rec(DateTime(2026, 12, 4, 11), 60, reason: 'user'),
      rec(DateTime(2026, 12, 1, 9), 30), // Tuesday, same week
      rec(DateTime(2026, 11, 28, 9), 30), // previous week
    ], now);
    expect(s.today, const Duration(minutes: 90));
    expect(s.thisWeek, const Duration(minutes: 120));
    expect(s.completedSessions, 3);
    expect(s.totalSessions, 4);
    expect(s.averageSession, const Duration(minutes: 37, seconds: 30));
  });

  test('streak counts consecutive days and tolerates an empty today', () {
    final s = FocusStats.compute([
      rec(DateTime(2026, 12, 3, 9), 20),
      rec(DateTime(2026, 12, 2, 9), 20),
      rec(DateTime(2026, 11, 30, 9), 20), // gap on 1 Dec
    ], now);
    expect(s.streakDays, 2);
  });

  test('sessions shorter than the threshold do not extend a streak', () {
    final s = FocusStats.compute([rec(DateTime(2026, 12, 4, 9), 2)], now);
    expect(s.streakDays, 0);
  });

  test('last 7 days ends today and ranks restricted apps', () {
    final s = FocusStats.compute([
      rec(DateTime(2026, 12, 4, 9), 10, pkgs: ['a', 'b']),
      rec(DateTime(2026, 12, 3, 9), 10, pkgs: ['a']),
    ], now);
    expect(s.last7Days.length, 7);
    expect(s.last7Days.last.day, DateTime(2026, 12, 4));
    expect(s.last7Days.last.total, const Duration(minutes: 10));
    expect(s.topRestricted.first.key, 'a');
    expect(s.topRestricted.first.value, 2);
  });

  test('untilTime rolls over to tomorrow', () {
    expect(DurationPresets.untilTime(DateTime(2026, 1, 1, 22), 7, 0), const Duration(hours: 9));
    expect(DurationPresets.untilTime(DateTime(2026, 1, 1, 9), 10, 30), const Duration(hours: 1, minutes: 30));
  });

  test('formatting helpers', () {
    expect(formatCountdown(const Duration(minutes: 5, seconds: 7)), '05:07');
    expect(formatCountdown(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
    expect(formatDurationShort(const Duration(minutes: 90)), '1 hr 30 min');
    expect(formatDurationShort(null), 'Until off');
    expect(describeDays([1, 2, 3, 4, 5]), 'Weekdays');
    expect(describeDays([6, 7]), 'Weekends');
    expect(describeDays([1, 3]), 'Mon, Wed');
  });
}
