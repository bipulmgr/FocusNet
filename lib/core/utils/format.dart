import 'package:intl/intl.dart';

String formatCountdown(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

/// "45 min", "1 hr", "1 hr 30 min", "8 hr".
String formatDurationShort(Duration? d) {
  if (d == null) return 'Until off';
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  if (h == 0) return '${d.inMinutes} min';
  if (m == 0) return '$h hr';
  return '$h hr $m min';
}

/// "2h 15m" style for stats.
String formatTotal(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  if (h == 0) return '${m}m';
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}

String formatClock(DateTime t) => DateFormat.jm().format(t);

String formatMinuteOfDay(int minute) =>
    DateFormat.jm().format(DateTime(2000, 1, 1, minute ~/ 60, minute % 60));

const weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String describeDays(List<int> days) {
  final set = days.toSet();
  if (set.length == 7) return 'Every day';
  if (set.containsAll([1, 2, 3, 4, 5]) && set.length == 5) return 'Weekdays';
  if (set.containsAll([6, 7]) && set.length == 2) return 'Weekends';
  final sorted = set.toList()..sort();
  return sorted.map((d) => weekdayShort[d - 1]).join(', ');
}

String greeting(DateTime now) {
  final h = now.hour;
  if (h < 5) return 'Late night';
  if (h < 12) return 'Good morning';
  if (h < 17) return 'Good afternoon';
  return 'Good evening';
}

String plural(int n, String one, [String? many]) => n == 1 ? '1 $one' : '$n ${many ?? '${one}s'}';
