// Typed models shared between the FocusNet app and its native plugin.
//
// Every model here crosses the platform channel as a plain map, so each one
// has a `fromMap` / `toMap` pair. Keep keys in sync with the Kotlin
// (`android/src/main/kotlin/.../Wire.kt`) and Swift
// (`ios/.../FocusnetPlatformPlugin.swift`) implementations.

import 'dart:typed_data';

/// How the selected applications are interpreted.
enum RestrictionMode {
  /// Block only the selected apps. Every other app stays online. Default.
  blocklist,

  /// Keep only the selected apps online and block every other eligible,
  /// launchable app that FocusNet can see. Protected apps are never blocked.
  allowlist;

  static RestrictionMode parse(Object? value) =>
      value == 'allowlist' ? RestrictionMode.allowlist : RestrictionMode.blocklist;
}

/// What a platform can actually do. The UI must read these instead of
/// assuming Android and iOS behave the same.
class PlatformCapabilities {
  const PlatformCapabilities({
    required this.platform,
    required this.supportsAppDiscovery,
    required this.supportsPerAppNetworkBlocking,
    required this.supportsApplicationShielding,
    required this.supportsNotificationDismissal,
    required this.supportsScheduledRestrictions,
    required this.supportsNativeAppPicker,
    required this.osVersion,
  });

  final String platform; // "android" | "ios" | "unsupported"
  final bool supportsAppDiscovery;
  final bool supportsPerAppNetworkBlocking;
  final bool supportsApplicationShielding;
  final bool supportsNotificationDismissal;
  final bool supportsScheduledRestrictions;
  final bool supportsNativeAppPicker;
  final String osVersion;

  bool get isAndroid => platform == 'android';
  bool get isIOS => platform == 'ios';

  static const unsupported = PlatformCapabilities(
    platform: 'unsupported',
    supportsAppDiscovery: false,
    supportsPerAppNetworkBlocking: false,
    supportsApplicationShielding: false,
    supportsNotificationDismissal: false,
    supportsScheduledRestrictions: false,
    supportsNativeAppPicker: false,
    osVersion: '',
  );

  factory PlatformCapabilities.fromMap(Map<Object?, Object?> m) => PlatformCapabilities(
        platform: m['platform'] as String? ?? 'unsupported',
        supportsAppDiscovery: m['supportsAppDiscovery'] == true,
        supportsPerAppNetworkBlocking: m['supportsPerAppNetworkBlocking'] == true,
        supportsApplicationShielding: m['supportsApplicationShielding'] == true,
        supportsNotificationDismissal: m['supportsNotificationDismissal'] == true,
        supportsScheduledRestrictions: m['supportsScheduledRestrictions'] == true,
        supportsNativeAppPicker: m['supportsNativeAppPicker'] == true,
        osVersion: m['osVersion'] as String? ?? '',
      );
}

/// An application FocusNet can see on the device (Android only; iOS never
/// exposes the installed-app list to third-party apps).
class InstalledApp {
  const InstalledApp({
    required this.packageName,
    required this.displayName,
    required this.isSystemApp,
    required this.isProtected,
    this.protectionReason,
  });

  /// Android package name. Used as the stable id.
  final String packageName;
  final String displayName;
  final bool isSystemApp;

  /// Protected apps (FocusNet itself, the dialer, emergency info, the
  /// launcher, settings…) can never be restricted.
  final bool isProtected;
  final String? protectionReason;

  String get id => packageName;

  factory InstalledApp.fromMap(Map<Object?, Object?> m) => InstalledApp(
        packageName: m['packageName'] as String,
        displayName: m['displayName'] as String? ?? m['packageName'] as String,
        isSystemApp: m['isSystemApp'] == true,
        isProtected: m['isProtected'] == true,
        protectionReason: m['protectionReason'] as String?,
      );

  Map<String, Object?> toMap() => {
        'packageName': packageName,
        'displayName': displayName,
        'isSystemApp': isSystemApp,
        'isProtected': isProtected,
        'protectionReason': protectionReason,
      };
}

enum GrantState {
  granted,
  denied,
  notRequested,
  notApplicable;

  static GrantState parse(Object? v) => switch (v) {
        'granted' => GrantState.granted,
        'denied' => GrantState.denied,
        'notApplicable' => GrantState.notApplicable,
        _ => GrantState.notRequested,
      };

  bool get isGranted => this == GrantState.granted || this == GrantState.notApplicable;
}

/// Live permission state, read from the OS each time it is requested.
class PermissionSnapshot {
  const PermissionSnapshot({
    required this.vpn,
    required this.postNotifications,
    required this.notificationListener,
    required this.exactAlarms,
    required this.familyControls,
    this.otherVpnActive = false,
    this.autostart = GrantState.notApplicable,
  });

  final GrantState vpn;
  final GrantState postNotifications;
  final GrantState notificationListener;
  final GrantState exactAlarms;
  final GrantState familyControls;

  /// True when another app's VPN is currently connected. Starting FocusNet
  /// would disconnect it (Android allows one VPN at a time).
  final bool otherVpnActive;

  /// Xiaomi "Autostart". Off means MIUI won't restart FocusNet's notification
  /// hiding or resume sessions in the background. notApplicable elsewhere.
  final GrantState autostart;

  static const unknown = PermissionSnapshot(
    vpn: GrantState.notApplicable,
    postNotifications: GrantState.notApplicable,
    notificationListener: GrantState.notApplicable,
    exactAlarms: GrantState.notApplicable,
    familyControls: GrantState.notApplicable,
  );

  factory PermissionSnapshot.fromMap(Map<Object?, Object?> m) => PermissionSnapshot(
        vpn: GrantState.parse(m['vpn']),
        postNotifications: GrantState.parse(m['postNotifications']),
        notificationListener: GrantState.parse(m['notificationListener']),
        exactAlarms: GrantState.parse(m['exactAlarms']),
        familyControls: GrantState.parse(m['familyControls']),
        otherVpnActive: m['otherVpnActive'] == true,
        autostart: m.containsKey('autostart') ? GrantState.parse(m['autostart']) : GrantState.notApplicable,
      );
}

/// Native lifecycle of the restriction engine.
enum EngineState {
  /// Nothing is restricted. Normal connectivity.
  idle,

  /// A session exists and the engine is bringing restrictions up.
  starting,

  /// Restrictions are confirmed active by the native layer.
  active,

  /// The session is paused: restrictions are lifted until resumed.
  paused,

  /// The session could not be enforced. See [RestrictionStatus.errorCode].
  error;

  static EngineState parse(Object? v) => EngineState.values.firstWhere(
        (e) => e.name == v,
        orElse: () => EngineState.idle,
      );
}

/// The truth about restrictions, as reported by the native layer. The UI
/// renders this, never the last thing it asked for.
class RestrictionStatus {
  const RestrictionStatus({
    required this.state,
    this.sessionId,
    this.sessionName,
    this.profileId,
    this.mode = RestrictionMode.blocklist,
    this.selectedPackages = const [],
    this.enforcedPackages = const [],
    this.startedAt,
    this.endsAt,
    this.pausedAt,
    this.pausedTotal = Duration.zero,
    this.notificationManagement = false,
    this.errorCode,
    this.errorMessage,
    this.lastEndReason,
  });

  final EngineState state;
  final String? sessionId;
  final String? sessionName;
  final String? profileId;
  final RestrictionMode mode;

  /// The apps the user picked (meaning depends on [mode]).
  final List<String> selectedPackages;

  /// The apps whose traffic the native firewall is actually discarding.
  final List<String> enforcedPackages;
  final DateTime? startedAt;

  /// Null for "until I turn it off" sessions.
  final DateTime? endsAt;
  final DateTime? pausedAt;
  final Duration pausedTotal;
  final bool notificationManagement;
  final String? errorCode;
  final String? errorMessage;

  /// Why the previous session ended (e.g. `expired`, `user`, `vpn_revoked`).
  final String? lastEndReason;

  static const idle = RestrictionStatus(state: EngineState.idle);

  bool get hasSession => sessionId != null && state != EngineState.idle;
  bool get isIndefinite => endsAt == null;

  Duration remainingAt(DateTime now) {
    final end = endsAt;
    if (end == null) return Duration.zero;
    final ref = pausedAt ?? now;
    final left = end.difference(ref);
    return left.isNegative ? Duration.zero : left;
  }

  /// 0 → just started, 1 → finished. Indefinite sessions report 0.
  double progressAt(DateTime now) {
    final start = startedAt;
    final end = endsAt;
    if (start == null || end == null) return 0;
    final total = end.difference(start) - pausedTotal;
    if (total.inMilliseconds <= 0) return 1;
    final left = remainingAt(now);
    return (1 - left.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
  }

  static DateTime? _ts(Object? v) =>
      v is int && v > 0 ? DateTime.fromMillisecondsSinceEpoch(v) : null;

  factory RestrictionStatus.fromMap(Map<Object?, Object?> m) => RestrictionStatus(
        state: EngineState.parse(m['state']),
        sessionId: m['sessionId'] as String?,
        sessionName: m['sessionName'] as String?,
        profileId: m['profileId'] as String?,
        mode: RestrictionMode.parse(m['mode']),
        selectedPackages: _strings(m['selectedPackages']),
        enforcedPackages: _strings(m['enforcedPackages']),
        startedAt: _ts(m['startedAt']),
        endsAt: _ts(m['endsAt']),
        pausedAt: _ts(m['pausedAt']),
        pausedTotal: Duration(milliseconds: (m['pausedTotalMs'] as int?) ?? 0),
        notificationManagement: m['notificationManagement'] == true,
        errorCode: m['errorCode'] as String?,
        errorMessage: m['errorMessage'] as String?,
        lastEndReason: m['lastEndReason'] as String?,
      );
}

List<String> _strings(Object? v) =>
    v is List ? v.whereType<String>().toList(growable: false) : const [];

/// Everything the native layer needs to start a session.
class SessionRequest {
  const SessionRequest({
    required this.sessionId,
    required this.name,
    required this.packages,
    required this.mode,
    this.profileId,
    this.duration,
    this.notificationManagement = false,
  });

  final String sessionId;
  final String name;
  final String? profileId;

  /// Android package names. Ignored on iOS, which uses the system picker's
  /// opaque selection instead.
  final List<String> packages;
  final RestrictionMode mode;

  /// Null means "until I turn it off".
  final Duration? duration;
  final bool notificationManagement;

  Map<String, Object?> toMap() => {
        'sessionId': sessionId,
        'name': name,
        'profileId': profileId,
        'packages': packages,
        'mode': mode.name,
        'durationMs': duration?.inMilliseconds,
        'notificationManagement': notificationManagement,
      };
}

/// A finished session recorded by the native layer (which may end sessions
/// while the Flutter UI is not running). The app drains these into SQLite.
class NativeHistoryEntry {
  const NativeHistoryEntry({
    required this.sessionId,
    required this.name,
    required this.startedAt,
    required this.endedAt,
    required this.focused,
    required this.packages,
    required this.endReason,
    this.profileId,
    this.plannedDuration,
  });

  final String sessionId;
  final String name;
  final String? profileId;
  final DateTime startedAt;
  final DateTime endedAt;

  /// Time actually spent restricted (pauses excluded).
  final Duration focused;
  final Duration? plannedDuration;
  final List<String> packages;

  /// `expired` (ran to the end), `user`, `restore_all`, `vpn_revoked`,
  /// `error`, `schedule_end`.
  final String endReason;

  bool get completed => endReason == 'expired' || endReason == 'schedule_end';

  factory NativeHistoryEntry.fromMap(Map<Object?, Object?> m) => NativeHistoryEntry(
        sessionId: m['sessionId'] as String,
        name: m['name'] as String? ?? 'Focus',
        profileId: m['profileId'] as String?,
        startedAt: DateTime.fromMillisecondsSinceEpoch(m['startedAt'] as int),
        endedAt: DateTime.fromMillisecondsSinceEpoch(m['endedAt'] as int),
        focused: Duration(milliseconds: (m['focusedMs'] as int?) ?? 0),
        plannedDuration: m['plannedMs'] is int ? Duration(milliseconds: m['plannedMs'] as int) : null,
        packages: _strings(m['packages']),
        endReason: m['endReason'] as String? ?? 'user',
      );
}

/// A recurring schedule handed to the native layer, which arms alarms and
/// starts / ends sessions even when the UI is closed.
class NativeSchedule {
  const NativeSchedule({
    required this.id,
    required this.name,
    required this.weekdays,
    required this.startMinute,
    required this.endMinute,
    required this.packages,
    required this.mode,
    required this.enabled,
    this.profileId,
    this.notificationManagement = false,
  });

  final String id;
  final String name;
  final String? profileId;

  /// ISO weekdays, 1 = Monday … 7 = Sunday. Empty = one-time is not
  /// supported here; the app always sends at least one day.
  final List<int> weekdays;

  /// Minutes after local midnight. If [endMinute] <= [startMinute] the
  /// session runs overnight into the next day.
  final int startMinute;
  final int endMinute;
  final List<String> packages;
  final RestrictionMode mode;
  final bool enabled;
  final bool notificationManagement;

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'profileId': profileId,
        'weekdays': weekdays,
        'startMinute': startMinute,
        'endMinute': endMinute,
        'packages': packages,
        'mode': mode.name,
        'enabled': enabled,
        'notificationManagement': notificationManagement,
      };
}

/// Result of presenting Apple's FamilyActivityPicker (iOS only).
class NativePickerResult {
  const NativePickerResult({required this.applicationCount, required this.categoryCount, required this.webDomainCount});
  final int applicationCount;
  final int categoryCount;
  final int webDomainCount;
  int get total => applicationCount + categoryCount + webDomainCount;

  factory NativePickerResult.fromMap(Map<Object?, Object?> m) => NativePickerResult(
        applicationCount: (m['applications'] as int?) ?? 0,
        categoryCount: (m['categories'] as int?) ?? 0,
        webDomainCount: (m['webDomains'] as int?) ?? 0,
      );
}

/// A typed failure from the native layer.
class FocusPlatformException implements Exception {
  const FocusPlatformException(this.code, this.message);
  final String code;
  final String message;

  @override
  String toString() => 'FocusPlatformException($code): $message';
}

/// Small helper so icons can be cached without importing dart:ui here.
typedef IconBytes = Uint8List;
