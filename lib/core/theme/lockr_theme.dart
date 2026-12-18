import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Lockr's pitch-black / obsidian design tokens inspired by matte bento
/// dashboards (Image 2 colorway + Image 1 & 5 workspace hierarchy).
class LockrColors {
  LockrColors._();

  // Core monochrome surfaces
  static const canvas = Color(0xFF0A0A0C);
  static const surface = Color(0xFF141417);
  static const surfaceElevated = Color(0xFF1C1C21);
  static const surfaceSubtle = Color(0xFF101013);

  // Hairline borders
  static const border = Color(0xFF26262B);
  static const borderStrong = Color(0xFF36363E);

  // High-contrast monochrome foregrounds (tuned for crisp dark-mode legibility)
  static const pureWhite = Color(0xFFFFFFFF);
  static const textPrimary = Color(0xFFF5F5F7);
  static const textSecondary = Color(0xFFA0A0AB);
  static const textMuted = Color(0xFF787885);

  // Selective muted bento accent surfaces (Image 2 approach)
  static const slateBlue = Color(0xFF52678A);
  static const slateBlueMuted = Color(0xFF3A4A66);
  static const warmStone = Color(0xFFC2C0B6);
  static const warmStoneDark = Color(0xFF1A1A18);

  // Desaturated semantic security indicators
  static const statusSafe = Color(0xFF5E9E7A);
  static const statusWarning = Color(0xFFC49A52);
  static const statusDanger = Color(0xFFC25A5A);
}

class LockrText {
  LockrText._();

  static TextStyle mono({
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.w500,
    Color color = LockrColors.textPrimary,
    double letterSpacing = 0.2,
    double? height,
  }) {
    return GoogleFonts.jetBrainsMono(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }
}

class LockrTheme {
  LockrTheme._();

  static ThemeData dark() {
    final base = ThemeData.dark(useMaterial3: true);
    final interTextTheme = GoogleFonts.interTextTheme(base.textTheme).apply(
      bodyColor: LockrColors.textPrimary,
      displayColor: LockrColors.textPrimary,
    );

    return base.copyWith(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: LockrColors.canvas,
      canvasColor: LockrColors.canvas,
      colorScheme: const ColorScheme.dark(
        surface: LockrColors.surface,
        onSurface: LockrColors.textPrimary,
        primary: LockrColors.pureWhite,
        onPrimary: LockrColors.canvas,
        secondary: LockrColors.slateBlue,
        onSecondary: LockrColors.pureWhite,
        tertiary: LockrColors.warmStone,
        onTertiary: LockrColors.warmStoneDark,
        error: LockrColors.statusDanger,
        onError: LockrColors.pureWhite,
        outline: LockrColors.border,
        outlineVariant: LockrColors.borderStrong,
      ),
      textTheme: interTextTheme,
      dividerTheme: const DividerThemeData(
        color: LockrColors.border,
        thickness: 1,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: LockrColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: LockrColors.border, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: LockrColors.surfaceSubtle,
        hintStyle: const TextStyle(color: LockrColors.textMuted, fontSize: 14),
        labelStyle:
            const TextStyle(color: LockrColors.textSecondary, fontSize: 13),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: LockrColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: LockrColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: LockrColors.pureWhite, width: 1.2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: LockrColors.statusDanger),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: LockrColors.pureWhite,
          foregroundColor: LockrColors.canvas,
          disabledBackgroundColor: LockrColors.surfaceElevated,
          disabledForegroundColor: LockrColors.textMuted,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: LockrColors.textPrimary,
          side: const BorderSide(color: LockrColors.borderStrong),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: LockrColors.canvas,
        foregroundColor: LockrColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      hoverColor: LockrColors.pureWhite.withValues(alpha: 0.04),
      splashColor: LockrColors.pureWhite.withValues(alpha: 0.06),
      highlightColor: LockrColors.pureWhite.withValues(alpha: 0.03),
      scrollbarTheme: ScrollbarThemeData(
        thumbVisibility: WidgetStateProperty.all(false),
        thickness: WidgetStateProperty.all(5),
        radius: const Radius.circular(8),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.dragged)) {
            return LockrColors.textMuted;
          }
          return LockrColors.borderStrong;
        }),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: LockrColors.surfaceElevated,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: LockrColors.borderStrong),
        ),
        textStyle: GoogleFonts.jetBrainsMono(
          fontSize: 11,
          color: LockrColors.textPrimary,
        ),
        waitDuration: const Duration(milliseconds: 450),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: LockrColors.canvas,
        indicatorColor: LockrColors.surfaceElevated,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return GoogleFonts.inter(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected
                ? LockrColors.pureWhite
                : LockrColors.textSecondary,
          );
        }),
      ),
    );
  }
}
