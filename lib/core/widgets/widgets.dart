import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../data/models/models.dart';
import '../providers.dart';

/// App icon, loaded lazily from the native side, with a monogram fallback.
class AppIcon extends ConsumerWidget {
  const AppIcon({super.key, required this.packageName, required this.label, this.size = 40, this.dimmed = false});

  final String packageName;
  final String label;
  final double size;
  final bool dimmed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final future = ref.watch(iconCacheProvider).get(packageName);
    final radius = BorderRadius.circular(size * 0.28);
    return FutureBuilder<Uint8List?>(
      future: future,
      builder: (context, snap) {
        final bytes = snap.data;
        Widget child = bytes == null
            ? _Monogram(label: label, size: size, radius: radius)
            : ClipRRect(
                borderRadius: radius,
                child: Image.memory(bytes, width: size, height: size, gaplessPlayback: true, filterQuality: FilterQuality.medium),
              );
        if (dimmed) {
          child = Opacity(
            opacity: 0.45,
            child: ColorFiltered(colorFilter: const ColorFilter.matrix(_greyscale), child: child),
          );
        }
        return Semantics(label: label, image: true, child: SizedBox.square(dimension: size, child: child));
      },
    );
  }

  static const _greyscale = <double>[
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 1, 0,
  ];
}

class _Monogram extends StatelessWidget {
  const _Monogram({required this.label, required this.size, required this.radius});
  final String label;
  final double size;
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) {
    final hue = (label.codeUnits.fold<int>(0, (a, c) => a + c) * 37) % 360;
    final bg = HSLColor.fromAHSL(1, hue.toDouble(), 0.45, Theme.of(context).brightness == Brightness.dark ? 0.32 : 0.9).toColor();
    final fg = HSLColor.fromAHSL(1, hue.toDouble(), 0.55, Theme.of(context).brightness == Brightness.dark ? 0.85 : 0.3).toColor();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bg, borderRadius: radius),
      alignment: Alignment.center,
      child: Text(
        label.isEmpty ? '?' : label.characters.first.toUpperCase(),
        style: context.type.titleMedium!.copyWith(color: fg, fontSize: size * 0.42, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Overlapping row of app icons ("+3" when there are more).
class AppIconStack extends ConsumerWidget {
  const AppIconStack({super.key, required this.packages, this.size = 30, this.max = 5, this.ringColor});
  final List<String> packages;
  final double size;
  final int max;
  final Color? ringColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(appNamesProvider);
    final shown = packages.take(max).toList();
    final extra = packages.length - shown.length;
    final ring = ringColor ?? context.colors.surface;
    final step = size * 0.68;
    final width = shown.isEmpty ? 0.0 : step * (shown.length - 1) + size + (extra > 0 ? step : 0);
    return SizedBox(
      height: size + 4,
      width: width + 4,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: i * step,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(color: ring, borderRadius: BorderRadius.circular(size * 0.34)),
                child: AppIcon(packageName: shown[i], label: names[shown[i]] ?? shown[i], size: size),
              ),
            ),
          if (extra > 0)
            Positioned(
              left: shown.length * step,
              child: Container(
                width: size + 4,
                height: size + 4,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: ring, borderRadius: BorderRadius.circular(size * 0.34)),
                child: Text('+$extra', style: context.type.labelMedium),
              ),
            ),
        ],
      ),
    );
  }
}

/// The FocusNet "aperture": a thick ring that closes as the session runs.
class FocusRing extends StatelessWidget {
  const FocusRing({
    super.key,
    required this.progress,
    required this.size,
    required this.color,
    required this.trackColor,
    this.stroke = 14,
    this.child,
  });

  final double progress; // 0..1 elapsed
  final double size;
  final double stroke;
  final Color color;
  final Color trackColor;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: progress.clamp(0, 1)),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => CustomPaint(
        size: Size.square(size),
        painter: _RingPainter(value, color, trackColor, stroke),
        child: SizedBox.square(dimension: size, child: Center(child: child)),
      ),
      child: child,
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.progress, this.color, this.track, this.stroke);
  final double progress;
  final Color color;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final inset = rect.deflate(stroke / 2);
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawArc(inset, 0, math.pi * 2, false, trackPaint);

    // Remaining time is drawn; it shrinks clockwise toward 12 o'clock.
    final remaining = 1 - progress;
    if (remaining <= 0) return;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    final sweep = math.pi * 2 * remaining;
    canvas.drawArc(inset, -math.pi / 2 + (math.pi * 2 - sweep), sweep, false, paint);

    // Leading dot marks "now".
    final angle = -math.pi / 2 + (math.pi * 2 - sweep);
    final r = inset.width / 2;
    final c = inset.center + Offset(math.cos(angle) * r, math.sin(angle) * r);
    canvas.drawCircle(c, stroke * 0.32, Paint()..color = track.withValues(alpha: 1));
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color || old.track != track || old.stroke != stroke;
}

/// Grouped container for list rows, like a settings section.
class Section extends StatelessWidget {
  const Section({super.key, required this.children, this.title, this.trailing, this.footer, this.padding});
  final String? title;
  final Widget? trailing;
  final String? footer;
  final List<Widget> children;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      rows.add(children[i]);
      if (i < children.length - 1) rows.add(Divider(indent: 16, endIndent: 16, color: context.fn.line));
    }
    return Padding(
      padding: padding ?? const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
              child: Row(
                children: [
                  Expanded(child: Text(title!, style: context.type.titleSmall!.copyWith(color: context.fn.inkMuted))),
                  ?trailing,
                ],
              ),
            ),
          Material(
            color: context.colors.surface,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: context.fn.line),
            ),
            child: Column(children: rows),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
              child: Text(footer!, style: context.type.bodySmall!.copyWith(color: context.fn.inkMuted)),
            ),
        ],
      ),
    );
  }
}

enum NetState { allowed, blocked, unavailable }

/// Dot + word status, never color alone.
class NetStatusLabel extends StatelessWidget {
  const NetStatusLabel(this.state, {super.key, this.compact = false});
  final NetState state;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final (color, text) = switch (state) {
      NetState.allowed => (context.fn.allowed, 'Online'),
      NetState.blocked => (context.fn.blocked, 'Offline'),
      NetState.unavailable => (context.fn.unavailable, 'Protected'),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(text, style: context.type.labelSmall!.copyWith(color: color, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

/// Profile glyph in a soft tile.
class ProfileGlyph extends StatelessWidget {
  const ProfileGlyph(this.icon, {super.key, this.size = 44, this.onDark = false});
  final ProfileIcon icon;
  final double size;
  final bool onDark;

  static IconData iconData(ProfileIcon i) => switch (i) {
        ProfileIcon.meeting => Icons.groups_2_outlined,
        ProfileIcon.work => Icons.work_outline_rounded,
        ProfileIcon.study => Icons.menu_book_outlined,
        ProfileIcon.sleep => Icons.bedtime_outlined,
        ProfileIcon.personal => Icons.spa_outlined,
        ProfileIcon.deep => Icons.center_focus_strong_outlined,
        ProfileIcon.custom => Icons.tune_rounded,
        ProfileIcon.reading => Icons.auto_stories_outlined,
        ProfileIcon.workout => Icons.fitness_center_rounded,
        ProfileIcon.commute => Icons.directions_transit_outlined,
      };

  static Color tint(ProfileIcon i) => switch (i) {
        ProfileIcon.meeting => const Color(0xFF6366F1),
        ProfileIcon.work => const Color(0xFF0EA5E9),
        ProfileIcon.study => const Color(0xFF14B8A6),
        ProfileIcon.sleep => const Color(0xFF8B5CF6),
        ProfileIcon.personal => const Color(0xFFEC4899),
        ProfileIcon.deep => const Color(0xFF4338CA),
        ProfileIcon.custom => const Color(0xFF64748B),
        ProfileIcon.reading => const Color(0xFFF59E0B),
        ProfileIcon.workout => const Color(0xFF22C55E),
        ProfileIcon.commute => const Color(0xFF0891B2),
      };

  @override
  Widget build(BuildContext context) {
    final c = tint(icon);
    final dark = Theme.of(context).brightness == Brightness.dark || onDark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: c.withValues(alpha: dark ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(iconData(icon), size: size * 0.5, color: dark ? Color.lerp(c, Colors.white, 0.45) : c),
    );
  }
}

/// Inline message for errors / warnings, with an optional action.
class Notice extends StatelessWidget {
  const Notice({super.key, required this.message, this.tone = NoticeTone.warning, this.action, this.onAction, this.icon});
  final String message;
  final NoticeTone tone;
  final String? action;
  final VoidCallback? onAction;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final color = switch (tone) {
      NoticeTone.warning => FNColors.amber,
      NoticeTone.error => context.fn.blocked,
      NoticeTone.info => context.colors.primary,
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon ?? (tone == NoticeTone.info ? Icons.info_outline_rounded : Icons.error_outline_rounded), size: 20, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: context.type.bodySmall)),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}

enum NoticeTone { warning, error, info }

/// Big title used at the top of each tab.
class ScreenTitle extends StatelessWidget {
  const ScreenTitle(this.title, {super.key, this.subtitle, this.trailing});
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.type.headlineLarge),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(subtitle!, style: context.type.bodyMedium!.copyWith(color: context.fn.inkMuted)),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

Future<void> showMessage(BuildContext context, String text) async {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}
