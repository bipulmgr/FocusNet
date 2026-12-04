import '../data/models/models.dart';

/// Pure statistics over local session history. Unit-tested.
class FocusStats {
  const FocusStats({
    required this.today,
    required this.thisWeek,
    required this.completedSessions,
    required this.totalSessions,
    required this.averageSession,
    required this.streakDays,
    required this.last7Days,
    required this.topRestricted,
  });

  final Duration today;
  final Duration thisWeek;
  final int completedSessions;
  final int totalSessions;
  final Duration averageSession;

  /// Consecutive days (ending today, or yesterday if today has none yet)
  /// with at least [streakThreshold] of focus.
  final int streakDays;

  /// Oldest first; index 6 is today.
  final List<DayTotal> last7Days;

  /// Package → number of sessions it was restricted in, most frequent first.
  final List<MapEntry<String, int>> topRestricted;

  static const streakThreshold = Duration(minutes: 5);

  static FocusStats compute(List<SessionRecord> records, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final weekStart = _shift(today, -(today.weekday - 1));

    Duration sumWhere(bool Function(SessionRecord) test) =>
        records.where(test).fold(Duration.zero, (a, r) => a + r.focused);

    final perDay = <DateTime, Duration>{};
    for (final r in records) {
      final d = DateTime(r.startedAt.year, r.startedAt.month, r.startedAt.day);
      perDay[d] = (perDay[d] ?? Duration.zero) + r.focused;
    }

    final last7 = List.generate(7, (i) {
      final d = _shift(today, -(6 - i));
      return DayTotal(d, perDay[d] ?? Duration.zero);
    });

    var streak = 0;
    var cursor = (perDay[today] ?? Duration.zero) >= streakThreshold ? today : _shift(today, -1);
    while ((perDay[cursor] ?? Duration.zero) >= streakThreshold) {
      streak++;
      cursor = _shift(cursor, -1);
    }

    final counts = <String, int>{};
    for (final r in records) {
      for (final p in r.packages.toSet()) {
        counts[p] = (counts[p] ?? 0) + 1;
      }
    }
    final top = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    final total = records.fold(Duration.zero, (a, r) => a + r.focused);
    return FocusStats(
      today: sumWhere((r) => !r.startedAt.isBefore(today)),
      thisWeek: sumWhere((r) => !r.startedAt.isBefore(weekStart)),
      completedSessions: records.where((r) => r.completed).length,
      totalSessions: records.length,
      averageSession: records.isEmpty ? Duration.zero : total ~/ records.length,
      streakDays: streak,
      last7Days: last7,
      topRestricted: top.take(5).toList(),
    );
  }
}

/// Calendar-day arithmetic that stays at local midnight across DST changes.
DateTime _shift(DateTime day, int days) => DateTime(day.year, day.month, day.day + days);

class DayTotal {
  const DayTotal(this.day, this.total);
  final DateTime day;
  final Duration total;
}

/// Duration choices offered by the timer.
class DurationPresets {
  static const quick = [
    Duration(minutes: 15),
    Duration(minutes: 30),
    Duration(minutes: 45),
    Duration(hours: 1),
    Duration(hours: 2),
  ];

  static const all = [
    Duration(minutes: 5),
    Duration(minutes: 15),
    Duration(minutes: 30),
    Duration(minutes: 45),
    Duration(hours: 1),
    Duration(hours: 2),
    Duration(hours: 4),
  ];

  /// Duration from [now] until the next occurrence of [hour]:[minute].
  static Duration untilTime(DateTime now, int hour, int minute) {
    var target = DateTime(now.year, now.month, now.day, hour, minute);
    if (!target.isAfter(now)) target = target.add(const Duration(days: 1));
    return target.difference(now);
  }
}

/// Well-known distracting apps, used only to *suggest* a starting
/// selection when they are actually installed on this phone.
const suggestedDistractions = <String>{
  'com.whatsapp',
  'com.whatsapp.w4b',
  'com.instagram.android',
  'com.facebook.katana',
  'com.facebook.orca',
  'org.telegram.messenger',
  'com.zhiliaoapp.musically',
  'com.ss.android.ugc.trill',
  'com.snapchat.android',
  'com.twitter.android',
  'com.reddit.frontpage',
  'com.discord',
  'com.pinterest',
  'com.google.android.youtube',
  'com.netflix.mediaclient',
  'com.instagram.barcelona',
};
