import 'package:material_ui/material_ui.dart';

const orange = Color(0xFFF97316);
const charcoal = Color(0xFF141414);
const softGray = Color(0xFFF5F5F5);
const borderGray = Color(0xFFE5E5E5);
const mutedText = Color(0xFF737373);
const success = Color(0xFF16A34A);
const danger = Color(0xFFDC2626);

ThemeData fleetTheme() {
  const shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(6)),
  );
  const fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(6)),
    borderSide: BorderSide(color: borderGray),
  );
  final scheme = ColorScheme.fromSeed(seedColor: orange).copyWith(
    primary: orange,
    onPrimary: charcoal,
    surface: Colors.white,
    onSurface: charcoal,
    error: danger,
    outline: mutedText,
    outlineVariant: borderGray,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: softGray,
    fontFamily: 'Inter',
    textTheme: const TextTheme(
      headlineLarge: TextStyle(
        fontFamily: 'Manrope',
        fontWeight: FontWeight.w700,
        letterSpacing: -1.1,
      ),
      headlineMedium: TextStyle(
        fontFamily: 'Manrope',
        fontWeight: FontWeight.w700,
        letterSpacing: -.7,
      ),
      titleLarge: TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w700),
      titleMedium: TextStyle(fontWeight: FontWeight.w600),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: charcoal,
      elevation: 0,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: shape,
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: fieldBorder,
      enabledBorder: fieldBorder,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(6)),
        borderSide: BorderSide(color: charcoal, width: 1.5),
      ),
    ),
  );
}
