import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focusnet_platform/focusnet_platform.dart';

import '../../core/providers.dart';
import '../../data/models/models.dart';
import '../../data/repositories/repositories.dart';

/// What the user configured for a session, before it is handed to native.
class SessionDraft {
  const SessionDraft({
    required this.name,
    required this.packages,
    required this.mode,
    required this.duration,
    required this.notificationManagement,
    this.profileId,
  });

  final String name;
  final String? profileId;
  final List<String> packages;
  final RestrictionMode mode;
  final Duration? duration;
  final bool notificationManagement;

  factory SessionDraft.fromProfile(FocusProfile p, {Duration? overrideDuration, bool keepIndefinite = false}) => SessionDraft(
        name: p.name,
        profileId: p.id,
        packages: p.selectedAppIds,
        mode: p.restrictionMode,
        duration: keepIndefinite ? null : (overrideDuration ?? p.duration),
        notificationManagement: p.notificationManagementEnabled,
      );
}

sealed class SessionOutcome {
  const SessionOutcome();
}

class SessionStarted extends SessionOutcome {
  const SessionStarted(this.status);
  final RestrictionStatus status;
}

const vpnConsentRequired = 'vpn_consent_required';

class SessionFailed extends SessionOutcome {
  const SessionFailed(this.code, this.message);
  final String code;
  final String message;
}

/// Runs user actions against the native engine and reports what the native
/// layer actually confirmed.
class SessionActions {
  SessionActions(this.ref);
  final Ref ref;

  FocusNetPlatform get _p => ref.read(platformProvider);

  Future<SessionOutcome> start(SessionDraft draft) async {
    final caps = await ref.read(capabilitiesProvider.future);
    if (!caps.supportsPerAppNetworkBlocking && !caps.supportsApplicationShielding) {
      return const SessionFailed('unsupported', 'This device cannot restrict apps. FocusNet needs Android 10+ or iOS 16+.');
    }
    if (caps.isAndroid && draft.mode == RestrictionMode.blocklist && draft.packages.isEmpty) {
      return const SessionFailed('empty_selection', 'Pick at least one app to take offline.');
    }

    try {
      if (caps.isAndroid) {
        final perms = await _p.getPermissionStatus();
        if (!perms.vpn.isGranted) {
          // The UI must show the prominent VPN disclosure before Android's
          // consent dialog (Google Play VpnService policy), then retry.
          return const SessionFailed(
            vpnConsentRequired,
            'FocusNet needs the local VPN to take apps offline. Nothing leaves your phone.',
          );
        }
        if (!perms.postNotifications.isGranted) {
          // Optional: the session works without it, but the stop button lives in the notification.
          await _p.requestNotificationPermission().catchError((Object _) => false);
        }
      } else if (caps.isIOS) {
        final perms = await _p.getPermissionStatus();
        if (!perms.familyControls.isGranted) {
          final ok = await _p.requestScreenTimeAuthorization();
          if (!ok) return const SessionFailed('screen_time_denied', 'Allow Screen Time access to shield apps.');
        }
      }

      final status = await _p.startFocusSession(SessionRequest(
        sessionId: newId('session'),
        name: draft.name,
        profileId: draft.profileId,
        packages: draft.packages,
        mode: draft.mode,
        duration: draft.duration,
        // One app-wide setting: apps like Instagram and Messenger still get
        // messages through Google's push service while offline, so hiding
        // their notifications is what makes a session feel offline.
        notificationManagement: ref.read(settingsProvider).notificationManagementByDefault,
      ));
      ref.read(restrictionStatusProvider.notifier).set(status);
      if (draft.profileId != null) {
        await ref.read(profileRepoProvider).markUsed(draft.profileId!);
        ref.invalidate(profilesProvider);
      }
      if (status.state == EngineState.error) {
        return SessionFailed(status.errorCode ?? 'error', status.errorMessage ?? 'FocusNet could not restrict apps.');
      }
      return SessionStarted(status);
    } on FocusPlatformException catch (e) {
      return SessionFailed(e.code, e.message);
    }
  }

  Future<String?> _run(Future<RestrictionStatus> Function() action) async {
    try {
      ref.read(restrictionStatusProvider.notifier).set(await action());
      return null;
    } on FocusPlatformException catch (e) {
      await ref.read(restrictionStatusProvider.notifier).refresh();
      return e.message;
    }
  }

  Future<String?> stop() => _run(_p.stopFocusSession);
  Future<String?> pause() => _run(_p.pauseFocusSession);
  Future<String?> resume() => _run(_p.resumeFocusSession);
  Future<String?> extend(Duration by) => _run(() => _p.extendFocusSession(by));
  Future<String?> restoreAll() => _run(_p.restoreAllAccess);
  Future<String?> updateApps(List<String> packages) => _run(() => _p.updateRestrictedApplications(packages));
}

final sessionActionsProvider = Provider((ref) => SessionActions(ref));
