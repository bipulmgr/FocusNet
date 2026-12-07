import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focusnet_platform/focusnet_platform.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/widgets/widgets.dart';
import '../focus/start_flow.dart';

/// Explains every permission and asks only when the user taps it.
class PermissionsScreen extends ConsumerWidget {
  const PermissionsScreen({super.key, this.fromOnboarding = false});
  final bool fromOnboarding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final caps = ref.watch(capabilitiesProvider).value ?? PlatformCapabilities.unsupported;
    final perms = ref.watch(permissionsProvider).value ?? PermissionSnapshot.unknown;
    final platform = ref.read(platformProvider);

    Future<void> act(Future<Object?> Function() f) async {
      ref.tap();
      try {
        await f();
      } on FocusPlatformException catch (e) {
        if (context.mounted) showMessage(context, e.message);
      }
      ref.invalidate(permissionsProvider);
    }

    final cards = <Widget>[
      if (caps.isAndroid) ...[
        _PermissionCard(
          icon: Icons.vpn_key_outlined,
          title: 'Local VPN',
          tag: 'Required',
          body: 'Lets FocusNet take chosen apps offline. The VPN runs only on this phone: restricted apps’ traffic is discarded, '
              'nothing is sent to a server, and other apps are not routed through it.',
          state: perms.vpn,
          action: 'Allow',
          onTap: () => act(() async {
            if (await showVpnDisclosure(context)) return platform.requestVpnPermission();
            return null;
          }),
          warning: perms.otherVpnActive
              ? 'Another VPN is connected. Android runs one VPN at a time, so starting a session will disconnect it.'
              : null,
        ),
        _PermissionCard(
          icon: Icons.notifications_none_rounded,
          title: 'Notifications',
          tag: 'Recommended',
          body: 'Shows the time left and an End session button while apps are offline, and tells you when a session ends.',
          state: perms.postNotifications,
          action: 'Allow',
          onTap: () => act(platform.requestNotificationPermission),
        ),
        _PermissionCard(
          icon: Icons.alarm_rounded,
          title: 'Alarms & reminders',
          tag: 'Optional',
          body: 'Ends sessions and starts schedules on the minute. Without it Android may restore access a few minutes late.',
          state: perms.exactAlarms,
          action: 'Open settings',
          onTap: () => act(platform.openExactAlarmSettings),
        ),
        _PermissionCard(
          icon: Icons.notifications_off_outlined,
          title: 'Notification access',
          tag: 'Optional',
          body: 'Restricted apps can still receive pushes through Google services. With access, FocusNet dismisses their notifications '
              'during a session. It only looks at which app posted, never the content. Dismissed notifications may not come back, '
              'and one may flash briefly before it is cleared.',
          state: perms.notificationListener,
          action: 'Open settings',
          onTap: () => act(platform.openNotificationListenerSettings),
        ),
        if (perms.autostart != GrantState.notApplicable)
          _PermissionCard(
            icon: Icons.restart_alt_rounded,
            title: 'Autostart',
            tag: 'Recommended',
            body: 'Xiaomi phones stop FocusNet in the background unless Autostart is on. Without it, offline apps’ '
                'notifications can come back after FocusNet is closed, and sessions don’t resume after a restart.',
            state: perms.autostart,
            action: 'Open settings',
            onTap: () => act(platform.openAutostartSettings),
          ),
        const _InfoCard(
          icon: Icons.apps_rounded,
          title: 'App list',
          body: 'FocusNet lists apps that have a home-screen icon. That needs no special permission, and the list never leaves your phone.',
        ),
      ],
      if (caps.isIOS) ...[
        _PermissionCard(
          icon: Icons.hourglass_bottom_rounded,
          title: 'Screen Time',
          tag: 'Required',
          body: 'Lets FocusNet shield the apps you pick with Apple’s picker. Apple never tells FocusNet which apps you chose.',
          state: perms.familyControls,
          action: 'Allow',
          onTap: () => act(platform.requestScreenTimeAuthorization),
        ),
        _PermissionCard(
          icon: Icons.notifications_none_rounded,
          title: 'Notifications',
          tag: 'Recommended',
          body: 'Tells you when a focus session starts and ends.',
          state: perms.postNotifications,
          action: 'Allow',
          onTap: () => act(platform.requestNotificationPermission),
        ),
      ],
      if (!caps.isAndroid && !caps.isIOS)
        const _InfoCard(
          icon: Icons.devices_other_rounded,
          title: 'Not available here',
          body: 'FocusNet restrictions run on Android 10+ and iPhone with iOS 16+.',
        ),
    ];

    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: !fromOnboarding),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          Text('Permissions', style: context.type.headlineLarge),
          const SizedBox(height: 8),
          Text(
            'FocusNet asks for each one only when you tap it. You can change them any time in Settings.',
            style: context.type.bodyMedium!.copyWith(color: context.fn.inkMuted),
          ),
          const SizedBox(height: 20),
          for (final c in cards) Padding(padding: const EdgeInsets.only(bottom: 12), child: c),
          if (fromOnboarding) ...[
            const SizedBox(height: 8),
            FilledButton(onPressed: () => context.go('/home'), child: const Text('Go to FocusNet')),
          ],
        ],
      ),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    required this.icon,
    required this.title,
    required this.tag,
    required this.body,
    required this.state,
    required this.action,
    required this.onTap,
    this.warning,
  });

  final IconData icon;
  final String title;
  final String tag;
  final String body;
  final GrantState state;
  final String action;
  final VoidCallback onTap;
  final String? warning;

  @override
  Widget build(BuildContext context) {
    final granted = state.isGranted;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.fn.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: context.colors.primary),
              const SizedBox(width: 12),
              Expanded(child: Text(title, style: context.type.titleMedium)),
              Text(tag, style: context.type.labelSmall!.copyWith(color: context.fn.inkMuted)),
            ],
          ),
          const SizedBox(height: 10),
          Text(body, style: context.type.bodySmall!.copyWith(color: context.fn.inkMuted, height: 1.5)),
          if (warning != null) ...[
            const SizedBox(height: 12),
            Notice(message: warning!),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: granted
                ? Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.check_circle_rounded, size: 20, color: context.fn.allowed),
                    const SizedBox(width: 6),
                    Text('Allowed', style: context.type.labelLarge!.copyWith(color: context.fn.allowed)),
                  ])
                : OutlinedButton(onPressed: onTap, child: Text(action)),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: context.fn.sunken, borderRadius: BorderRadius.circular(20)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: context.fn.inkMuted),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: context.type.titleSmall),
              const SizedBox(height: 4),
              Text(body, style: context.type.bodySmall!.copyWith(color: context.fn.inkMuted)),
            ]),
          ),
        ],
      ),
    );
  }
}
