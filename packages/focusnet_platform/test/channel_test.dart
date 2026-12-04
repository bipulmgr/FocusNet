import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusnet_platform/focusnet_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('focusnet/platform');
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'startFocusSession':
          final a = call.arguments as Map;
          if ((a['packages'] as List).isEmpty) {
            throw PlatformException(code: 'empty_selection', message: 'Pick at least one app.');
          }
          return {
            'state': 'active',
            'sessionId': a['sessionId'],
            'sessionName': a['name'],
            'mode': a['mode'],
            'selectedPackages': a['packages'],
            'enforcedPackages': a['packages'],
            'startedAt': 1000,
            'endsAt': 1000 + (a['durationMs'] as int),
          };
        case 'getInstalledApplications':
          return [
            {'packageName': 'com.whatsapp', 'displayName': 'WhatsApp', 'isSystemApp': false, 'isProtected': false},
            {'packageName': 'com.android.settings', 'displayName': 'Settings', 'isSystemApp': true, 'isProtected': true, 'protectionReason': 'System settings'},
          ];
        case 'getPermissionStatus':
          return {'vpn': 'granted', 'postNotifications': 'denied', 'notificationListener': 'notRequested', 'exactAlarms': 'granted', 'familyControls': 'notApplicable', 'otherVpnActive': true};
      }
      return null;
    });
  });

  test('start sends a typed request and parses native status', () async {
    final p = MethodChannelFocusNetPlatform();
    final s = await p.startFocusSession(const SessionRequest(
      sessionId: 'a',
      name: 'Meeting',
      packages: ['com.whatsapp'],
      mode: RestrictionMode.blocklist,
      duration: Duration(minutes: 30),
    ));
    expect(calls.single.arguments['durationMs'], 1800000);
    expect(s.state, EngineState.active);
    expect(s.enforcedPackages, ['com.whatsapp']);
    expect(s.endsAt, DateTime.fromMillisecondsSinceEpoch(1000 + 1800000));
  });

  test('native errors surface as FocusPlatformException with the code', () async {
    final p = MethodChannelFocusNetPlatform();
    expect(
      () => p.startFocusSession(const SessionRequest(sessionId: 'a', name: 'x', packages: [], mode: RestrictionMode.blocklist)),
      throwsA(isA<FocusPlatformException>().having((e) => e.code, 'code', 'empty_selection')),
    );
  });

  test('apps and permissions parse', () async {
    final p = MethodChannelFocusNetPlatform();
    final apps = await p.getInstalledApplications();
    expect(apps.last.isProtected, isTrue);
    final perms = await p.getPermissionStatus();
    expect(perms.vpn.isGranted, isTrue);
    expect(perms.postNotifications.isGranted, isFalse);
    expect(perms.otherVpnActive, isTrue);
  });

  test('missing plugin degrades to unsupported, never to fake success', () async {
    final p = MethodChannelFocusNetPlatform(methods: const MethodChannel('nope'));
    final caps = await p.getPlatformCapabilities();
    expect(caps.supportsPerAppNetworkBlocking, isFalse);
    expect(await p.getRestrictionStatus(), same(RestrictionStatus.idle));
  });

  test('status math handles pauses', () {
    final start = DateTime(2026, 1, 1, 9);
    final s = RestrictionStatus(
      state: EngineState.paused,
      sessionId: 'x',
      startedAt: start,
      endsAt: start.add(const Duration(minutes: 40)),
      pausedAt: start.add(const Duration(minutes: 10)),
    );
    // Remaining time is frozen while paused.
    expect(s.remainingAt(start.add(const Duration(hours: 3))), const Duration(minutes: 30));
  });
}
