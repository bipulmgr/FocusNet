import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focusnet_platform/focusnet_platform.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/widgets.dart';
import '../../domain/focus_stats.dart';
import '../focus/session_controller.dart';
import '../focus/start_flow.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final ctl = ref.read(settingsProvider.notifier);
    final caps = ref.watch(capabilitiesProvider).value ?? PlatformCapabilities.unsupported;
    final perms = ref.watch(permissionsProvider).value;
    final status = ref.watch(restrictionStatusProvider);

    String engineText() => switch (status.state) {
          EngineState.idle => 'Off. All apps online.',
          EngineState.starting => 'Starting',
          EngineState.active => caps.isIOS
              ? 'Shielding apps'
              : 'Running locally, ${plural(status.enforcedPackages.length, 'app')} offline',
          EngineState.paused => 'Paused',
          EngineState.error => status.errorMessage ?? 'Error',
        };

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            const ScreenTitle('Settings'),
            Section(
              title: 'Appearance',
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(value: ThemeMode.system, label: Text('System')),
                      ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                      ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                    ],
                    selected: {settings.themeMode},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) => ctl.setTheme(s.first),
                  ),
                ),
                SwitchListTile(
                  title: const Text('Haptic feedback'),
                  value: settings.hapticsEnabled,
                  onChanged: (v) => ctl.update((s) => s.copyWith(hapticsEnabled: v)),
                ),
              ],
            ),
            Section(
              title: 'Sessions',
              children: [
                ListTile(
                  title: const Text('Default duration'),
                  trailing: DropdownButtonHideUnderline(
                    child: DropdownButton<Duration>(
                      value: DurationPresets.all.contains(settings.defaultFocusDuration)
                          ? settings.defaultFocusDuration
                          : const Duration(minutes: 30),
                      borderRadius: BorderRadius.circular(16),
                      items: [for (final d in DurationPresets.all) DropdownMenuItem(value: d, child: Text(formatDurationShort(d)))],
                      onChanged: (d) => d == null ? null : ctl.update((s) => s.copyWith(defaultFocusDuration: d)),
                    ),
                  ),
                ),
                if (caps.supportsNotificationDismissal)
                  SwitchListTile(
                    title: const Text('Hide notifications from offline apps'),
                    subtitle: const Text('Messages can still arrive through Google\'s push service. Needs Notification access.'),
                    value: settings.notificationManagementByDefault,
                    onChanged: (v) => ctl.update((s) => s.copyWith(notificationManagementByDefault: v)),
                  ),
                if (caps.isAndroid)
                  SwitchListTile(
                    title: const Text('Silence phone during sessions'),
                    subtitle: const Text('Keeps calls from offline apps like Messenger and Instagram from ringing. '
                        'Phone calls show but do not ring until the session ends.'),
                    value: settings.silenceDuringSessions,
                    onChanged: (v) => ctl.update((s) => s.copyWith(silenceDuringSessions: v)),
                  ),
                ListTile(
                  title: const Text('Schedules'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/schedules'),
                ),
              ],
            ),
            Section(
              title: caps.isIOS ? 'Screen Time' : 'Firewall',
              children: [
                ListTile(
                  leading: Icon(
                    status.state == EngineState.active ? Icons.shield_rounded : Icons.shield_outlined,
                    color: status.state == EngineState.active ? context.colors.primary : context.fn.inkMuted,
                  ),
                  title: Text(caps.isIOS ? 'Shield status' : 'Local VPN status'),
                  subtitle: Text(engineText()),
                ),
                ListTile(
                  title: const Text('Permissions'),
                  subtitle: Text(_permSummary(caps, perms)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/permissions'),
                ),
                if (caps.isAndroid)
                  ListTile(
                    title: const Text('Android VPN settings'),
                    subtitle: const Text('Turn FocusNet’s VPN off from the system, if you ever need to'),
                    trailing: const Icon(Icons.open_in_new_rounded, size: 20),
                    onTap: () => ref.read(platformProvider).openVpnSettings(),
                  ),
                ListTile(
                  leading: Icon(Icons.wifi_rounded, color: context.fn.blocked),
                  title: Text('Restore all internet', style: TextStyle(color: context.fn.blocked)),
                  subtitle: const Text('Ends any session and removes every restriction now'),
                  onTap: () async {
                    if (!await confirmEnd(context, restoreAll: true)) return;
                    final err = await ref.read(sessionActionsProvider).restoreAll();
                    if (context.mounted) showMessage(context, err ?? 'All apps are back online.');
                  },
                ),
              ],
            ),
            Section(
              title: 'Data',
              footer: 'Profiles, schedules and history stay on this phone. FocusNet has no account and no servers.',
              children: [
                ListTile(
                  title: const Text('Clear session history'),
                  trailing: const Icon(Icons.delete_outline_rounded),
                  onTap: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('Clear history?'),
                        content: const Text('Statistics reset. Your modes and schedules are kept.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Clear')),
                        ],
                      ),
                    );
                    if (ok != true) return;
                    await ref.read(historyRepoProvider).clear();
                    ref.invalidate(historyProvider);
                    if (context.mounted) showMessage(context, 'History cleared');
                  },
                ),
              ],
            ),
            Section(
              title: 'About',
              children: [
                ListTile(title: const Text('Help and troubleshooting'), trailing: const Icon(Icons.chevron_right_rounded), onTap: () => context.push('/legal/help')),
                ListTile(title: const Text('Privacy policy'), trailing: const Icon(Icons.chevron_right_rounded), onTap: () => context.push('/legal/privacy')),
                ListTile(title: const Text('Terms'), trailing: const Icon(Icons.chevron_right_rounded), onTap: () => context.push('/legal/terms')),
                ListTile(
                  title: const Text('About FocusNet'),
                  subtitle: Text('Version 0.1.0, ${caps.osVersion.isEmpty ? 'unknown OS' : caps.osVersion}'),
                  onTap: () => showLicensePage(context: context, applicationName: 'FocusNet', applicationVersion: '0.1.0'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _permSummary(PlatformCapabilities caps, PermissionSnapshot? p) {
    if (p == null) return 'Checking…';
    if (caps.isIOS) return p.familyControls.isGranted ? 'Screen Time allowed' : 'Screen Time not allowed yet';
    if (!caps.isAndroid) return 'Not available on this device';
    final missing = <String>[
      if (!p.vpn.isGranted) 'VPN',
      if (!p.postNotifications.isGranted) 'notifications',
      if (!p.exactAlarms.isGranted) 'exact alarms',
      if (!p.notificationListener.isGranted) 'notification access',
    ];
    return missing.isEmpty ? 'All allowed' : 'Not allowed: ${missing.join(', ')}';
  }
}
