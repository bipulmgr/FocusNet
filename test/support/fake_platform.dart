import 'dart:async';
import 'dart:typed_data';

import 'package:focusnet_platform/focusnet_platform.dart';

/// Test double for the native bridge. Test-only: never shipped in the app.
class FakeFocusNetPlatform implements FocusNetPlatform {
  FakeFocusNetPlatform({
    this.capabilities = const PlatformCapabilities(
      platform: 'android',
      supportsAppDiscovery: true,
      supportsPerAppNetworkBlocking: true,
      supportsApplicationShielding: false,
      supportsNotificationDismissal: true,
      supportsScheduledRestrictions: true,
      supportsNativeAppPicker: false,
      osVersion: 'Android 16 (API 36)',
    ),
    List<InstalledApp>? apps,
    this.vpnGranted = true,
  }) : apps = apps ?? sampleApps;

  final PlatformCapabilities capabilities;
  final List<InstalledApp> apps;
  bool vpnGranted;
  RestrictionStatus status = RestrictionStatus.idle;
  final List<NativeHistoryEntry> pendingHistory = [];
  final List<SessionRequest> startRequests = [];
  List<NativeSchedule> schedules = [];
  final _events = StreamController<RestrictionStatus>.broadcast();

  static const sampleApps = [
    InstalledApp(packageName: 'com.android.chrome', displayName: 'Chrome', isSystemApp: false, isProtected: false),
    InstalledApp(packageName: 'com.google.android.gm', displayName: 'Gmail', isSystemApp: false, isProtected: false),
    InstalledApp(packageName: 'com.instagram.android', displayName: 'Instagram', isSystemApp: false, isProtected: false),
    InstalledApp(packageName: 'com.facebook.orca', displayName: 'Messenger', isSystemApp: false, isProtected: false),
    InstalledApp(packageName: 'com.google.android.dialer', displayName: 'Phone', isSystemApp: true, isProtected: true, protectionReason: 'Phone calls'),
    InstalledApp(packageName: 'com.microsoft.teams', displayName: 'Teams', isSystemApp: false, isProtected: false),
    InstalledApp(packageName: 'org.telegram.messenger', displayName: 'Telegram', isSystemApp: false, isProtected: false),
    InstalledApp(packageName: 'com.whatsapp', displayName: 'WhatsApp', isSystemApp: false, isProtected: false),
  ];

  void emit(RestrictionStatus s) {
    status = s;
    _events.add(s);
  }

  @override
  Future<PlatformCapabilities> getPlatformCapabilities() async => capabilities;

  @override
  Future<List<InstalledApp>> getInstalledApplications({bool includeSystem = false}) async => apps;

  @override
  Future<Uint8List?> getAppIcon(String packageName, {int sizePx = 96}) async => null;

  @override
  Future<PermissionSnapshot> getPermissionStatus() async => PermissionSnapshot(
        vpn: vpnGranted ? GrantState.granted : GrantState.notRequested,
        postNotifications: GrantState.granted,
        notificationListener: GrantState.notRequested,
        exactAlarms: GrantState.denied,
        familyControls: GrantState.notApplicable,
      );

  @override
  Future<bool> requestVpnPermission() async => vpnGranted;

  @override
  Future<bool> requestNotificationPermission() async => true;

  @override
  Future<void> openNotificationListenerSettings() async {}

  @override
  Future<void> openExactAlarmSettings() async {}

  @override
  Future<void> openAutostartSettings() async {}

  @override
  Future<void> setSilenceDuringSessions(bool enabled) async {}

  @override
  Future<void> openVpnSettings() async {}

  @override
  Future<bool> requestScreenTimeAuthorization() async => false;

  @override
  Future<NativePickerResult?> openNativeApplicationPicker() async =>
      throw const FocusPlatformException('unsupported', 'Android uses the per-app firewall.');

  @override
  Future<RestrictionStatus> startFocusSession(SessionRequest request) async {
    if (!vpnGranted) throw const FocusPlatformException('vpn_not_authorized', 'Allow the VPN first.');
    if (request.packages.isEmpty && request.mode == RestrictionMode.blocklist) {
      throw const FocusPlatformException('empty_selection', 'Pick at least one app.');
    }
    startRequests.add(request);
    final now = DateTime.now();
    emit(RestrictionStatus(
      state: EngineState.active,
      sessionId: request.sessionId,
      sessionName: request.name,
      profileId: request.profileId,
      mode: request.mode,
      selectedPackages: request.packages,
      enforcedPackages: request.packages,
      startedAt: now,
      endsAt: request.duration == null ? null : now.add(request.duration!),
      notificationManagement: request.notificationManagement,
    ));
    return status;
  }

  RestrictionStatus _end(String reason) {
    if (status.hasSession) {
      pendingHistory.add(NativeHistoryEntry(
        sessionId: status.sessionId!,
        name: status.sessionName ?? 'Focus',
        startedAt: status.startedAt!,
        endedAt: DateTime.now(),
        focused: DateTime.now().difference(status.startedAt!),
        packages: status.enforcedPackages,
        endReason: reason,
      ));
    }
    emit(RestrictionStatus(state: EngineState.idle, lastEndReason: reason));
    return status;
  }

  @override
  Future<RestrictionStatus> stopFocusSession() async => _end('user');

  @override
  Future<RestrictionStatus> restoreAllAccess() async => _end('restore_all');

  @override
  Future<RestrictionStatus> updateRestrictedApplications(List<String> packages) async {
    if (packages.isEmpty) return _end('user');
    emit(RestrictionStatus(
      state: status.state,
      sessionId: status.sessionId,
      sessionName: status.sessionName,
      startedAt: status.startedAt,
      endsAt: status.endsAt,
      selectedPackages: packages,
      enforcedPackages: packages,
    ));
    return status;
  }

  @override
  Future<RestrictionStatus> pauseFocusSession() async => status;

  @override
  Future<RestrictionStatus> resumeFocusSession() async => status;

  @override
  Future<RestrictionStatus> extendFocusSession(Duration by) async => status;

  @override
  Future<RestrictionStatus> getRestrictionStatus() async => status;

  @override
  Stream<RestrictionStatus> get statusUpdates => _events.stream;

  @override
  Future<List<NativeHistoryEntry>> drainHistory() async {
    final out = List.of(pendingHistory);
    pendingHistory.clear();
    return out;
  }

  @override
  Future<void> scheduleFocusSessions(List<NativeSchedule> s) async => schedules = s;

  @override
  Future<void> cancelScheduledSession(String scheduleId) async {}
}
