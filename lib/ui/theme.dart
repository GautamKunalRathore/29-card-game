import 'package:material_ui/material_ui.dart';

/// Night-blue card table with marigold for your side, rose for theirs.
abstract final class Palette {
  static const table = Color(0xFF1B2A4E);
  static const deep = Color(0xFF111B36);
  static const panel = Color(0xFF263865);
  static const line = Color(0xFF3D5288);
  static const text = Color(0xFFF7F2E7);
  static const soft = Color(0xFFB9C3DF);
  static const us = Color(0xFFFFB938);
  static const them = Color(0xFFFF8E9E);
  static const card = Color(0xFFFFFBF2);
  static const black = Color(0xFF1C2438);
  static const red = Color(0xFFC8233A);
}

Color teamColor(int team) => team == 0 ? Palette.us : Palette.them;

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: Palette.us,
    onPrimary: Palette.deep,
    secondary: Palette.them,
    onSecondary: Palette.deep,
    surface: Palette.table,
    onSurface: Palette.text,
    onSurfaceVariant: Palette.soft,
    outline: Palette.line,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  const label = TextStyle(
    fontFamily: 'PlusJakartaSans',
    fontWeight: FontWeight.w700,
    fontSize: 16,
  );
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'PlusJakartaSans',
    scaffoldBackgroundColor: Palette.table,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 50),
        shape: shape,
        textStyle: label,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 50),
        shape: shape,
        textStyle: label,
        foregroundColor: Palette.text,
        side: const BorderSide(color: Palette.line, width: 1.5),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Palette.deep,
      showDragHandle: true,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Palette.deep,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Palette.table,
      foregroundColor: Palette.text,
      elevation: 0,
    ),
  );
}
