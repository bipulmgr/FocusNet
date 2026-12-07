import 'dart:async';

import 'package:flutter/services.dart';

import 'models.dart';

/// The single Dart API the FocusNet app talks to. Android (Kotlin) and iOS
/// (Swift) implement the same channel contract, so the app code is shared.
///
/// Every call returns what the OS reports. Nothing here fakes success: when
/// a platform cannot do something the native side throws
/// `FocusPlatformException('unsupported', …)`.
abstract class FocusNetPlatform {
  Future<PlatformCapabilities> getPlatformCapabilities();
  Future<List<InstalledApp>> getInstalledApplications({bool includeSystem = false});
  Future<Uint8List?> getAppIcon(String packageName, {int sizePx = 96});
  Future<PermissionSnapshot> getPermissionStatus();

  /// Shows the system VPN consent dialog (Android) when needed.
  /// Returns true once VPN authorization is held.
  Future<bool> requestVpnPermission();
  Future<bool> requestNotificationPermission();
  Future<void> openNotificationListenerSettings();
  Future<void> openExactAlarmSettings();

  /// Xiaomi only: opens the Autostart screen (falls back to app info).
  Future<void> openAutostartSettings();

  /// Android: whether sessions put the phone in Silent (default true).
  Future<void> setSilenceDuringSessions(bool enabled);
  Future<void> openVpnSettings();

  /// iOS only: Screen Time (Family Controls) individual authorization.
  Future<bool> requestScreenTimeAuthorization();

  /// iOS only: presents Apple's FamilyActivityPicker.
  Future<NativePickerResult?> openNativeApplicationPicker();

  Future<RestrictionStatus> startFocusSession(SessionRequest request);
  Future<RestrictionStatus> updateRestrictedApplications(List<String> packages);
  Future<RestrictionStatus> pauseFocusSession();
  Future<RestrictionStatus> resumeFocusSession();
  Future<RestrictionStatus> extendFocusSession(Duration by);
  Future<RestrictionStatus> stopFocusSession();

  /// Emergency override: tears down every restriction immediately.
  Future<RestrictionStatus> restoreAllAccess();
  Future<RestrictionStatus> getRestrictionStatus();

  /// Native updates (session started, expired, VPN revoked…).
  Stream<RestrictionStatus> get statusUpdates;

  /// Finished sessions the native side recorded; removed once returned.
  Future<List<NativeHistoryEntry>> drainHistory();

  Future<void> scheduleFocusSessions(List<NativeSchedule> schedules);
  Future<void> cancelScheduledSession(String scheduleId);
}

/// Channel-backed implementation used in production on Android and iOS.
class MethodChannelFocusNetPlatform implements FocusNetPlatform {
  MethodChannelFocusNetPlatform({
    MethodChannel? methods,
    EventChannel? events,
  })  : _methods = methods ?? const MethodChannel('focusnet/platform'),
        _events = events ?? const EventChannel('focusnet/status');

  final MethodChannel _methods;
  final EventChannel _events;
  Stream<RestrictionStatus>? _statusStream;

  Future<T?> _call<T>(String method, [Object? args]) async {
    try {
      return await _methods.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw FocusPlatformException(e.code, e.message ?? e.code);
    } on MissingPluginException {
      throw const FocusPlatformException('unsupported', 'This device does not support FocusNet restrictions.');
    }
  }

  Future<Map<Object?, Object?>> _map(String method, [Object? args]) async =>
      (await _call<Map<Object?, Object?>>(method, args)) ?? const {};

  Future<RestrictionStatus> _status(String method, [Object? args]) async =>
      RestrictionStatus.fromMap(await _map(method, args));

  @override
  Future<PlatformCapabilities> getPlatformCapabilities() async {
    try {
      return PlatformCapabilities.fromMap(await _map('getPlatformCapabilities'));
    } on FocusPlatformException {
      return PlatformCapabilities.unsupported;
    }
  }

  @override
  Future<List<InstalledApp>> getInstalledApplications({bool includeSystem = false}) async {
    final list = await _call<List<Object?>>('getInstalledApplications', {'includeSystem': includeSystem});
    return (list ?? const [])
        .whereType<Map<Object?, Object?>>()
        .map(InstalledApp.fromMap)
        .toList(growable: false);
  }

  @override
  Future<Uint8List?> getAppIcon(String packageName, {int sizePx = 96}) =>
      _call<Uint8List>('getAppIcon', {'packageName': packageName, 'sizePx': sizePx});

  @override
  Future<PermissionSnapshot> getPermissionStatus() async {
    try {
      return PermissionSnapshot.fromMap(await _map('getPermissionStatus'));
    } on FocusPlatformException {
      return PermissionSnapshot.unknown;
    }
  }

  @override
  Future<bool> requestVpnPermission() async => (await _call<bool>('requestVpnPermission')) ?? false;

  @override
  Future<bool> requestNotificationPermission() async =>
      (await _call<bool>('requestNotificationPermission')) ?? false;

  @override
  Future<void> openNotificationListenerSettings() => _call<void>('openNotificationListenerSettings');

  @override
  Future<void> openExactAlarmSettings() => _call<void>('openExactAlarmSettings');

  @override
  Future<void> openAutostartSettings() => _call<void>('openAutostartSettings');

  @override
  Future<void> setSilenceDuringSessions(bool enabled) => _call<void>('setSilenceDuringSessions', {'enabled': enabled});

  @override
  Future<void> openVpnSettings() => _call<void>('openVpnSettings');

  @override
  Future<bool> requestScreenTimeAuthorization() async =>
      (await _call<bool>('requestScreenTimeAuthorization')) ?? false;

  @override
  Future<NativePickerResult?> openNativeApplicationPicker() async {
    final m = await _call<Map<Object?, Object?>>('openNativeApplicationPicker');
    return m == null ? null : NativePickerResult.fromMap(m);
  }

  @override
  Future<RestrictionStatus> startFocusSession(SessionRequest request) =>
      _status('startFocusSession', request.toMap());

  @override
  Future<RestrictionStatus> updateRestrictedApplications(List<String> packages) =>
      _status('updateRestrictedApplications', {'packages': packages});

  @override
  Future<RestrictionStatus> pauseFocusSession() => _status('pauseFocusSession');

  @override
  Future<RestrictionStatus> resumeFocusSession() => _status('resumeFocusSession');

  @override
  Future<RestrictionStatus> extendFocusSession(Duration by) =>
      _status('extendFocusSession', {'byMs': by.inMilliseconds});

  @override
  Future<RestrictionStatus> stopFocusSession() => _status('stopFocusSession');

  @override
  Future<RestrictionStatus> restoreAllAccess() => _status('restoreAllAccess');

  @override
  Future<RestrictionStatus> getRestrictionStatus() async {
    try {
      return await _status('getRestrictionStatus');
    } on FocusPlatformException catch (e) {
      if (e.code == 'unsupported') return RestrictionStatus.idle;
      rethrow;
    }
  }

  @override
  Stream<RestrictionStatus> get statusUpdates => _statusStream ??= _events
      .receiveBroadcastStream()
      .where((e) => e is Map)
      .map((e) => RestrictionStatus.fromMap(e as Map<Object?, Object?>))
      .handleError((Object _) {}, test: (e) => e is MissingPluginException)
      .asBroadcastStream();

  @override
  Future<List<NativeHistoryEntry>> drainHistory() async {
    final list = await _call<List<Object?>>('drainHistory');
    return (list ?? const [])
        .whereType<Map<Object?, Object?>>()
        .map(NativeHistoryEntry.fromMap)
        .toList(growable: false);
  }

  @override
  Future<void> scheduleFocusSessions(List<NativeSchedule> schedules) =>
      _call<void>('scheduleFocusSessions', {'schedules': schedules.map((s) => s.toMap()).toList()});

  @override
  Future<void> cancelScheduledSession(String scheduleId) =>
      _call<void>('cancelScheduledSession', {'id': scheduleId});
}
