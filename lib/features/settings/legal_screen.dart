import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// In-app copies of the privacy policy, terms and help. Keep in sync with
/// docs/PRIVACY_POLICY.md, docs/TERMS.md and docs/TROUBLESHOOTING.md.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.doc});
  final String doc;

  @override
  Widget build(BuildContext context) {
    final (title, sections) = switch (doc) {
      'privacy' => ('Privacy policy', _privacy),
      'terms' => ('Terms', _terms),
      _ => ('Help', _help),
    };
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
        children: [
          for (final (heading, body) in sections) ...[
            Text(heading, style: context.type.titleMedium),
            const SizedBox(height: 6),
            Text(body, style: context.type.bodyMedium!.copyWith(color: context.fn.inkMuted, height: 1.55)),
            const SizedBox(height: 22),
          ],
        ],
      ),
    );
  }
}

const _privacy = [
  ('Summary', 'FocusNet works entirely on your phone. It has no account, no servers, no analytics and no advertising SDKs.'),
  (
    'The local VPN (Android)',
    'FocusNet uses Android’s VpnService to create a VPN that exists only on your device. Traffic from apps you choose to restrict '
        'is routed into it and discarded. FocusNet does not forward, decrypt, inspect, log or transmit that traffic, and it does not '
        'install certificates. Apps you do not restrict are not routed through the VPN at all.',
  ),
  (
    'What is stored',
    'Your focus modes, schedules, settings and session history (start and end times, duration, and which apps were restricted) '
        'are stored on your device. Uninstalling FocusNet deletes them.',
  ),
  (
    'App list',
    'FocusNet reads the names and icons of apps that have a home-screen icon so you can choose them. This list never leaves your device.',
  ),
  (
    'Notification access (optional)',
    'If you grant it, FocusNet checks which app posted a notification and dismisses it during a session when that app is restricted. '
        'It never reads, stores or sends notification titles or content.',
  ),
  (
    'iPhone',
    'On iOS, FocusNet uses Apple’s Screen Time APIs. Apple gives FocusNet opaque tokens, not the names of the apps you pick, '
        'and the data stays on your device.',
  ),
  ('Data sharing', 'FocusNet shares no data with anyone, because it collects none.'),
  ('Contact', 'Questions about privacy can be raised through the support contact listed on the store page.'),
];

const _terms = [
  ('Use of FocusNet', 'FocusNet is a personal productivity tool. You decide which apps are restricted and for how long.'),
  (
    'No guarantee of blocking',
    'Android and iOS control how apps connect. Notifications delivered by system services, apps installed during a session, and '
        'changes made by the operating system can let some activity through. Do not rely on FocusNet for safety, parental control '
        'or security purposes.',
  ),
  (
    'Staying in control',
    'You can always end a session from the app, its notification, or your phone’s settings. FocusNet never restricts phone calls, '
        'emergency services, system settings or itself.',
  ),
  ('Other VPNs', 'Android allows one VPN at a time. Starting a session disconnects another VPN app, and starting another VPN ends the session.'),
  ('Liability', 'FocusNet is provided as is, without warranties, to the extent permitted by law.'),
];

const _help = [
  (
    'An app still works during a session',
    'Check that it is listed as Offline on the Apps tab. Some apps show cached content or receive push notifications through Google '
        'services; turn on “Dismiss their notifications” for the mode to clear those.',
  ),
  (
    'A session ended on its own',
    'Another VPN app started, or VPN access for FocusNet was turned off in Android settings. All apps are back online when that happens.',
  ),
  (
    'The timer ended a few minutes late',
    'Allow “Alarms & reminders” for FocusNet in Settings > Permissions so Android can end sessions on the minute.',
  ),
  (
    'I need everything back online now',
    'Tap Restore all internet on the Home or Settings tab, tap End session in the notification, or open Android Settings > Network > VPN '
        'and disconnect FocusNet.',
  ),
  (
    'Calls',
    'Normal phone calls and SMS are never affected. Calls inside restricted apps (for example WhatsApp calls) cannot connect while the app is offline.',
  ),
  (
    'iPhone',
    'iPhone does not allow apps to cut another app’s internet. FocusNet shields apps instead, and you can use iOS Focus '
        '(Settings > Focus) to silence their notifications.',
  ),
];
