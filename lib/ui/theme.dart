import 'package:material_ui/material_ui.dart';

import '../engine/cards.dart';
import '../store.dart';

/// Colours that stay the same on every table.
abstract final class Palette {
  static const text = Color(0xFFF7F2E7);
  static const us = Color(0xFFFFB938);
  static const them = Color(0xFFFFA0AC);
  static const card = Color(0xFFFFFEFA);
  static const black = Color(0xFF1C2438);
  static const red = Color(0xFFC8233A);

  /// Text on marigold buttons.
  static const onAccent = Color(0xFF111B36);
}

Color teamColor(int team) => team == 0 ? Palette.us : Palette.them;

/// The chosen table: its colours, card back and card faces.
class Look extends ThemeExtension<Look> {
  const Look({
    required this.table,
    required this.deep,
    required this.panel,
    required this.line,
    required this.soft,
    required this.back,
    this.largePrint = false,
    this.fourColours = false,
  });

  factory Look.of(
    TableTheme theme, {
    bool largePrint = false,
    bool fourColours = false,
  }) {
    final (table, deep, panel, line, soft, back) = switch (theme) {
      TableTheme.night => (
        0xFF1B2A4E,
        0xFF111B36,
        0xFF263865,
        0xFF4A60A0,
        0xFFB9C3DF,
        0xFFB23A55,
      ),
      TableTheme.baize => (
        0xFF14573D,
        0xFF0A3526,
        0xFF1C6E4E,
        0xFF3F9270,
        0xFFC0DCCF,
        0xFF9E2B34,
      ),
      TableTheme.royal => (
        0xFF55182F,
        0xFF350C1C,
        0xFF6F2440,
        0xFFA0506F,
        0xFFE5C3CF,
        0xFF27407F,
      ),
      TableTheme.charcoal => (
        0xFF1D1F22,
        0xFF0C0D0E,
        0xFF2B2E33,
        0xFF565B64,
        0xFFC3C7CE,
        0xFF1F6F78,
      ),
    };
    return Look(
      table: Color(table),
      deep: Color(deep),
      panel: Color(panel),
      line: Color(line),
      soft: Color(soft),
      back: Color(back),
      largePrint: largePrint,
      fourColours: fourColours,
    );
  }

  final Color table, deep, panel, line, soft, back;
  final bool largePrint, fourColours;

  Color suitColor(Suit suit) => switch (suit) {
    Suit.spades => Palette.black,
    Suit.hearts => Palette.red,
    Suit.clubs => fourColours ? const Color(0xFF14733C) : Palette.black,
    Suit.diamonds => fourColours ? const Color(0xFF1F5FC4) : Palette.red,
  };

  @override
  Look copyWith() => this;

  @override
  Look lerp(Look? other, double t) => t < 0.5 || other == null ? this : other;
}

extension LookContext on BuildContext {
  Look get look => Theme.of(this).extension<Look>()!;
}

ThemeData themeFor(Store store) => buildTheme(
  Look.of(
    store.theme,
    largePrint: store.cards == CardStyle.large,
    fourColours: store.fourColours,
  ),
);

ThemeData buildTheme(Look look) {
  final scheme = ColorScheme.dark(
    primary: Palette.us,
    onPrimary: Palette.onAccent,
    secondary: Palette.them,
    onSecondary: Palette.onAccent,
    surface: look.table,
    onSurface: Palette.text,
    onSurfaceVariant: look.soft,
    outline: look.line,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  const label = TextStyle(
    fontFamily: 'PlusJakartaSans',
    fontWeight: FontWeight.w700,
    fontSize: 16,
  );
  return ThemeData(
    colorScheme: scheme,
    extensions: [look],
    fontFamily: 'PlusJakartaSans',
    scaffoldBackgroundColor: look.table,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: shape,
        textStyle: label,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: shape,
        textStyle: label,
        foregroundColor: Palette.text,
        side: BorderSide(color: look.line, width: 1.5),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: Palette.us,
        selectedForegroundColor: Palette.onAccent,
        foregroundColor: Palette.text,
        side: BorderSide(color: look.line),
        padding: const EdgeInsets.symmetric(horizontal: 6),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: look.deep,
      showDragHandle: true,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: look.deep,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: look.table,
      foregroundColor: Palette.text,
      elevation: 0,
    ),
  );
}
