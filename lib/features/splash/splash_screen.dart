import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/widgets/widgets.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    // Warm up native state and local data in parallel with a short beat.
    Future<void> safe(Future<Object?> f) async {
      try {
        await f;
      } catch (_) {
        // Screens show their own errors; the splash never blocks on them.
      }
    }

    await Future.wait([
      safe(ref.read(capabilitiesProvider.future)),
      safe(ref.read(profilesProvider.future)),
      Future<void>.delayed(const Duration(milliseconds: 700)),
    ]);
    ref.read(historySyncProvider).sync();
    if (!mounted) return;
    final onboarded = ref.read(settingsProvider).onboardingCompleted;
    context.go(onboarded ? '/home' : '/onboarding');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const FocusNetMark(size: 88),
            const SizedBox(height: 20),
            Text('FocusNet', style: context.type.headlineLarge),
            const SizedBox(height: 6),
            Text('Control your connection. Protect your focus.', style: context.type.bodyMedium!.copyWith(color: context.fn.inkMuted)),
            const SizedBox(height: 36),
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4, color: context.colors.primary),
            ),
          ],
        ),
      ),
    );
  }
}

/// Logo: the aperture ring with a small open gap, and a centre dot.
class FocusNetMark extends StatelessWidget {
  const FocusNetMark({super.key, this.size = 64});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'FocusNet',
      child: FocusRing(
        progress: 0.14,
        size: size,
        stroke: size * 0.15,
        color: context.colors.primary,
        trackColor: context.colors.primary.withValues(alpha: 0.0),
        child: Container(
          width: size * 0.24,
          height: size * 0.24,
          decoration: const BoxDecoration(color: FNColors.teal, shape: BoxShape.circle),
        ),
      ),
    );
  }
}
