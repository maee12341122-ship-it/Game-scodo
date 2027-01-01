import 'package:material_ui/material_ui.dart';

abstract final class MaydanColors {
  static const ink = Color(0xFF17223B);
  static const inkSoft = Color(0xFF263451);
  static const paper = Color(0xFFF6F4EF);
  static const card = Color(0xFFFFFEFC);
  static const coral = Color(0xFFFF684A);
  static const yellow = Color(0xFFFFD166);
  static const mint = Color(0xFF35BFA5);
  static const blue = Color(0xFF5D76E8);
  static const lilac = Color(0xFF9475D5);
  static const rose = Color(0xFFD9799C);
  static const muted = Color(0xFF778197);
  static const line = Color(0xFFE7E3DB);
  static const success = Color(0xFF138A69);
  static const danger = Color(0xFFD94D4D);
}

class MaydanTheme {
  const MaydanTheme._();

  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: MaydanColors.blue,
      brightness: Brightness.light,
      primary: MaydanColors.ink,
      secondary: MaydanColors.coral,
      surface: MaydanColors.paper,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: MaydanColors.paper,
      fontFamily: 'Roboto',
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
      textTheme: const TextTheme(
        displayLarge: TextStyle(
          fontSize: 42,
          height: 1.08,
          fontWeight: FontWeight.w900,
          letterSpacing: -1.4,
          color: MaydanColors.ink,
        ),
        displayMedium: TextStyle(
          fontSize: 34,
          height: 1.12,
          fontWeight: FontWeight.w900,
          letterSpacing: -0.8,
          color: MaydanColors.ink,
        ),
        headlineLarge: TextStyle(
          fontSize: 28,
          height: 1.2,
          fontWeight: FontWeight.w800,
          color: MaydanColors.ink,
        ),
        headlineMedium: TextStyle(
          fontSize: 23,
          height: 1.25,
          fontWeight: FontWeight.w800,
          color: MaydanColors.ink,
        ),
        titleLarge: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: MaydanColors.ink,
        ),
        titleMedium: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: MaydanColors.ink,
        ),
        bodyLarge: TextStyle(
          fontSize: 16,
          height: 1.55,
          color: MaydanColors.ink,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          height: 1.5,
          color: MaydanColors.inkSoft,
        ),
        bodySmall: TextStyle(
          fontSize: 12,
          height: 1.4,
          color: MaydanColors.muted,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: MaydanColors.paper,
        foregroundColor: MaydanColors.ink,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w800,
          color: MaydanColors.ink,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: MaydanColors.card,
        elevation: 0,
        height: 72,
        indicatorColor: MaydanColors.yellow.withValues(alpha: 0.35),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w800
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? MaydanColors.ink
                : MaydanColors.muted,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: MaydanColors.card,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: MaydanColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: MaydanColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: MaydanColors.blue, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: MaydanColors.ink,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 54),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(17),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 15,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: MaydanColors.ink,
          minimumSize: const Size(48, 50),
          side: const BorderSide(color: MaydanColors.line),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: MaydanColors.card,
        selectedColor: MaydanColors.yellow,
        side: const BorderSide(color: MaydanColors.line),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        labelStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    );
  }
}
