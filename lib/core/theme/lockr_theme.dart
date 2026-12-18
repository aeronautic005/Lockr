import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Lockr's Finovo-inspired Black & Sunset Orange design tokens.
class LockrColors {
  LockrColors._();

  // Warm pitch-black & espresso-obsidian surfaces
  static const canvas = Color(0xFF0A0908);
  static const surface = Color(0xFF141211);
  static const surfaceElevated = Color(0xFF1E1A18);
  static const surfaceSubtle = Color(0xFF0F0E0D);

  // Warm hairline borders
  static const border = Color(0xFF262220);
  static const borderStrong = Color(0xFF3A332E);

  // High-contrast foregrounds
  static const pureWhite = Color(0xFFFFFFFF);
  static const textPrimary = Color(0xFFF6F4F2);
  static const textSecondary = Color(0xFFA69E98);
  static const textMuted = Color(0xFF78706A);

  // Sunset Orange / Tangerine brand accent system
  static const orange = Color(0xFFFF6B2B);
  static const orangeLight = Color(0xFFFFA566);
  static const orangePeach = Color(0xFFFFC799);
  static const orangeDeep = Color(0xFFC94412);

  // Aliases kept so all feature screens automatically harmonize in Black & Orange
  static const slateBlue = orange;
  static const slateBlueMuted = orangeDeep;
  static const warmStone = orangeLight;
  static const warmStoneDark = Color(0xFF140D09);

  // Crisp semantic status colors
  static const statusSafe = Color(0xFF34D399);
  static const statusWarning = Color(0xFFF59E0B);
  static const statusDanger = Color(0xFFEF5350);

  static const LinearGradient orangeGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFA566), Color(0xFFFF6B2B), Color(0xFFE04D15)],
  );

  static const LinearGradient orangeButtonGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFFFF8C4A), Color(0xFFFF6324)],
  );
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
        primary: LockrColors.orange,
        onPrimary: LockrColors.warmStoneDark,
        secondary: LockrColors.orangeLight,
        onSecondary: LockrColors.warmStoneDark,
        tertiary: LockrColors.orangePeach,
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
          borderRadius: BorderRadius.circular(14),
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
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: LockrColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: LockrColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: LockrColors.orange, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: LockrColors.statusDanger),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: LockrColors.orange,
          foregroundColor: LockrColors.warmStoneDark,
          disabledBackgroundColor: LockrColors.surfaceElevated,
          disabledForegroundColor: LockrColors.textMuted,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: LockrColors.textPrimary,
          side: const BorderSide(color: LockrColors.borderStrong),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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
      hoverColor: LockrColors.orange.withValues(alpha: 0.06),
      splashColor: LockrColors.orange.withValues(alpha: 0.09),
      highlightColor: LockrColors.orange.withValues(alpha: 0.04),
      scrollbarTheme: ScrollbarThemeData(
        thumbVisibility: WidgetStateProperty.all(false),
        thickness: WidgetStateProperty.all(5),
        radius: const Radius.circular(8),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.dragged)) {
            return LockrColors.orange.withValues(alpha: 0.7);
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
        indicatorColor: LockrColors.orange.withValues(alpha: 0.16),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return GoogleFonts.inter(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? LockrColors.orange : LockrColors.textSecondary,
          );
        }),
      ),
    );
  }
}
