import 'package:material_ui/material_ui.dart';

class LangCatRadii {
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 28;
  static const double pill = 999;
}

class LangCatColors {
  // Brand Indigo-Iris
  static const Color primary = Color(0xFF5B6AF0);
  static const Color primaryDark = Color(0xFF4756D9);
  static const Color primarySoft = Color(0xFFEEF0FE);
  static const Color primarySoftDark = Color(0xFF23284A);

  // Semantic FSRS rating colors
  static const Color again = Color(0xFFE55353);
  static const Color againSoft = Color(0xFFFDECEC);
  static const Color againSoftDark = Color(0xFF3A1E22);

  static const Color hard = Color(0xFFE8922D);
  static const Color hardSoft = Color(0xFFFEF3E6);
  static const Color hardSoftDark = Color(0xFF3B2A18);

  static const Color good = Color(0xFF22A06B);
  static const Color goodSoft = Color(0xFFE8F7F0);
  static const Color goodSoftDark = Color(0xFF163428);

  static const Color easy = Color(0xFF3A82F6);
  static const Color easySoft = Color(0xFFEAF2FF);
  static const Color easySoftDark = Color(0xFF192B47);

  // Light surfaces
  static const Color lightBg = Color(0xFFF6F7FB);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceAlt = Color(0xFFF0F2F7);
  static const Color lightBorder = Color(0xFFE6E9F0);
  static const Color lightText = Color(0xFF181B25);
  static const Color lightTextSecondary = Color(0xFF666E82);
  static const Color lightTextMuted = Color(0xFF9AA1B2);

  // Dark surfaces
  static const Color darkBg = Color(0xFF0E1016);
  static const Color darkSurface = Color(0xFF171A23);
  static const Color darkSurfaceAlt = Color(0xFF1F2430);
  static const Color darkBorder = Color(0xFF292F3E);
  static const Color darkText = Color(0xFFF2F4F8);
  static const Color darkTextSecondary = Color(0xFFA0A7B8);
  static const Color darkTextMuted = Color(0xFF6C7385);
}

class LangCatPalette {
  final bool isDark;
  final Color bg;
  final Color surface;
  final Color surfaceAlt;
  final Color border;
  final Color text;
  final Color textSecondary;
  final Color textMuted;
  final Color primary;
  final Color primarySoft;

  const LangCatPalette._({
    required this.isDark,
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.text,
    required this.textSecondary,
    required this.textMuted,
    required this.primary,
    required this.primarySoft,
  });

  static LangCatPalette of(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return dark ? darkPalette : lightPalette;
  }

  static const lightPalette = LangCatPalette._(
    isDark: false,
    bg: LangCatColors.lightBg,
    surface: LangCatColors.lightSurface,
    surfaceAlt: LangCatColors.lightSurfaceAlt,
    border: LangCatColors.lightBorder,
    text: LangCatColors.lightText,
    textSecondary: LangCatColors.lightTextSecondary,
    textMuted: LangCatColors.lightTextMuted,
    primary: LangCatColors.primary,
    primarySoft: LangCatColors.primarySoft,
  );

  static const darkPalette = LangCatPalette._(
    isDark: true,
    bg: LangCatColors.darkBg,
    surface: LangCatColors.darkSurface,
    surfaceAlt: LangCatColors.darkSurfaceAlt,
    border: LangCatColors.darkBorder,
    text: LangCatColors.darkText,
    textSecondary: LangCatColors.darkTextSecondary,
    textMuted: LangCatColors.darkTextMuted,
    primary: Color(0xFF7B87F5),
    primarySoft: LangCatColors.primarySoftDark,
  );
}

class LangCatTheme {
  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: LangCatColors.primary,
        brightness: Brightness.light,
        primary: LangCatColors.primary,
        surface: LangCatColors.lightSurface,
      ),
      scaffoldBackgroundColor: LangCatColors.lightBg,
      splashFactory: InkSparkle.splashFactory,
    );
    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: LangCatColors.lightText,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
        iconTheme: IconThemeData(color: LangCatColors.lightText),
      ),
      dividerTheme: const DividerThemeData(
        color: LangCatColors.lightBorder,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: LangCatColors.lightText,
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LangCatRadii.md),
        ),
      ),
      textTheme: base.textTheme.apply(
        bodyColor: LangCatColors.lightText,
        displayColor: LangCatColors.lightText,
      ),
    );
  }

  static ThemeData dark() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: LangCatColors.primary,
        brightness: Brightness.dark,
        primary: const Color(0xFF7B87F5),
        surface: LangCatColors.darkSurface,
      ),
      scaffoldBackgroundColor: LangCatColors.darkBg,
      splashFactory: InkSparkle.splashFactory,
    );
    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: LangCatColors.darkText,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
        iconTheme: IconThemeData(color: LangCatColors.darkText),
      ),
      dividerTheme: const DividerThemeData(
        color: LangCatColors.darkBorder,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: LangCatColors.darkSurfaceAlt,
        contentTextStyle: const TextStyle(
          color: LangCatColors.darkText,
          fontSize: 14,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LangCatRadii.md),
        ),
      ),
      textTheme: base.textTheme.apply(
        bodyColor: LangCatColors.darkText,
        displayColor: LangCatColors.darkText,
      ),
    );
  }
}
