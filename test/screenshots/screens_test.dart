// Renders each main screen with the test double and writes PNGs to
// docs/screenshots/. These are widget-test renders, not device captures.
//
//   flutter test test/screenshots --update-goldens
//
// Skipped unless FOCUSNET_SCREENSHOTS=1, because pixel output depends on
// the host's font rasterizer.
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusnet/app/theme.dart';
import 'package:focusnet/core/providers.dart';
import 'package:focusnet/data/models/models.dart';
import 'package:focusnet/features/applications/apps_screen.dart';
import 'package:focusnet/features/dashboard/home_screen.dart';
import 'package:focusnet/features/focus/active_session_screen.dart';
import 'package:focusnet/features/focus/profiles_screen.dart';
import 'package:focusnet/features/onboarding/permissions_screen.dart';
import 'package:focusnet/features/settings/settings_screen.dart';
import 'package:focusnet/features/statistics/stats_screen.dart';
import 'package:focusnet/features/focus/session_controller.dart';
import 'package:focusnet_platform/focusnet_platform.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_platform.dart';
import '../support/harness.dart';

final enabled = Platform.environment['FOCUSNET_SCREENSHOTS'] == '1';

Future<void> shoot(
  WidgetTester tester,
  String name,
  Widget screen, {
  Brightness brightness = Brightness.light,
  Future<void> Function(ProviderContainer c)? setup,
}) async {
  await loadAppFonts();
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);

  late ProviderContainer c;
  await tester.runAsync(() async {
    c = await makeContainer(platform: FakeFocusNetPlatform());
    await c.read(profilesProvider.future);
    await c.read(installedAppsProvider.future);
    if (setup != null) await setup(c);
  });

  await tester.pumpWidget(UncontrolledProviderScope(
    container: c,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(brightness),
      home: screen,
    ),
  ));
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pump(const Duration(milliseconds: 400));
  }
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../docs/screenshots/$name.png'));
}

Future<void> seedProfiles(ProviderContainer c) async {
  final profiles = await c.read(profilesProvider.future);
  for (final p in profiles) {
    final apps = switch (p.name) {
      'Meeting' => ['com.whatsapp', 'com.instagram.android', 'com.facebook.orca', 'org.telegram.messenger'],
      'Work' => ['com.instagram.android', 'com.whatsapp'],
      'Study' => ['com.instagram.android', 'org.telegram.messenger', 'com.facebook.orca'],
      _ => <String>[],
    };
    await c.read(profilesProvider.notifier).save(p.copyWith(selectedAppIds: apps, useCount: p.name == 'Meeting' ? 5 : 0));
  }
}

Future<void> startMeeting(ProviderContainer c) async {
  await seedProfiles(c);
  c.read(restrictionStatusProvider);
  final p = (await c.read(profilesProvider.future)).firstWhere((p) => p.name == 'Meeting');
  await c.read(sessionActionsProvider).start(SessionDraft.fromProfile(p));
}

Future<void> seedHistory(ProviderContainer c) async {
  final now = DateTime.now();
  final mins = [35, 80, 0, 120, 45, 95, 60];
  final records = <SessionRecord>[];
  for (var i = 0; i < 7; i++) {
    if (mins[i] == 0) continue;
    final day = DateTime(now.year, now.month, now.day - (6 - i), 9);
    records.add(SessionRecord(
      id: 'h$i',
      name: i.isEven ? 'Deep focus' : 'Meeting',
      startedAt: day,
      endedAt: day.add(Duration(minutes: mins[i])),
      focused: Duration(minutes: mins[i]),
      packages: i.isEven ? ['com.instagram.android', 'com.whatsapp'] : ['com.whatsapp'],
      endReason: i == 3 ? 'user' : 'expired',
    ));
  }
  await c.read(historyRepoProvider).insertAll(records);
  c.invalidate(historyProvider);
  await c.read(historyProvider.future);
}

void main() {
  testWidgets('home idle', (t) => shoot(t, 'home_idle', const HomeScreen(), setup: (c) async {
        await seedProfiles(c);
        await seedHistory(c);
      }), skip: !enabled);
  testWidgets('home active', (t) => shoot(t, 'home_active', const HomeScreen(), setup: (c) async {
        await startMeeting(c);
        await seedHistory(c);
      }), skip: !enabled);
  testWidgets('home active dark', (t) => shoot(t, 'home_active_dark', const HomeScreen(), brightness: Brightness.dark, setup: (c) async {
        await startMeeting(c);
        await seedHistory(c);
      }), skip: !enabled);
  testWidgets('session', (t) => shoot(t, 'session', const ActiveSessionScreen(), setup: startMeeting), skip: !enabled);
  testWidgets('apps live', (t) => shoot(t, 'apps', const AppsScreen(), setup: startMeeting), skip: !enabled);
  testWidgets('focus modes', (t) => shoot(t, 'modes', const ProfilesScreen(), setup: seedProfiles), skip: !enabled);
  testWidgets('stats', (t) => shoot(t, 'stats', const StatsScreen(), setup: seedHistory), skip: !enabled);
  testWidgets('settings dark', (t) => shoot(t, 'settings_dark', const SettingsScreen(), brightness: Brightness.dark), skip: !enabled);
  testWidgets('permissions', (t) => shoot(t, 'permissions', const PermissionsScreen()), skip: !enabled);
  testWidgets('unused', (t) async => RestrictionMode.blocklist, skip: true);
}
