import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focusnet_platform/focusnet_platform.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/widgets.dart';
import 'session_controller.dart';
import 'start_flow.dart';

/// Full-screen session view: the large aperture countdown.
class ActiveSessionScreen extends ConsumerWidget {
  const ActiveSessionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(restrictionStatusProvider);
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final names = ref.watch(appNamesProvider);
    final actions = ref.read(sessionActionsProvider);

    Future<void> run(Future<String?> Function() f, [String? ok]) async {
      ref.tap();
      final err = await f();
      if (!context.mounted) return;
      if (err != null) {
        showMessage(context, err);
      } else if (ok != null) {
        showMessage(context, ok);
      }
    }

    if (!status.hasSession) {
      return Scaffold(
        appBar: AppBar(leading: const CloseButton()),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.wifi_rounded, size: 48, color: context.fn.allowed),
                const SizedBox(height: 16),
                Text('All apps are online', style: context.type.headlineMedium, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text(
                  _endedText(status.lastEndReason),
                  style: context.type.bodyMedium!.copyWith(color: context.fn.inkMuted),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton(onPressed: () => context.pop(), child: const Text('Done')),
              ],
            ),
          ),
        ),
      );
    }

    final paused = status.state == EngineState.paused;
    final error = status.state == EngineState.error;
    final starting = status.state == EngineState.starting;
    final ringColor = error ? context.fn.blocked : (paused ? context.fn.inkMuted : context.colors.primary);
    final pkgs = status.enforcedPackages.isNotEmpty ? status.enforcedPackages : status.selectedPackages;
    final size = (MediaQuery.sizeOf(context).width * 0.74).clamp(220.0, 340.0);

    return Scaffold(
      appBar: AppBar(
        leading: const CloseButton(),
        title: Text(status.sessionName ?? 'Focus'),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Center(
            child: FocusRing(
              progress: status.progressAt(now),
              size: size,
              stroke: 18,
              color: ringColor,
              trackColor: context.fn.line,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    status.isIndefinite ? '∞' : formatCountdown(status.remainingAt(now)),
                    style: context.type.displayLarge!.copyWith(
                      fontSize: size * 0.2,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    paused
                        ? 'Paused'
                        : error
                            ? 'Not restricting'
                            : starting
                                ? 'Starting…'
                                : status.isIndefinite
                                    ? 'until you end it'
                                    : 'left',
                    style: context.type.titleMedium!.copyWith(color: context.fn.inkMuted),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          if (error)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Notice(
                tone: NoticeTone.error,
                message: '${status.errorMessage ?? 'The firewall is not running.'} All apps are online right now.',
                action: status.errorCode == 'vpn_not_authorized' ? 'Allow VPN' : 'Retry',
                onAction: () async {
                  if (status.errorCode == 'vpn_not_authorized') {
                    if (!await showVpnDisclosure(context)) return;
                    await ref.read(platformProvider).requestVpnPermission();
                  }
                  await run(actions.resume);
                },
              ),
            ),
          const _NotificationHidingNotice(),
          _Facts(status: status),
          const SizedBox(height: 16),
          if (pkgs.isNotEmpty)
            Section(
              padding: EdgeInsets.zero,
              title: status.mode == RestrictionMode.allowlist ? 'Offline (everything except your allowed apps)' : 'Offline apps',
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Wrap(
                    spacing: 14,
                    runSpacing: 14,
                    children: [
                      for (final p in pkgs.take(24))
                        SizedBox(
                          width: 62,
                          child: Column(
                            children: [
                              AppIcon(packageName: p, label: names[p] ?? p, size: 44, dimmed: !paused),
                              const SizedBox(height: 6),
                              Text(names[p] ?? p.split('.').last, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.type.labelSmall),
                            ],
                          ),
                        ),
                      if (pkgs.length > 24) Text('+${pkgs.length - 24} more', style: context.type.labelMedium),
                    ],
                  ),
                ),
              ],
            ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: Icon(paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
                  label: Text(paused ? 'Resume' : 'Pause'),
                  onPressed: error ? null : () => run(paused ? actions.resume : actions.pause),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.more_time_rounded),
                  label: const Text('Extend'),
                  onPressed: status.isIndefinite ? null : () => _extend(context, ref),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.fn.blocked),
            onPressed: () async {
              if (!await confirmEnd(context)) return;
              await run(actions.stop, 'Session ended. All apps are back online.');
              if (context.mounted) context.pop();
            },
            child: const Text('End session'),
          ),
          const SizedBox(height: 16),
          Text(
            paused
                ? 'While paused, every app is online. The timer waits for you.'
                : 'Restricted apps may still show notifications delivered by the system. Phone calls and SMS are never affected.',
            textAlign: TextAlign.center,
            style: context.type.bodySmall!.copyWith(color: context.fn.inkMuted),
          ),
        ],
      ),
    );
  }

  static String _endedText(String? reason) => switch (reason) {
        'expired' || 'schedule_end' => 'Your session finished and access was restored.',
        'vpn_revoked' => 'The session ended because another VPN started or VPN access was turned off.',
        'restore_all' => 'You restored all internet access.',
        'empty_selection' => 'None of the selected apps were installed, so nothing was restricted.',
        _ => 'No focus session is running.',
      };

  Future<void> _extend(BuildContext context, WidgetRef ref) async {
    final by = await showModalBottomSheet<Duration>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final d in const [Duration(minutes: 5), Duration(minutes: 15), Duration(minutes: 30), Duration(hours: 1)])
              ListTile(
                leading: const Icon(Icons.add_rounded),
                title: Text('${formatDurationShort(d)} more'),
                onTap: () => Navigator.pop(context, d),
              ),
          ],
        ),
      ),
    );
    if (by == null) return;
    final err = await ref.read(sessionActionsProvider).extend(by);
    if (context.mounted) showMessage(context, err ?? 'Added ${formatDurationShort(by)}');
  }
}

class _Facts extends StatelessWidget {
  const _Facts({required this.status});
  final RestrictionStatus status;

  @override
  Widget build(BuildContext context) {
    Widget fact(String label, String value) => Expanded(
          child: Column(
            children: [
              Text(value, style: context.type.titleMedium, textAlign: TextAlign.center),
              const SizedBox(height: 2),
              Text(label, style: context.type.bodySmall!.copyWith(color: context.fn.inkMuted), textAlign: TextAlign.center),
            ],
          ),
        );
    final count = status.state == EngineState.active ? status.enforcedPackages.length : 0;
    return Row(
      children: [
        fact('started', status.startedAt == null ? '–' : formatClock(status.startedAt!)),
        fact('ends', status.endsAt == null ? 'When you stop' : formatClock(status.endsAt!)),
        fact('offline now', '$count'),
      ],
    );
  }
}

/// Says plainly when notifications from offline apps can still show up,
/// and offers the fix. Google's push service delivers messages and calls for
/// apps like Instagram and Messenger even while the apps themselves are offline.
class _NotificationHidingNotice extends ConsumerWidget {
  const _NotificationHidingNotice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final caps = ref.watch(capabilitiesProvider).value;
    final status = ref.watch(restrictionStatusProvider);
    final perms = ref.watch(permissionsProvider).value;
    if (caps == null || !caps.isAndroid || !caps.supportsNotificationDismissal || perms == null) return const SizedBox.shrink();
    if (status.state != EngineState.active) return const SizedBox.shrink();

    final String message;
    String? action;
    VoidCallback? onAction;
    if (!perms.notificationListener.isGranted) {
      message = 'Messages and calls from offline apps can still show as notifications. Allow Notification access so FocusNet can hide them.';
      action = 'Allow';
      onAction = () => ref.read(platformProvider).openNotificationListenerSettings().catchError((Object _) {});
    } else if (status.notificationManagement && perms.autostart == GrantState.denied) {
      message = 'Turn on Autostart for FocusNet. Without it, Xiaomi phones can stop FocusNet from hiding notifications of offline apps.';
      action = 'Open settings';
      onAction = () => ref.read(platformProvider).openAutostartSettings().catchError((Object _) {});
    } else if (!status.notificationManagement) {
      message = 'This session is not hiding notifications from offline apps. Turn on "Hide notifications from offline apps" in Settings, then start a new session.';
    } else {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Notice(message: message, action: action, onAction: onAction),
    );
  }
}
