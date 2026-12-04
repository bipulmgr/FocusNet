import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/models.dart';
import '../../domain/focus_stats.dart';

class StatsScreen extends ConsumerWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(historyProvider);
    final stats = ref.watch(statsProvider);
    final names = ref.watch(appNamesProvider);

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async => ref.invalidate(historyProvider),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 40),
            children: [
              const ScreenTitle('Your focus', subtitle: 'Stored only on this phone.'),
              if (history.isLoading && stats == null)
                const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
              if (history.hasError)
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Notice(message: 'Could not read history: ${history.error}', tone: NoticeTone.error),
                ),
              if (stats != null) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(formatTotal(stats.today), style: context.type.displayMedium),
                      Text('focused today', style: context.type.bodyMedium!.copyWith(color: context.fn.inkMuted)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                  child: _WeekChart(days: stats.last7Days),
                ),
                Section(
                  title: 'Overview',
                  children: [
                    _StatRow(label: 'This week', value: formatTotal(stats.thisWeek)),
                    _StatRow(label: 'Completed sessions', value: '${stats.completedSessions} of ${stats.totalSessions}'),
                    _StatRow(label: 'Average session', value: formatTotal(stats.averageSession)),
                    _StatRow(label: 'Streak', value: plural(stats.streakDays, 'day')),
                  ],
                ),
                if (stats.topRestricted.isNotEmpty)
                  Section(
                    title: 'Most often restricted',
                    children: [
                      for (final e in stats.topRestricted)
                        ListTile(
                          leading: AppIcon(packageName: e.key, label: names[e.key] ?? e.key, size: 36),
                          title: Text(names[e.key] ?? e.key, maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: Text(plural(e.value, 'session'), style: context.type.labelMedium),
                        ),
                    ],
                  ),
                _RecentSessions(records: history.value ?? const []),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => ListTile(
        title: Text(label, style: context.type.bodyMedium),
        trailing: Text(value, style: context.type.titleMedium),
      );
}

/// Seven simple bars. Today is the indigo one; the others are quiet.
class _WeekChart extends StatelessWidget {
  const _WeekChart({required this.days});
  final List<DayTotal> days;

  @override
  Widget build(BuildContext context) {
    final maxMin = days.fold<int>(0, (m, d) => d.total.inMinutes > m ? d.total.inMinutes : m);
    final scale = maxMin == 0 ? 1 : maxMin;
    return Container(
      height: 190,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: context.fn.line),
      ),
      child: Semantics(
        label: 'Focus minutes for the last seven days: '
            '${days.map((d) => '${DateFormat.E().format(d.day)} ${d.total.inMinutes}').join(', ')}',
        child: ExcludeSemantics(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < days.length; i++)
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (days[i].total.inMinutes > 0)
                        Text(formatTotal(days[i].total), style: context.type.labelSmall!.copyWith(color: context.fn.inkMuted)),
                      const SizedBox(height: 4),
                      Flexible(
                        child: FractionallySizedBox(
                          heightFactor: (days[i].total.inMinutes / scale).clamp(0.04, 1.0),
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 7),
                            decoration: BoxDecoration(
                              color: i == days.length - 1 ? context.colors.primary : context.colors.primary.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        DateFormat.E().format(days[i].day).substring(0, 1),
                        style: context.type.labelMedium!.copyWith(
                          color: i == days.length - 1 ? context.colors.onSurface : context.fn.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentSessions extends StatelessWidget {
  const _RecentSessions({required this.records});
  final List<SessionRecord> records;

  @override
  Widget build(BuildContext context) {
    if (records.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          'Finished sessions show up here.',
          textAlign: TextAlign.center,
          style: context.type.bodyMedium!.copyWith(color: context.fn.inkMuted),
        ),
      );
    }
    return Section(
      title: 'Recent sessions',
      children: [
        for (final r in records.take(10))
          ListTile(
            leading: Icon(
              r.completed ? Icons.check_circle_rounded : Icons.stop_circle_outlined,
              color: r.completed ? context.fn.allowed : context.fn.inkMuted,
            ),
            title: Text(r.name),
            subtitle: Text('${DateFormat.MMMd().add_jm().format(r.startedAt)}, ${_reason(r.endReason)}'),
            trailing: Text(formatTotal(r.focused), style: context.type.titleSmall),
          ),
      ],
    );
  }

  static String _reason(String r) => switch (r) {
        'expired' => 'finished',
        'schedule_end' => 'schedule finished',
        'user' => 'ended early',
        'restore_all' => 'restored all',
        'vpn_revoked' => 'VPN turned off',
        'replaced' => 'replaced by another session',
        _ => 'stopped',
      };
}
