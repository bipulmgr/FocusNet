import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focusnet_platform/focusnet_platform.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/widgets/widgets.dart';
import 'session_controller.dart';

/// The one path every "Start focus" button goes through: prominent VPN
/// disclosure → system consent → native start → active screen.
Future<bool> startSessionFlow(BuildContext context, WidgetRef ref, SessionDraft draft) async {
  ref.tap(HapticKind.medium);
  final actions = ref.read(sessionActionsProvider);
  var outcome = await actions.start(draft);

  if (outcome is SessionFailed && outcome.code == vpnConsentRequired) {
    if (!context.mounted) return false;
    final accepted = await showVpnDisclosure(context);
    if (!accepted) return false;
    final granted = await ref.read(platformProvider).requestVpnPermission().catchError((Object _) => false);
    ref.invalidate(permissionsProvider);
    if (!granted) {
      if (context.mounted) {
        showMessage(context, 'VPN access was not allowed, so no apps were restricted.');
      }
      return false;
    }
    outcome = await actions.start(draft);
  }

  if (!context.mounted) return false;
  switch (outcome) {
    case SessionStarted():
      await _offerNotificationAccess(context, ref);
      if (!context.mounted) return true;
      context.push('/session');
      return true;
    case SessionFailed(:final message):
      showMessage(context, message);
      return false;
  }
}

/// Apps like Instagram, Messenger and Telegram get new messages through
/// Google's push service, which FocusNet can't take offline without cutting
/// every app's notifications. Hiding a restricted app's notifications needs
/// Notification access, so ask for it (once) the first time it matters.
Future<void> _offerNotificationAccess(BuildContext context, WidgetRef ref) async {
  final caps = ref.read(capabilitiesProvider).value;
  if (caps == null || !caps.isAndroid || !caps.supportsNotificationDismissal) return;
  final settings = ref.read(settingsProvider);
  if (!settings.notificationManagementByDefault) return;
  final repo = ref.read(settingsRepoProvider);
  if (repo.notificationAccessAsked) return;
  final perms = await ref.read(platformProvider).getPermissionStatus().catchError((Object _) => PermissionSnapshot.unknown);
  if (perms.notificationListener.isGranted) return;
  await repo.setNotificationAccessAsked();
  if (!context.mounted) return;
  final allow = await showModalBottomSheet<bool>(
    context: context,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Hide their notifications too?', style: context.type.headlineSmall),
            const SizedBox(height: 8),
            Text(
              'The apps you picked are offline now. Some, like Instagram, Messenger and Telegram, can still show new '
              'messages because Google delivers them on the app\'s behalf. Allow Notification access and FocusNet will '
              'hide notifications from offline apps until the session ends. It only checks which app posted, never what it says.',
              style: context.type.bodyMedium!.copyWith(color: context.fn.inkMuted),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Allow notification access')),
            ),
            SizedBox(
              width: double.infinity,
              child: TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Not now')),
            ),
          ],
        ),
      ),
    ),
  );
  if (allow == true) {
    await ref.read(platformProvider).openNotificationListenerSettings().catchError((Object _) {});
  }
}

/// Google Play requires a prominent, in-app disclosure before VpnService
/// consent. This is it.
Future<bool> showVpnDisclosure(BuildContext context) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (context) => const _VpnDisclosureSheet(),
  );
  return result ?? false;
}

class _VpnDisclosureSheet extends StatelessWidget {
  const _VpnDisclosureSheet();

  @override
  Widget build(BuildContext context) {
    final muted = context.type.bodyMedium!.copyWith(color: context.fn.inkMuted);
    Widget point(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: context.colors.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: context.type.bodyMedium)),
        ],
      ),
    );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('FocusNet uses a local VPN', style: context.type.headlineSmall),
            const SizedBox(height: 8),
            Text(
              'To take chosen apps offline, FocusNet creates a VPN connection that exists only on this phone. '
              'Android shows a key icon while it is on.',
              style: muted,
            ),
            const SizedBox(height: 20),
            point(Icons.block_rounded, 'Traffic from the apps you restrict is sent to the local VPN and discarded.'),
            point(Icons.wifi_rounded, 'Every other app keeps using your normal Wi-Fi or mobile data, untouched.'),
            point(Icons.cloud_off_rounded, 'No traffic is sent to any server. FocusNet does not read, log or collect what apps send.'),
            point(Icons.power_settings_new_rounded, 'You can end a session any time from FocusNet, its notification, or Android settings.'),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Continue to Android prompt')),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Not now')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Confirmation used by "End session" and "Restore all internet".
Future<bool> confirmEnd(BuildContext context, {bool restoreAll = false}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(restoreAll ? 'Restore all internet?' : 'End this session?'),
      content: Text(
        restoreAll ? 'Every restriction stops right away and all apps go back online.' : 'Restricted apps go back online right away.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep focusing')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(restoreAll ? 'Restore all' : 'End session')),
      ],
    ),
  );
  return result ?? false;
}
