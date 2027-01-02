import 'package:flutter/foundation.dart';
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
  static const inkSoft = Color(0xFF2B2B29);
  static const muted = Color(0xFF5A5A55);
  static const border = Color(0xFFE5E3DF);
  static const green = Color(0xFF3A764F);
  static const amber = Color(0xFFB57C18);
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
  static const maxContent = 1240.0;
  static const desktop = 768.0;
  static const wideDesktop = 1040.0;
}

abstract final class FleetRadius {
  static const control = BorderRadius.all(Radius.circular(12));
  static const panel = BorderRadius.all(Radius.circular(20));
  static const hero = BorderRadius.all(Radius.circular(26));
  static const pill = BorderRadius.all(Radius.circular(999));
}

abstract final class FleetShadows {
  static const bento = <BoxShadow>[
    BoxShadow(color: Color(0x0F1C1C1C), blurRadius: 22, offset: Offset(0, 6)),
    BoxShadow(color: Color(0x061C1C1C), blurRadius: 4, offset: Offset(0, 1)),
  ];

  static const floatingDock = <BoxShadow>[
    BoxShadow(color: Color(0x2E1C1C1C), blurRadius: 28, offset: Offset(0, 10)),
    BoxShadow(color: Color(0x141C1C1C), blurRadius: 6, offset: Offset(0, 2)),
  ];

  static const sheet = <BoxShadow>[
    BoxShadow(color: Color(0x1F1C1C1C), blurRadius: 28, offset: Offset(0, -6)),
  ];
}

abstract final class FleetMotion {
  static const standard = Duration(milliseconds: 180);
  static const medium = Duration(milliseconds: 260);
  static const curve = Curves.easeOutCubic;
}

abstract final class FleetElevation {
  static const overlay = 12.0;
}

const _webHeading = TextStyle(
  fontFamily: 'Manrope',
  fontWeight: FontWeight.w700,
  letterSpacing: -0.25,
);
const _webBody = TextStyle(
  fontFamily: 'Inter',
  fontWeight: FontWeight.w400,
  letterSpacing: 0,
);
const _webLabel = TextStyle(
  fontFamily: 'Inter',
  fontWeight: FontWeight.w600,
  letterSpacing: 0,
);

TextTheme _fleetWebTypography() => TextTheme(
  displayLarge: _webHeading.copyWith(fontSize: 56, height: 1.1),
  displayMedium: _webHeading.copyWith(fontSize: 48, height: 1.12),
  displaySmall: _webHeading.copyWith(fontSize: 40, height: 1.16),
  headlineLarge: _webHeading.copyWith(fontSize: 36, height: 1.16),
  headlineMedium: _webHeading.copyWith(fontSize: 30, height: 1.2),
  headlineSmall: _webHeading.copyWith(fontSize: 24, height: 1.25),
  titleLarge: _webHeading.copyWith(fontSize: 20, height: 1.3),
  titleMedium: _webLabel.copyWith(fontSize: 16, height: 1.4),
  titleSmall: _webLabel.copyWith(fontSize: 14, height: 1.4),
  bodyLarge: _webBody.copyWith(fontSize: 16, height: 1.55),
  bodyMedium: _webBody.copyWith(fontSize: 14, height: 1.5),
  bodySmall: _webBody.copyWith(fontSize: 13, height: 1.45),
  labelLarge: _webLabel.copyWith(fontSize: 14, height: 1.35),
  labelMedium: _webLabel.copyWith(fontSize: 13, height: 1.35),
  labelSmall: _webLabel.copyWith(fontSize: 12, height: 1.35),
);

ThemeData fleetTheme() {
  const controlShape = RoundedRectangleBorder(
    borderRadius: FleetRadius.control,
  );
  const heroShape = RoundedRectangleBorder(borderRadius: FleetRadius.hero);
  const fieldBorder = OutlineInputBorder(
    borderRadius: FleetRadius.control,
    borderSide: BorderSide(color: Color(0xFFCFCBC3)),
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
  const label = TextStyle(
    fontWeight: FontWeight.w600,
    letterSpacing: kIsWeb ? 0 : null,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: FleetColors.background,
    fontFamily: 'Inter',
    dividerColor: FleetColors.border,
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: FleetColors.red,
      selectionColor: FleetColors.redWash,
      selectionHandleColor: FleetColors.red,
    ),
    textTheme: kIsWeb
        ? _fleetWebTypography()
        : TextTheme(
            displayMedium: heading.copyWith(
              fontSize: 52,
              height: 1.04,
              letterSpacing: -1.8,
            ),
            headlineLarge: heading.copyWith(
              fontSize: 36,
              height: 1.1,
              letterSpacing: -1.1,
            ),
            headlineMedium: heading.copyWith(
              fontSize: 28,
              height: 1.14,
              letterSpacing: -0.8,
            ),
            headlineSmall: heading.copyWith(
              fontSize: 23,
              height: 1.2,
              letterSpacing: -0.5,
            ),
            titleLarge: heading.copyWith(
              fontSize: 19,
              height: 1.24,
              letterSpacing: -0.3,
            ),
            titleMedium: label.copyWith(fontSize: 15, height: 1.3),
            titleSmall: label.copyWith(fontSize: 14, height: 1.3),
            bodyLarge: const TextStyle(fontSize: 15, height: 1.48),
            bodyMedium: const TextStyle(fontSize: 14, height: 1.45),
            bodySmall: const TextStyle(fontSize: 12, height: 1.38),
            labelLarge: label.copyWith(fontSize: 14),
            labelMedium: label.copyWith(fontSize: 12),
            labelSmall: label.copyWith(fontSize: 11),
          ),
    appBarTheme: const AppBarTheme(
      backgroundColor: FleetColors.background,
      foregroundColor: FleetColors.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: controlShape,
        backgroundColor: FleetColors.red,
        foregroundColor: Colors.white,
        textStyle: label.copyWith(fontSize: 14, fontFamily: 'Inter'),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(44, 44),
        shape: controlShape,
        foregroundColor: FleetColors.ink,
        backgroundColor: FleetColors.surface,
        side: const BorderSide(color: Color(0xFFD5D1C9)),
        textStyle: label.copyWith(fontSize: 14, fontFamily: 'Inter'),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 44),
        shape: controlShape,
        foregroundColor: FleetColors.redDark,
        textStyle: label.copyWith(fontSize: 14, fontFamily: 'Inter'),
      ),
    ),
    dialogTheme: const DialogThemeData(
      elevation: FleetElevation.overlay,
      backgroundColor: FleetColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: heroShape,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: FleetColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      showDragHandle: true,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: FleetColors.ink,
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
      shape: controlShape,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: FleetColors.surface,
      contentPadding: EdgeInsets.symmetric(
        horizontal: FleetSpace.lg,
        vertical: 14,
      ),
      border: fieldBorder,
      enabledBorder: fieldBorder,
      focusedBorder: focusBorder,
      floatingLabelStyle: TextStyle(
        color: FleetColors.redDark,
        fontWeight: FontWeight.w600,
      ),
      hintStyle: TextStyle(color: FleetColors.muted),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? FleetColors.red
            : Colors.transparent,
      ),
    ),
  );
}
