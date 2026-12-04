import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/models.dart';
import '../../data/repositories/repositories.dart';

class SchedulesScreen extends ConsumerWidget {
  const SchedulesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schedules = ref.watch(schedulesProvider);
    final profiles = ref.watch(profilesProvider).value ?? const <FocusProfile>[];
    final perms = ref.watch(permissionsProvider).value;
    final caps = ref.watch(capabilitiesProvider).value;
    final byId = {for (final p in profiles) p.id: p};

    return Scaffold(
      appBar: AppBar(title: const Text('Schedules')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: profiles.isEmpty ? null : () => _edit(context, ref, null, profiles),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add schedule'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          if (caps != null && !caps.supportsScheduledRestrictions)
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: Notice(tone: NoticeTone.info, message: 'Schedules are not supported on this device yet.'),
            ),
          if (perms != null && !perms.exactAlarms.isGranted && (caps?.isAndroid ?? false))
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: Notice(
                message: 'Without “Alarms & reminders” access, Android may start or end scheduled sessions a few minutes late.',
                action: 'Allow',
                onAction: () => ref.read(platformProvider).openExactAlarmSettings(),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 4),
            child: Text(
              'Schedules follow your phone’s clock, including time-zone and daylight-saving changes. '
              'If a session is already running when a schedule starts, the running session continues and that occurrence is skipped.',
              style: context.type.bodySmall!.copyWith(color: context.fn.inkMuted),
            ),
          ),
          schedules.when(
            loading: () => const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
            error: (e, _) => Padding(padding: const EdgeInsets.all(20), child: Notice(message: '$e', tone: NoticeTone.error)),
            data: (list) => list.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(40),
                    child: Text(
                      'No schedules yet. Add one for workdays, study time or the night.',
                      textAlign: TextAlign.center,
                      style: context.type.bodyMedium!.copyWith(color: context.fn.inkMuted),
                    ),
                  )
                : Section(
                    footer: 'Tap a schedule to edit it.',
                    children: [
                      for (final s in list)
                        ListTile(
                          onTap: () => _edit(context, ref, s, profiles),
                          leading: byId[s.profileId] == null ? const Icon(Icons.schedule_rounded) : ProfileGlyph(byId[s.profileId]!.icon, size: 40),
                          title: Text(byId[s.profileId]?.name ?? 'Deleted mode'),
                          subtitle: Text(
                            '${describeDays(s.selectedDays)}\n${formatMinuteOfDay(s.startMinute)} to ${formatMinuteOfDay(s.endMinute)}'
                            '${s.isOvernight ? ' (next day)' : ''}'
                            '${(byId[s.profileId]?.selectedAppIds.isEmpty ?? true) ? '\nThis mode has no apps yet' : ''}',
                          ),
                          isThreeLine: true,
                          trailing: Switch(
                            value: s.isEnabled,
                            onChanged: (v) => ref.read(schedulesProvider.notifier).save(s.copyWith(isEnabled: v)),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, FocusSchedule? existing, List<FocusProfile> profiles) async {
    final result = await showModalBottomSheet<_EditResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ScheduleEditor(existing: existing, profiles: profiles),
    );
    if (result == null) return;
    final ctl = ref.read(schedulesProvider.notifier);
    if (result.delete && existing != null) {
      await ctl.delete(existing.id);
    } else if (result.schedule != null) {
      await ctl.save(result.schedule!);
    }
  }
}

class _EditResult {
  const _EditResult({this.schedule, this.delete = false});
  final FocusSchedule? schedule;
  final bool delete;
}

class _ScheduleEditor extends StatefulWidget {
  const _ScheduleEditor({required this.existing, required this.profiles});
  final FocusSchedule? existing;
  final List<FocusProfile> profiles;

  @override
  State<_ScheduleEditor> createState() => _ScheduleEditorState();
}

class _ScheduleEditorState extends State<_ScheduleEditor> {
  late String _profileId = widget.existing?.profileId ?? widget.profiles.first.id;
  late final Set<int> _days = {...?widget.existing?.selectedDays, if (widget.existing == null) ...[1, 2, 3, 4, 5]};
  late int _start = widget.existing?.startMinute ?? 9 * 60;
  late int _end = widget.existing?.endMinute ?? 17 * 60;

  Future<void> _pick(bool start) async {
    final m = start ? _start : _end;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60));
    if (t != null) setState(() => start ? _start = t.hour * 60 + t.minute : _end = t.hour * 60 + t.minute);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.existing == null ? 'New schedule' : 'Edit schedule', style: context.type.headlineSmall),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _profileId,
            decoration: const InputDecoration(labelText: 'Mode'),
            items: [for (final p in widget.profiles) DropdownMenuItem(value: p.id, child: Text(p.name))],
            onChanged: (v) => setState(() => _profileId = v ?? _profileId),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var d = 1; d <= 7; d++)
                FilterChip(
                  selected: _days.contains(d),
                  label: Text(weekdayShort[d - 1]),
                  onSelected: (v) => setState(() => v ? _days.add(d) : _days.remove(d)),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: OutlinedButton(onPressed: () => _pick(true), child: Text('Starts ${formatMinuteOfDay(_start)}'))),
              const SizedBox(width: 10),
              Expanded(child: OutlinedButton(onPressed: () => _pick(false), child: Text('Ends ${formatMinuteOfDay(_end)}'))),
            ],
          ),
          if (_end <= _start)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Runs overnight and ends the next day.', style: context.type.bodySmall!.copyWith(color: context.fn.inkMuted)),
            ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _days.isEmpty
                ? null
                : () => Navigator.pop(
                      context,
                      _EditResult(
                        schedule: FocusSchedule(
                          id: widget.existing?.id ?? newId('schedule'),
                          profileId: _profileId,
                          selectedDays: _days.toList()..sort(),
                          startMinute: _start,
                          endMinute: _end,
                          timeZone: DateTime.now().timeZoneName,
                          isEnabled: widget.existing?.isEnabled ?? true,
                        ),
                      ),
                    ),
            child: const Text('Save schedule'),
          ),
          if (widget.existing != null)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: context.fn.blocked),
              onPressed: () => Navigator.pop(context, const _EditResult(delete: true)),
              child: const Text('Delete schedule'),
            ),
        ],
      ),
    );
  }
}
