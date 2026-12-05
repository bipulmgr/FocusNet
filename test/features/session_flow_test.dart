import 'package:flutter_test/flutter_test.dart';
import 'package:focusnet/core/providers.dart';
import 'package:focusnet/features/focus/session_controller.dart';
import 'package:focusnet_platform/focusnet_platform.dart';

import '../support/fake_platform.dart';
import '../support/harness.dart';

SessionDraft draft({List<String> packages = const ['com.whatsapp'], Duration? duration = const Duration(minutes: 30)}) =>
    SessionDraft(name: 'Meeting', packages: packages, mode: RestrictionMode.blocklist, duration: duration, notificationManagement: false);

void main() {
  test('start reports what native confirmed', () async {
    final fake = FakeFocusNetPlatform();
    final c = await makeContainer(platform: fake);
    final outcome = await c.read(sessionActionsProvider).start(draft());
    expect(outcome, isA<SessionStarted>());
    expect(c.read(restrictionStatusProvider).state, EngineState.active);
    expect(c.read(restrictionStatusProvider).enforcedPackages, ['com.whatsapp']);
    expect(fake.startRequests.single.duration, const Duration(minutes: 30));
  });

  test('every app the user picked reaches native, with notification hiding on by default', () async {
    final fake = FakeFocusNetPlatform();
    final c = await makeContainer(platform: fake);
    const picked = ['com.whatsapp', 'com.instagram.android', 'com.facebook.orca', 'org.telegram.messenger'];
    await c.read(sessionActionsProvider).start(draft(packages: picked));
    final req = fake.startRequests.single;
    expect(req.packages, picked);
    // Instagram, Messenger and Telegram get messages via Google's push service,
    // so hiding offline apps' notifications must be on unless the user turned it off.
    expect(req.notificationManagement, isTrue);
  });

  test('an old saved "off" from earlier builds no longer turns hiding off', () async {
    final fake = FakeFocusNetPlatform();
    final c = await makeContainer(platform: fake, prefs: const {'onboarded': true, 'notif_default': false});
    await c.read(sessionActionsProvider).start(draft());
    expect(fake.startRequests.single.notificationManagement, isTrue);
  });

  test('notification hiding follows the app-wide setting', () async {
    final fake = FakeFocusNetPlatform();
    final c = await makeContainer(platform: fake);
    await c.read(settingsProvider.notifier).update((s) => s.copyWith(notificationManagementByDefault: false));
    await c.read(sessionActionsProvider).start(draft());
    expect(fake.startRequests.single.notificationManagement, isFalse);
  });

  test('empty selection never reaches native', () async {
    final fake = FakeFocusNetPlatform();
    final c = await makeContainer(platform: fake);
    final outcome = await c.read(sessionActionsProvider).start(draft(packages: const []));
    expect(outcome, isA<SessionFailed>().having((f) => f.code, 'code', 'empty_selection'));
    expect(fake.startRequests, isEmpty);
  });

  test('missing VPN consent asks the UI for the disclosure first', () async {
    final fake = FakeFocusNetPlatform(vpnGranted: false);
    final c = await makeContainer(platform: fake);
    final outcome = await c.read(sessionActionsProvider).start(draft());
    expect(outcome, isA<SessionFailed>().having((f) => f.code, 'code', vpnConsentRequired));
    expect(fake.startRequests, isEmpty);
  });

  test('ending a session imports its history', () async {
    final fake = FakeFocusNetPlatform();
    final c = await makeContainer(platform: fake);
    c.read(restrictionStatusProvider);
    await c.read(sessionActionsProvider).start(draft(duration: null));
    expect(c.read(restrictionStatusProvider).isIndefinite, isTrue);
    expect(await c.read(sessionActionsProvider).restoreAll(), isNull);
    expect(c.read(restrictionStatusProvider).state, EngineState.idle);
    await c.read(historySyncProvider).sync();
    final history = await c.read(historyProvider.future);
    expect(history.single.endReason, 'restore_all');
  });

  test('status progress and remaining time', () {
    final start = DateTime(2026, 1, 1, 10);
    final s = RestrictionStatus(
      state: EngineState.active,
      sessionId: 'x',
      startedAt: start,
      endsAt: start.add(const Duration(minutes: 60)),
    );
    final at = start.add(const Duration(minutes: 15));
    expect(s.remainingAt(at), const Duration(minutes: 45));
    expect(s.progressAt(at), closeTo(0.25, 0.001));
  });
}
