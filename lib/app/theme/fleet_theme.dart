import 'package:material_ui/material_ui.dart';

abstract final class FleetColors {
  static const red = Color(0xFFA52D26);
  static const redDark = Color(0xFF76241F);
  static const warm = Color(0xFFDCC6BD);
  static const redWash = Color(0xFFF3DFDB);
  static const background = Color(0xFFF5F4F1);
  static const surface = Color(0xFFFFFFFF);
  static const alternate = Color(0xFFEDEBE7);
  static const ink = Color(0xFF1C1C1C);
  static const muted = Color(0xFF62625E);
  static const border = Color(0xFFE5E3DF);
  static const green = Color(0xFF43845B);
  static const amber = Color(0xFFD59A37);
  static const error = Color(0xFFC33E35);
}

abstract final class FleetSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const section = 40.0;
  static const maxContent = 1152.0;
  static const desktop = 768.0;
}

abstract final class FleetRadius {
  static const control = BorderRadius.all(Radius.circular(10));
  static const panel = BorderRadius.all(Radius.circular(14));
  static const hero = BorderRadius.all(Radius.circular(24));
}

abstract final class FleetMotion {
  static const standard = Duration(milliseconds: 180);
}

abstract final class FleetElevation {
  static const overlay = 12.0;
}

ThemeData fleetTheme() {
  const controlShape = RoundedRectangleBorder(
    borderRadius: FleetRadius.control,
  );
  const panelShape = RoundedRectangleBorder(borderRadius: FleetRadius.panel);
  const fieldBorder = OutlineInputBorder(
    borderRadius: FleetRadius.control,
    borderSide: BorderSide(color: Color(0xFFA5A5A0)),
  );
  const focusBorder = OutlineInputBorder(
    borderRadius: FleetRadius.control,
    borderSide: BorderSide(color: FleetColors.red, width: 2),
  );
  final scheme = ColorScheme.fromSeed(seedColor: FleetColors.red).copyWith(
    primary: FleetColors.red,
    onPrimary: Colors.white,
    secondary: FleetColors.redDark,
    secondaryContainer: FleetColors.redWash,
    onSecondaryContainer: FleetColors.redDark,
    surface: FleetColors.surface,
    onSurface: FleetColors.ink,
    onSurfaceVariant: FleetColors.muted,
    error: FleetColors.error,
    outline: FleetColors.muted,
    outlineVariant: FleetColors.border,
  );
  const heading = TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w700);
  const label = TextStyle(fontWeight: FontWeight.w600);
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: FleetColors.background,
    fontFamily: 'Inter',
    dividerColor: FleetColors.border,
    textTheme: TextTheme(
      displayMedium: heading.copyWith(
        fontSize: 58,
        height: 1.01,
        letterSpacing: -3.2,
      ),
      headlineLarge: heading.copyWith(
        fontSize: 38,
        height: 1.08,
        letterSpacing: -1.7,
      ),
      headlineMedium: heading.copyWith(
        fontSize: 30,
        height: 1.12,
        letterSpacing: -1.1,
      ),
      headlineSmall: heading.copyWith(
        fontSize: 25,
        height: 1.2,
        letterSpacing: -.75,
      ),
      titleLarge: heading.copyWith(
        fontSize: 21,
        height: 1.24,
        letterSpacing: -.45,
      ),
      titleMedium: label.copyWith(fontSize: 15, height: 1.3),
      bodyLarge: const TextStyle(fontSize: 15, height: 1.45),
      bodyMedium: const TextStyle(fontSize: 14, height: 1.42),
      bodySmall: const TextStyle(fontSize: 12, height: 1.35),
      labelLarge: label.copyWith(fontSize: 14),
      labelMedium: label.copyWith(fontSize: 12),
      labelSmall: label.copyWith(fontSize: 11),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: FleetColors.surface,
      foregroundColor: FleetColors.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: controlShape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(44, 44),
        shape: controlShape,
        foregroundColor: FleetColors.ink,
        side: const BorderSide(color: FleetColors.border),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 44),
        shape: controlShape,
      ),
    ),
    dialogTheme: const DialogThemeData(
      elevation: FleetElevation.overlay,
      backgroundColor: FleetColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: panelShape,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: FleetColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(10)),
      ),
      showDragHandle: true,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: FleetColors.surface,
      contentPadding: EdgeInsets.symmetric(
        horizontal: FleetSpace.lg,
        vertical: FleetSpace.lg,
      ),
      border: fieldBorder,
      enabledBorder: fieldBorder,
      focusedBorder: focusBorder,
    ),
  );
}
