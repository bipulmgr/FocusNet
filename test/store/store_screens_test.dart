// Renders the Google Play store screenshots into store/screenshots/<device>/.
// These are widget-test renders of the real screens with sample apps, not
// device captures. store/source/build.sh then strips the alpha channel
// (Play wants 24-bit PNG).
//
//   FOCUSNET_SCREENSHOTS=1 flutter test test/store --update-goldens
//
// Skipped unless FOCUSNET_SCREENSHOTS=1, like test/screenshots.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusnet/app/theme.dart';
import 'package:focusnet/core/providers.dart';
import 'package:focusnet/features/applications/apps_screen.dart';
import 'package:focusnet/features/dashboard/home_screen.dart';
import 'package:focusnet/features/focus/active_session_screen.dart';
import 'package:focusnet/features/focus/profiles_screen.dart';
import 'package:focusnet/features/onboarding/permissions_screen.dart';
import 'package:focusnet/features/statistics/stats_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../screenshots/screens_test.dart' show enabled, seedHistory, seedProfiles, startMeeting;
import '../support/fake_platform.dart';
import '../support/harness.dart';

/// A Play Console screenshot slot: pixel size and density.
class Device {
  const Device(this.folder, this.width, this.height, this.dpr);
  final String folder;
  final double width, height, dpr;
}

// Phone: 9:16 at 1080 px, the size Play needs for large-format promotion.
const phone = Device('phone', 1080, 1920, 2.625);
// 7-inch tablet: 9:16, 720 x 1280 dp.
const tablet7 = Device('tablet_7in', 1080, 1920, 1.5);
// 10-inch tablet: 9:16, 800 x 1422 dp.
const tablet10 = Device('tablet_10in', 1440, 2560, 1.8);
// Foldables: inner square (1:1), inner wide (4:3 landscape), outer (10:16).
const foldSquare = Device('foldable', 2208, 2208, 2.76);
const foldWide = Device('foldable', 2560, 1920, 2.4);
const foldOuter = Device('foldable', 1080, 1728, 2.625);

class Shot {
  const Shot(this.name, this.screen, {this.setup, this.brightness = Brightness.light});
  final String name;
  final Widget screen;
  final Future<void> Function(ProviderContainer c)? setup;
  final Brightness brightness;
}

Future<void> homeIdle(ProviderContainer c) async {
  await seedProfiles(c);
  await seedHistory(c);
}

Future<void> homeActive(ProviderContainer c) async {
  await startMeeting(c);
  await seedHistory(c);
}

final homeIdleShot = Shot('home_idle', const HomeScreen(), setup: homeIdle);
final homeActiveShot = Shot('home_active', const HomeScreen(), setup: homeActive);
const sessionShot = Shot('session', ActiveSessionScreen(), setup: startMeeting);
const appsShot = Shot('apps', AppsScreen(), setup: startMeeting);
const modesShot = Shot('modes', ProfilesScreen(), setup: seedProfiles);
const statsShot = Shot('stats', StatsScreen(), setup: seedHistory);
final darkShot = Shot('home_active_dark', const HomeScreen(), setup: homeActive, brightness: Brightness.dark);
const permissionsShot = Shot('permissions', PermissionsScreen());

Future<void> shoot(WidgetTester tester, Device d, String file, Shot s) async {
  await loadAppFonts();
  tester.view.physicalSize = Size(d.width, d.height);
  tester.view.devicePixelRatio = d.dpr;
  addTearDown(tester.view.reset);

  late ProviderContainer c;
  await tester.runAsync(() async {
    c = await makeContainer(platform: FakeFocusNetPlatform());
    await c.read(profilesProvider.future);
    await c.read(installedAppsProvider.future);
    if (s.setup != null) await s.setup!(c);
  });

  await tester.pumpWidget(UncontrolledProviderScope(
    container: c,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(s.brightness),
      home: s.screen,
    ),
  ));
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pump(const Duration(milliseconds: 400));
  }
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../store/screenshots/${d.folder}/$file.png'));
}

void main() {
  final plan = <(Device, String, Shot)>[
    (phone, '01_home_focusing', homeActiveShot),
    (phone, '02_session', sessionShot),
    (phone, '03_apps', appsShot),
    (phone, '04_start', homeIdleShot),
    (phone, '05_modes', modesShot),
    (phone, '06_stats', statsShot),
    (phone, '07_dark', darkShot),
    (phone, '08_permissions', permissionsShot),
    (tablet7, '01_home_focusing', homeActiveShot),
    (tablet7, '02_session', sessionShot),
    (tablet7, '03_apps', appsShot),
    (tablet7, '04_modes', modesShot),
    (tablet7, '05_stats', statsShot),
    (tablet10, '01_home_focusing', homeActiveShot),
    (tablet10, '02_session', sessionShot),
    (tablet10, '03_apps', appsShot),
    (tablet10, '04_modes', modesShot),
    (tablet10, '05_stats', statsShot),
    (foldSquare, '01_inner_square_home', homeActiveShot),
    (foldSquare, '02_inner_square_apps', appsShot),
    (foldWide, '03_inner_wide_session', sessionShot),
    (foldWide, '04_inner_wide_modes', modesShot),
    (foldOuter, '05_outer_home', homeActiveShot),
    (foldOuter, '06_outer_session', sessionShot),
  ];
  for (final (d, file, s) in plan) {
    testWidgets('${d.folder} $file', (t) => shoot(t, d, file, s), skip: !enabled);
  }
}
