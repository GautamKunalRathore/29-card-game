import 'package:material_ui/material_ui.dart';

import '../engine/cards.dart';
import '../store.dart';

/// Colours that stay the same on every table.
abstract final class Palette {
  static const text = Color(0xFFF7F2E7);
  static const us = Color(0xFFFFB938);
  static const them = Color(0xFFFFA0AC);

  /// Small light chips on the table, and what is printed on them.
  static const card = Color(0xFFFFFEFA);
  static const black = Color(0xFF1C2438);
  static const red = Color(0xFFC8233A);

  /// Text on marigold buttons.
  static const onAccent = Color(0xFF111B36);
}

Color teamColor(int team) => team == 0 ? Palette.us : Palette.them;

/// How a deck's faces are printed.
class Deck {
  const Deck({
    this.paper = const Color(0xFFFFFEFA),
    this.black = Palette.black,
    this.red = Palette.red,
    this.clubs = const Color(0xFF14733C),
    this.diamonds = const Color(0xFF1F5FC4),
    this.large = false,
    this.solid = false,
    this.frame,
    this.art,
  });

  final Color paper, black, red;

  /// Used for clubs and diamonds when four suit colours are on.
  final Color clubs, diamonds;

  /// One big index and suit instead of the traditional layout.
  final bool large;

  /// The suit colour fills the card and the marks are white.
  final bool solid;

  /// Ornamental border colour, if the deck has one.
  final Color? frame;

  /// Recolours the Jack, Queen and King pictures to suit the paper.
  final ColorFilter? art;

  // Matrices rather than a multiply blend, which would also paint the empty
  // space around the picture.
  static const _onDark = ColorFilter.matrix([
    0.506, -1.261, -0.127, 0, 255, //
    -0.371, -0.374, -0.125, 0, 255,
    -0.341, -1.144, 0.685, 0, 255,
    0, 0, 0, 1, 0,
  ]);

  static Deck of(CardStyle style) => switch (style) {
    CardStyle.classic => const Deck(),
    CardStyle.large => const Deck(large: true),
    CardStyle.royal => const Deck(
      paper: Color(0xFFFFF6DE),
      black: Color(0xFF16305E),
      red: Color(0xFF99173A),
      frame: Color(0xFFBF8F2C),
      art: ColorFilter.matrix([
        1, 0, 0, 0, 0, //
        0, 0.965, 0, 0, 0,
        0, 0, 0.871, 0, 0,
        0, 0, 0, 1, 0,
      ]),
    ),
    CardStyle.vintage => const Deck(
      paper: Color(0xFFF0DFB8),
      black: Color(0xFF38291E),
      red: Color(0xFF9A2D1C),
      clubs: Color(0xFF3F5A24),
      diamonds: Color(0xFF2C5168),
      art: ColorFilter.matrix([
        0.941, 0, 0, 0, 0, //
        0, 0.875, 0, 0, 0,
        0, 0, 0.722, 0, 0,
        0, 0, 0, 1, 0,
      ]),
    ),
    CardStyle.midnight => const Deck(
      paper: Color(0xFF1E2233),
      black: Color(0xFFF0F2FA),
      red: Color(0xFFFF7D88),
      clubs: Color(0xFF74DCA0),
      diamonds: Color(0xFF86B9FF),
      art: _onDark,
    ),
    CardStyle.solid => const Deck(
      black: Color(0xFF262D42),
      red: Color(0xFFC0283D),
      clubs: Color(0xFF15703F),
      diamonds: Color(0xFF2360B8),
      large: true,
      solid: true,
    ),
  };

  Color suitColor(Suit suit, {required bool four}) => switch (suit) {
    Suit.spades => black,
    Suit.hearts => red,
    Suit.clubs => four || solid ? clubs : black,
    Suit.diamonds => four || solid ? diamonds : red,
  };
}

/// The chosen table, deck and card back.
class Look extends ThemeExtension<Look> {
  const Look({
    required this.table,
    required this.deep,
    required this.panel,
    required this.line,
    required this.soft,
    required this.back,
    this.backStyle = BackStyle.lattice,
    this.deck = const Deck(),
    this.fourColours = false,
  });

  factory Look.of(
    TableTheme theme, {
    CardStyle cards = CardStyle.classic,
    BackStyle backStyle = BackStyle.lattice,
    BackColour backColour = BackColour.match,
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
      TableTheme.walnut => (
        0xFF4A2E1D,
        0xFF2B190E,
        0xFF63402A,
        0xFF94694B,
        0xFFE6D2C1,
        0xFF1F5A4B,
      ),
      TableTheme.lagoon => (
        0xFF0F4C5C,
        0xFF072E39,
        0xFF176577,
        0xFF3C8C9E,
        0xFFBBDCE3,
        0xFF8C3B6B,
      ),
    };
    return Look(
      table: Color(table),
      deep: Color(deep),
      panel: Color(panel),
      line: Color(line),
      soft: Color(soft),
      back: backColour.value == null ? Color(back) : Color(backColour.value!),
      backStyle: backStyle,
      deck: Deck.of(cards),
      fourColours: fourColours,
    );
  }

  factory Look.from(Store store) => Look.of(
    store.theme,
    cards: store.cards,
    backStyle: store.backStyle,
    backColour: store.backColour,
    fourColours: store.fourColours,
  );

  final Color table, deep, panel, line, soft, back;
  final BackStyle backStyle;
  final Deck deck;
  final bool fourColours;

  /// Two colours only: a middle one shows as a faint ring on some phones.
  RadialGradient get felt => RadialGradient(radius: 1.1, colors: [panel, deep]);

  /// Suit colour on a card of the chosen deck.
  Color onCard(Suit suit) => deck.suitColor(suit, four: fourColours);

  /// Suit colour on the small light chips around the table.
  Color onChip(Suit suit) => const Deck().suitColor(suit, four: fourColours);

  @override
  Look copyWith() => this;

  @override
  Look lerp(Look? other, double t) => t < 0.5 || other == null ? this : other;
}

extension LookContext on BuildContext {
  Look get look => Theme.of(this).extension<Look>()!;
}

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
    chipTheme: ChipThemeData(
      selectedColor: Palette.us,
      labelStyle: const TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 14,
        color: Palette.text,
      ),
      secondaryLabelStyle: const TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 14,
        color: Palette.onAccent,
      ),
      side: BorderSide(color: look.line),
    ),
    sliderTheme: SliderThemeData(inactiveTrackColor: look.line),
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
