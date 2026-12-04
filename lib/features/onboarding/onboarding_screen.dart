import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/widgets/widgets.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ios = ref.watch(capabilitiesProvider).value?.isIOS ?? false;
    final pages = [
      _Page(
        art: const _AppsArt(),
        title: ios ? 'Shield the apps that pull you away' : 'Take single apps offline',
        body: ios
            ? 'Choose apps with Apple’s Screen Time picker. While you focus, they open to a FocusNet shield instead.'
            : 'Pick WhatsApp, Instagram or anything else. Only those apps lose internet access.',
      ),
      _Page(
        art: const _ConnectedArt(),
        title: 'Stay connected for everything else',
        body: ios
            ? 'Mail, browser and work apps stay usable. iPhone does not let apps cut another app’s internet, so FocusNet shields apps instead.'
            : 'Gmail, Chrome, Teams and calls keep working on Wi-Fi and mobile data. FocusNet never routes them anywhere.',
      ),
      _Page(
        art: const _TimerArt(),
        title: 'Set a timer. Access comes back on its own.',
        body: 'Choose 15 minutes, an hour or until you turn it off. When the time is up, every app is back online, even if FocusNet is closed.',
      ),
    ];
    final last = _page == pages.length - 1;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                child: TextButton(onPressed: _finish, child: const Text('Skip')),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _controller,
                onPageChanged: (i) => setState(() => _page = i),
                children: pages,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Row(
                children: [
                  for (var i = 0; i < pages.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      margin: const EdgeInsets.only(right: 6),
                      width: i == _page ? 22 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i == _page ? context.colors.primary : context.fn.line,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () {
                      ref.tap();
                      if (last) {
                        _finish();
                      } else {
                        _controller.nextPage(duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
                      }
                    },
                    child: Text(last ? 'Set up permissions' : 'Next'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _finish() async {
    await ref.read(settingsProvider.notifier).completeOnboarding();
    if (mounted) context.go('/permissions?first=1');
  }
}

class _Page extends StatelessWidget {
  const _Page({required this.art, required this.title, required this.body});
  final Widget art;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: c.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: SizedBox(height: 260, child: art)),
              const SizedBox(height: 36),
              Text(title, style: context.type.headlineLarge),
              const SizedBox(height: 12),
              Text(body, style: context.type.bodyLarge!.copyWith(color: context.fn.inkMuted)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Illustration built from real UI pieces rather than stock art.
class _AppsArt extends StatelessWidget {
  const _AppsArt();

  @override
  Widget build(BuildContext context) {
    Widget row(String name, bool blocked, Color c) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: c.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(10)),
                alignment: Alignment.center,
                child: Text(name[0], style: context.type.titleMedium!.copyWith(color: c)),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(name, style: context.type.titleSmall)),
              NetStatusLabel(blocked ? NetState.blocked : NetState.allowed),
            ],
          ),
        );
    return _ArtCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          row('WhatsApp', true, const Color(0xFF22C55E)),
          row('Instagram', true, const Color(0xFFEC4899)),
          row('Telegram', true, const Color(0xFF0EA5E9)),
          row('Gmail', false, const Color(0xFFEF4444)),
        ],
      ),
    );
  }
}

class _ConnectedArt extends StatelessWidget {
  const _ConnectedArt();

  @override
  Widget build(BuildContext context) {
    Widget chip(String t, bool on) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: on ? context.fn.allowed.withValues(alpha: 0.12) : context.fn.sunken,
            borderRadius: BorderRadius.circular(40),
            border: Border.all(color: on ? context.fn.allowed.withValues(alpha: 0.4) : context.fn.line),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(on ? Icons.wifi_rounded : Icons.wifi_off_rounded, size: 16, color: on ? context.fn.allowed : context.fn.inkMuted),
            const SizedBox(width: 6),
            Text(t, style: context.type.labelMedium),
          ]),
        );
    return _ArtCard(
      child: Wrap(
        spacing: 8,
        runSpacing: 10,
        alignment: WrapAlignment.center,
        children: [
          chip('Gmail', true),
          chip('Chrome', true),
          chip('Teams', true),
          chip('Maps', true),
          chip('Instagram', false),
          chip('Calendar', true),
          chip('TikTok', false),
        ],
      ),
    );
  }
}

class _TimerArt extends StatelessWidget {
  const _TimerArt();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FocusRing(
        progress: 0.35,
        size: 210,
        stroke: 16,
        color: context.colors.primary,
        trackColor: context.fn.line,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('19:30', style: context.type.displayMedium),
            Text('left of 30 min', style: context.type.bodySmall!.copyWith(color: context.fn.inkMuted)),
          ],
        ),
      ),
    );
  }
}

class _ArtCard extends StatelessWidget {
  const _ArtCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 300,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: context.fn.line),
      ),
      child: Center(child: child),
    );
  }
}
