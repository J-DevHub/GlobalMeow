import 'package:material_ui/material_ui.dart';

class GlobalMeowRadii {
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 28;
  static const double pill = 999;
}

class GlobalMeowColors {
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

class GlobalMeowPalette {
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

  const GlobalMeowPalette._({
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

  static GlobalMeowPalette of(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return dark ? darkPalette : lightPalette;
  }

  static const lightPalette = GlobalMeowPalette._(
    isDark: false,
    bg: GlobalMeowColors.lightBg,
    surface: GlobalMeowColors.lightSurface,
    surfaceAlt: GlobalMeowColors.lightSurfaceAlt,
    border: GlobalMeowColors.lightBorder,
    text: GlobalMeowColors.lightText,
    textSecondary: GlobalMeowColors.lightTextSecondary,
    textMuted: GlobalMeowColors.lightTextMuted,
    primary: GlobalMeowColors.primary,
    primarySoft: GlobalMeowColors.primarySoft,
  );

  static const darkPalette = GlobalMeowPalette._(
    isDark: true,
    bg: GlobalMeowColors.darkBg,
    surface: GlobalMeowColors.darkSurface,
    surfaceAlt: GlobalMeowColors.darkSurfaceAlt,
    border: GlobalMeowColors.darkBorder,
    text: GlobalMeowColors.darkText,
    textSecondary: GlobalMeowColors.darkTextSecondary,
    textMuted: GlobalMeowColors.darkTextMuted,
    primary: Color(0xFF7B87F5),
    primarySoft: GlobalMeowColors.primarySoftDark,
  );
}

class GlobalMeowTheme {
  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: GlobalMeowColors.primary,
        brightness: Brightness.light,
        primary: GlobalMeowColors.primary,
        surface: GlobalMeowColors.lightSurface,
      ),
      scaffoldBackgroundColor: GlobalMeowColors.lightBg,
      splashFactory: InkSparkle.splashFactory,
    );
    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: GlobalMeowColors.lightText,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
        iconTheme: IconThemeData(color: GlobalMeowColors.lightText),
      ),
      dividerTheme: const DividerThemeData(
        color: GlobalMeowColors.lightBorder,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: GlobalMeowColors.lightText,
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
        ),
      ),
      textTheme: base.textTheme.apply(
        bodyColor: GlobalMeowColors.lightText,
        displayColor: GlobalMeowColors.lightText,
      ),
    );
  }

  static ThemeData dark() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: GlobalMeowColors.primary,
        brightness: Brightness.dark,
        primary: const Color(0xFF7B87F5),
        surface: GlobalMeowColors.darkSurface,
      ),
      scaffoldBackgroundColor: GlobalMeowColors.darkBg,
      splashFactory: InkSparkle.splashFactory,
    );
    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: GlobalMeowColors.darkText,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
        iconTheme: IconThemeData(color: GlobalMeowColors.darkText),
      ),
      dividerTheme: const DividerThemeData(
        color: GlobalMeowColors.darkBorder,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: GlobalMeowColors.darkSurfaceAlt,
        contentTextStyle: const TextStyle(
          color: GlobalMeowColors.darkText,
          fontSize: 14,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(GlobalMeowRadii.md),
        ),
      ),
      textTheme: base.textTheme.apply(
        bodyColor: GlobalMeowColors.darkText,
        displayColor: GlobalMeowColors.darkText,
      ),
    );
  }
}
