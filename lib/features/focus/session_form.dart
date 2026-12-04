import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focusnet_platform/focusnet_platform.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/widgets.dart';
import '../../domain/focus_stats.dart';
import '../applications/app_picker.dart';

/// Mutable configuration shared by the profile editor and session setup.
class SessionConfig {
  SessionConfig({
    required this.name,
    required this.apps,
    required this.mode,
    required this.duration,
    required this.notifications,
  });

  String name;
  List<String> apps;
  RestrictionMode mode;
  Duration? duration;
  bool notifications;
}

class SessionConfigFields extends ConsumerWidget {
  const SessionConfigFields({super.key, required this.config, required this.onChanged});
  final SessionConfig config;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final caps = ref.watch(capabilitiesProvider).value ?? PlatformCapabilities.unsupported;
    final names = ref.watch(appNamesProvider);
    final c = config;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (caps.isAndroid) ...[
          _Label('How apps are chosen'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SegmentedButton<RestrictionMode>(
              segments: const [
                ButtonSegment(value: RestrictionMode.blocklist, label: Text('Block selected'), icon: Icon(Icons.block_rounded)),
                ButtonSegment(value: RestrictionMode.allowlist, label: Text('Allow only selected'), icon: Icon(Icons.verified_outlined)),
              ],
              selected: {c.mode},
              showSelectedIcon: false,
              onSelectionChanged: (s) {
                c.mode = s.first;
                onChanged();
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: Text(
              c.mode == RestrictionMode.blocklist
                  ? 'Only the apps you pick go offline. Everything else stays connected.'
                  : 'Every app with a home-screen icon goes offline except the ones you pick. '
                      'Phone, settings, emergency and FocusNet always stay online. Apps installed during the session are not blocked.',
              style: context.type.bodySmall!.copyWith(color: context.fn.inkMuted),
            ),
          ),
        ],
        _Label(c.mode == RestrictionMode.allowlist ? 'Apps that stay online' : (caps.isIOS ? 'Apps to shield' : 'Apps to take offline')),
        Section(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          children: [
            if (caps.isIOS)
              ListTile(
                leading: const Icon(Icons.apps_rounded),
                title: const Text('Choose with Screen Time'),
                subtitle: const Text('Apple keeps your choice private. FocusNet sees only a count.'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  try {
                    final r = await ref.read(platformProvider).openNativeApplicationPicker();
                    if (r != null && context.mounted) showMessage(context, '${plural(r.total, 'item')} selected');
                  } on FocusPlatformException catch (e) {
                    if (context.mounted) showMessage(context, e.message);
                  }
                },
              )
            else
              ListTile(
                leading: c.apps.isEmpty ? const Icon(Icons.add_circle_outline_rounded) : AppIconStack(packages: c.apps, size: 26, max: 4),
                title: Text(c.apps.isEmpty ? 'Choose apps' : plural(c.apps.length, 'app')),
                subtitle: c.apps.isEmpty
                    ? null
                    : Text(c.apps.map((p) => names[p] ?? p).take(4).join(', ') + (c.apps.length > 4 ? '…' : ''),
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  final picked = await pickApps(context, initial: c.apps, mode: c.mode);
                  if (picked != null) {
                    c.apps = picked;
                    onChanged();
                  }
                },
              ),
          ],
        ),
        _Label('Duration'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final d in DurationPresets.all)
                ChoiceChip(
                  selected: c.duration == d,
                  label: Text(formatDurationShort(d)),
                  onSelected: (_) {
                    ref.tap(HapticKind.selection);
                    c.duration = d;
                    onChanged();
                  },
                ),
              ChoiceChip(
                selected: c.duration != null && !DurationPresets.all.contains(c.duration),
                label: Text(c.duration != null && !DurationPresets.all.contains(c.duration) ? formatDurationShort(c.duration) : 'Custom'),
                onSelected: (_) async {
                  final d = await pickCustomDuration(context, c.duration ?? const Duration(minutes: 90));
                  if (d != null) {
                    c.duration = d;
                    onChanged();
                  }
                },
              ),
              ActionChip(
                avatar: const Icon(Icons.schedule_rounded, size: 18),
                label: const Text('Until a time'),
                onPressed: () async {
                  final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(DateTime.now().add(const Duration(hours: 1))));
                  if (t != null) {
                    c.duration = DurationPresets.untilTime(DateTime.now(), t.hour, t.minute);
                    onChanged();
                  }
                },
              ),
              ChoiceChip(
                selected: c.duration == null,
                label: const Text('Until off'),
                onSelected: (_) {
                  c.duration = null;
                  onChanged();
                },
              ),
            ],
          ),
        ),
        if (caps.supportsNotificationDismissal) ...[
          _Label('Notifications'),
          Section(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            footer: 'Needs Notification access. FocusNet only checks which app posted, never the content. '
                'Dismissed notifications may not be recoverable, and some may appear briefly first.',
            children: [
              SwitchListTile(
                value: c.notifications,
                title: const Text('Dismiss their notifications'),
                subtitle: const Text('From restricted apps, during the session'),
                onChanged: (v) {
                  c.notifications = v;
                  onChanged();
                },
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 10),
        child: Text(text, style: context.type.titleSmall!.copyWith(color: context.fn.inkMuted)),
      );
}

Future<Duration?> pickCustomDuration(BuildContext context, Duration initial) {
  var minutes = initial.inMinutes.clamp(5, 720).toDouble();
  return showDialog<Duration>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Custom duration'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(formatDurationShort(Duration(minutes: minutes.round())), style: context.type.displaySmall),
            const SizedBox(height: 12),
            Slider(
              value: minutes,
              min: 5,
              max: 720,
              divisions: 143,
              label: formatDurationShort(Duration(minutes: minutes.round())),
              onChanged: (v) => setState(() => minutes = v),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, Duration(minutes: minutes.round())), child: const Text('Use')),
        ],
      ),
    ),
  );
}
