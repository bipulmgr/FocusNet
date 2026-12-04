// On-device smoke test. Needs a connected Android device or emulator:
//   flutter test integration_test/app_test.dart
// It talks to the REAL native plugin, so it checks the channel contract
// end to end. It does not start a VPN (that needs the user's consent tap).
import 'package:flutter_test/flutter_test.dart';
import 'package:focusnet/main.dart' as app;
import 'package:focusnet_platform/focusnet_platform.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('native bridge reports real capabilities and apps', (tester) async {
    final platform = MethodChannelFocusNetPlatform();
    final caps = await platform.getPlatformCapabilities();
    expect(caps.platform, anyOf('android', 'ios'));

    if (caps.isAndroid) {
      final apps = await platform.getInstalledApplications();
      expect(apps, isNotEmpty, reason: 'launchable apps should be visible via <queries>');
      expect(apps.any((a) => a.packageName == 'io.github.bipulmgr.focusnet'), isFalse, reason: 'FocusNet never lists itself');
      final status = await platform.getRestrictionStatus();
      expect(status.state, isNot(EngineState.error));
      // An empty blocklist must be rejected natively, never turned into a VPN.
      await expectLater(
        platform.startFocusSession(const SessionRequest(sessionId: 't', name: 't', packages: [], mode: RestrictionMode.blocklist)),
        throwsA(isA<FocusPlatformException>()),
      );
    }
  });

  testWidgets('app boots to onboarding or home', (tester) async {
    app.main();
    await tester.pumpAndSettle(const Duration(seconds: 3));
    expect(find.textContaining('FocusNet', findRichText: true).evaluate().isNotEmpty || find.text('Protect your focus.').evaluate().isNotEmpty, isTrue);
  });
}
