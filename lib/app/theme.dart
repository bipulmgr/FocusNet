import 'package:material_ui/material_ui.dart';

/// FocusNet design tokens.
///
/// Palette comes from the product brief. Display type is Bricolage
/// Grotesque (used for the countdown and headings: it gives the timer its
/// character), body/UI type is Figtree. Both are bundled under
/// `assets/fonts` (SIL OFL), so the app never fetches fonts at runtime.
class FNColors {
  static const indigo = Color(0xFF6366F1);
  static const indigoDeep = Color(0xFF4338CA);
  static const indigoSoft = Color(0xFFA5B4FC);
  static const teal = Color(0xFF14B8A6);
  static const green = Color(0xFF22C55E);
  static const red = Color(0xFFEF4444);
  static const amber = Color(0xFFF59E0B);

  static const lightBg = Color(0xFFF8FAFC);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightSunken = Color(0xFFF1F5F9);
  static const lightInk = Color(0xFF0F172A);
  static const lightInkMuted = Color(0xFF64748B);
  static const lightLine = Color(0xFFE2E8F0);

  static const darkBg = Color(0xFF0F172A);
  static const darkSurface = Color(0xFF172033);
  static const darkSunken = Color(0xFF1E293B);
  static const darkInk = Color(0xFFF1F5F9);
  static const darkInkMuted = Color(0xFF94A3B8);
  static const darkLine = Color(0xFF26334A);
}

/// Extra semantic colors not covered by [ColorScheme].
@immutable
class FNPalette extends ThemeExtension<FNPalette> {
  const FNPalette({
    required this.sunken,
    required this.line,
    required this.inkMuted,
    required this.allowed,
    required this.blocked,
    required this.unavailable,
    required this.heroActive,
    required this.onHeroActive,
  });

  final Color sunken;
  final Color line;
  final Color inkMuted;
  final Color allowed;
  final Color blocked;
  final Color unavailable;
  final Color heroActive;
  final Color onHeroActive;

  static const light = FNPalette(
    sunken: FNColors.lightSunken,
    line: FNColors.lightLine,
    inkMuted: FNColors.lightInkMuted,
    allowed: Color(0xFF16A34A),
    blocked: Color(0xFFDC2626),
    unavailable: Color(0xFF94A3B8),
    heroActive: FNColors.indigoDeep,
    onHeroActive: Colors.white,
  );

  static const dark = FNPalette(
    sunken: FNColors.darkSunken,
    line: FNColors.darkLine,
    inkMuted: FNColors.darkInkMuted,
    allowed: FNColors.green,
    blocked: Color(0xFFF87171),
    unavailable: Color(0xFF64748B),
    heroActive: Color(0xFF3730A3),
    onHeroActive: Colors.white,
  );

  @override
  FNPalette copyWith() => this;

  @override
  FNPalette lerp(ThemeExtension<FNPalette>? other, double t) {
    if (other is! FNPalette) return this;
    return FNPalette(
      sunken: Color.lerp(sunken, other.sunken, t)!,
      line: Color.lerp(line, other.line, t)!,
      inkMuted: Color.lerp(inkMuted, other.inkMuted, t)!,
      allowed: Color.lerp(allowed, other.allowed, t)!,
      blocked: Color.lerp(blocked, other.blocked, t)!,
      unavailable: Color.lerp(unavailable, other.unavailable, t)!,
      heroActive: Color.lerp(heroActive, other.heroActive, t)!,
      onHeroActive: Color.lerp(onHeroActive, other.onHeroActive, t)!,
    );
  }
}

extension FNThemeX on BuildContext {
  FNPalette get fn => Theme.of(this).extension<FNPalette>()!;
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get type => Theme.of(this).textTheme;
}

const _display = 'Bricolage';
const _body = 'Figtree';

TextStyle _d(double size, FontWeight w, {double height = 1.1, double spacing = -0.5}) => TextStyle(
      fontFamily: _display,
      fontSize: size,
      fontWeight: w,
      height: height,
      letterSpacing: spacing,
      fontVariations: [FontVariation.weight(w.value.toDouble()), const FontVariation('opsz', 48)],
    );

TextStyle _b(double size, FontWeight w, {double height = 1.4, double spacing = 0}) => TextStyle(
      fontFamily: _body,
      fontSize: size,
      fontWeight: w,
      height: height,
      letterSpacing: spacing,
      fontVariations: [FontVariation.weight(w.value.toDouble())],
    );

TextTheme _textTheme(Color ink, Color muted) => TextTheme(
      displayLarge: _d(72, FontWeight.w600, height: 1.0, spacing: -2.5),
      displayMedium: _d(52, FontWeight.w600, height: 1.0, spacing: -1.6),
      displaySmall: _d(40, FontWeight.w600, height: 1.05, spacing: -1.2),
      headlineLarge: _d(34, FontWeight.w600, height: 1.1, spacing: -0.9),
      headlineMedium: _d(28, FontWeight.w600, height: 1.15, spacing: -0.6),
      headlineSmall: _d(22, FontWeight.w600, height: 1.2, spacing: -0.3),
      titleLarge: _b(19, FontWeight.w700, height: 1.25, spacing: -0.2),
      titleMedium: _b(16, FontWeight.w600, height: 1.3),
      titleSmall: _b(14, FontWeight.w600, height: 1.3),
      bodyLarge: _b(16, FontWeight.w400, height: 1.5),
      bodyMedium: _b(15, FontWeight.w400, height: 1.45),
      bodySmall: _b(13, FontWeight.w400, height: 1.4),
      labelLarge: _b(15, FontWeight.w600, height: 1.2),
      labelMedium: _b(13, FontWeight.w600, height: 1.2),
      labelSmall: _b(12, FontWeight.w500, height: 1.2, spacing: 0.1),
    ).apply(bodyColor: ink, displayColor: ink);

ThemeData buildTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final palette = isDark ? FNPalette.dark : FNPalette.light;
  final bg = isDark ? FNColors.darkBg : FNColors.lightBg;
  final surface = isDark ? FNColors.darkSurface : FNColors.lightSurface;
  final ink = isDark ? FNColors.darkInk : FNColors.lightInk;

  final scheme = ColorScheme(
    brightness: brightness,
    primary: FNColors.indigo,
    onPrimary: Colors.white,
    primaryContainer: isDark ? const Color(0xFF2E2F6B) : const Color(0xFFE0E7FF),
    onPrimaryContainer: isDark ? FNColors.indigoSoft : const Color(0xFF312E81),
    secondary: FNColors.teal,
    onSecondary: Colors.white,
    secondaryContainer: isDark ? const Color(0xFF113B3A) : const Color(0xFFCCFBF1),
    onSecondaryContainer: isDark ? const Color(0xFF5EEAD4) : const Color(0xFF134E4A),
    error: FNColors.red,
    onError: Colors.white,
    surface: surface,
    onSurface: ink,
    onSurfaceVariant: palette.inkMuted,
    surfaceContainerLowest: bg,
    surfaceContainerLow: isDark ? const Color(0xFF131C2E) : const Color(0xFFF8FAFC),
    surfaceContainer: palette.sunken,
    surfaceContainerHigh: isDark ? const Color(0xFF243049) : const Color(0xFFE2E8F0),
    surfaceContainerHighest: isDark ? const Color(0xFF2B3954) : const Color(0xFFCBD5E1),
    outline: palette.line,
    outlineVariant: palette.line,
  );

  final text = _textTheme(ink, palette.inkMuted);

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    canvasColor: bg,
    fontFamily: _body,
    textTheme: text,
    extensions: [palette],
    splashFactory: InkSparkle.splashFactory,
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      foregroundColor: ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.primaryContainer,
      height: 68,
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => text.labelSmall!.copyWith(
          color: s.contains(WidgetState.selected) ? ink : palette.inkMuted,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? scheme.onPrimaryContainer : palette.inkMuted,
          size: 24,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 54),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 50),
        foregroundColor: ink,
        side: BorderSide(color: palette.line, width: 1.2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 44),
        textStyle: text.labelLarge,
        foregroundColor: isDark ? FNColors.indigoSoft : FNColors.indigo,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: surface,
      selectedColor: scheme.primaryContainer,
      side: BorderSide(color: palette.line),
      labelStyle: text.labelMedium!.copyWith(color: ink),
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      showCheckmark: false,
    ),
    switchTheme: SwitchThemeData(
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      thumbColor: WidgetStateProperty.all(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? FNColors.indigo : scheme.surfaceContainerHighest,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.sunken,
      hintStyle: text.bodyMedium!.copyWith(color: palette.inkMuted),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    dividerTheme: DividerThemeData(color: palette.line, thickness: 1, space: 1),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      minVerticalPadding: 12,
      titleTextStyle: text.titleMedium,
      subtitleTextStyle: text.bodySmall!.copyWith(color: palette.inkMuted),
      iconColor: palette.inkMuted,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: isDark ? FNColors.darkSunken : FNColors.lightInk,
      contentTextStyle: text.bodyMedium!.copyWith(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
