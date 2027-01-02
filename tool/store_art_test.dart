// Renders the launcher icon, feature graphic and store screenshots from the
// real app widgets. Run: flutter test --update-goldens tool/store_art_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:twentynine/controller.dart';
import 'package:twentynine/engine/ai.dart';
import 'package:twentynine/engine/cards.dart';
import 'package:twentynine/engine/game.dart';
import 'package:twentynine/friends/guest.dart';
import 'package:twentynine/store.dart';
import 'package:twentynine/ui/card_back.dart';
import 'package:twentynine/ui/card_view.dart';
import 'package:twentynine/ui/friends_screen.dart';
import 'package:twentynine/ui/rules_screen.dart';
import 'package:twentynine/ui/style_screen.dart';
import 'package:twentynine/ui/table_screen.dart';
import 'package:twentynine/ui/theme.dart';

import '../test/fake_wireless.dart';
import '../test/support.dart';

Future<void> shoot(WidgetTester tester, String name) async {
  final context = tester.element(find.byType(RepaintBoundary).first);
  await tester.runAsync(() async {
    for (final rank in ['J', 'Q', 'K']) {
      for (final suit in ['S', 'H', 'C', 'D']) {
        await precacheImage(
          AssetImage('assets/cards/$rank$suit.webp'),
          context,
        );
      }
    }
  });
  await tester.pump();
  debugDisableShadows = false;
  for (final e in find.byType(RepaintBoundary).evaluate()) {
    e.renderObject!.markNeedsPaint();
  }
  await tester.pump();
  await expectLater(
    find.byType(WidgetsApp).evaluate().isEmpty
        ? find.byKey(const Key('art'))
        : find.byType(WidgetsApp),
    matchesGoldenFile('../store/$name.png'),
  );
  debugDisableShadows = true;
}

class _IconArt extends StatelessWidget {
  const _IconArt({required this.scale});
  final double scale;

  @override
  Widget build(BuildContext context) => Center(
    child: Transform.rotate(
      angle: -0.1,
      child: Container(
        width: 250 * scale,
        height: 300 * scale,
        decoration: BoxDecoration(
          color: Palette.card,
          borderRadius: BorderRadius.circular(36 * scale),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '29',
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 170 * scale,
                height: 1,
                letterSpacing: -8 * scale,
                fontWeight: FontWeight.w800,
                color: Palette.black,
              ),
            ),
            SizedBox(height: 8 * scale),
            SuitIcon(Suit.hearts, size: 84 * scale),
          ],
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(loadFonts);

  Widget art(Color? color, Widget child) => Directionality(
    textDirection: TextDirection.ltr,
    child: Theme(
      data: buildTheme(Look.of(TableTheme.night)),
      child: RepaintBoundary(
        key: const Key('art'),
        child: ColoredBox(
          color: color ?? const Color(0x00000000),
          child: child,
        ),
      ),
    ),
  );

  testWidgets('icon', (tester) async {
    setScreen(tester, const Size(512, 512));
    await tester.pumpWidget(art(Palette.us, const _IconArt(scale: 1.3)));
    await shoot(tester, 'icon');
    await tester.pumpWidget(art(null, const _IconArt(scale: 0.9)));
    await shoot(tester, 'icon_foreground');
  });

  testWidgets('feature graphic', (tester) async {
    setScreen(tester, const Size(1024, 500));
    await tester.pumpWidget(
      art(
        const Color(0xFF1B2A4E),
        DefaultTextStyle(
          style: const TextStyle(fontFamily: 'PlusJakartaSans'),
          child: Stack(
            children: [
              for (final (i, code) in ['JS', '9H', 'AC', '10D'].indexed)
                Positioned(
                  left: 480 + i * 105,
                  top: 110 + (i - 1.5).abs() * 18,
                  child: Transform.rotate(
                    angle: (i - 1.5) * 0.13,
                    child: CardView(PlayingCard.parse(code), width: 185),
                  ),
                ),
              const Positioned(
                left: 70,
                top: 118,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '29',
                      style: TextStyle(
                        fontSize: 170,
                        height: 1,
                        fontWeight: FontWeight.w800,
                        color: Palette.us,
                      ),
                    ),
                    SizedBox(height: 14),
                    Text(
                      'Play offline.\nNo ads.',
                      style: TextStyle(
                        fontSize: 40,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        color: Palette.text,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await shoot(tester, 'feature');
  });

  void screen(
    String name,
    Widget Function(Store) build, {
    Map<String, Object> settings = const {},
    bool upright = false,
    Future<void> Function(WidgetTester)? then,
  }) {
    testWidgets(name, (tester) async {
      const long = 1920 / 2.4, short = 1080 / 2.4;
      setScreen(
        tester,
        upright ? const Size(short, long) : const Size(long, short),
        ratio: 2.4,
      );
      final store = await testStore({'difficulty': 'medium', ...settings});
      await tester.pumpWidget(app(store, home: build(store)));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      await then?.call(tester);
      await shoot(tester, name);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  }

  // Such positions are rare. If a change of the rules or of the computer players
  // makes one of these take long, look for another match to start [from].
  Widget table(Store store, bool Function(Game) stop, {required int from}) =>
      TableScreen(
        game: reach(stop, level: Difficulty.medium, from: from),
        store: store,
        think: thinkInline,
      );
  Map<String, Object> look(LookPreset p) => {
    'theme': p.table.name,
    'cards': p.cards.name,
    'backStyle': p.back.name,
  };
  // Far enough into a match for the score cards to show something.
  bool scored(Game g) => g.scores[0] > 1 && g.scores[1] < 0;
  bool midTrick(Game g) =>
      g.actor == 0 &&
      g.phase == Phase.playing &&
      scored(g) &&
      g.tricksDone == 3 &&
      g.trick.length == 3 &&
      g.legalCards.length > 1;

  screen(
    '1_play',
    (s) => table(
      s,
      (g) => midTrick(g) && g.bidder == 2 && g.points[0] > 2,
      from: 55,
    ),
  );
  screen(
    '2_pair',
    (s) => table(
      s,
      (g) =>
          pairComes(g, 0) &&
          g.bidder == 0 &&
          g.bid > 17 &&
          g.maxBid - g.points[1] >= g.goalWithPair(0),
      from: 63,
    ),
    settings: look(LookPreset.palace),
    then: (tester) async {
      await tester.tap(find.text('Show trump'));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 400));
    },
  );
  screen(
    '3_midnight',
    (s) =>
        table(s, (g) => midTrick(g) && g.bidder == 0 && !g.trumpOpen, from: 32),
    settings: look(LookPreset.midnight),
  );
  screen(
    '4_bidding',
    (s) => table(
      s,
      (g) =>
          scored(g) && g.actor == 0 && g.phase == Phase.bidding && g.bid >= 17,
      from: 28,
    ),
    settings: look(LookPreset.heirloom),
  );
  screen('5_looks', (s) => StyleScreen(store: s), upright: true);
  screen(
    '6_upright',
    (s) =>
        table(s, (g) => midTrick(g) && g.bidder == 0 && !g.trumpOpen, from: 32),
    settings: look(LookPreset.club),
    upright: true,
  );
  final room = FakeRoom();
  screen(
    '7_friends',
    (s) => HostScreen(store: s, radio: room.phone("Gita's phone")),
    settings: {'playerName': 'Gita'},
    upright: true,
    then: (tester) async {
      final guests = [
        for (final name in ['Ravi', 'Asha'])
          GuestTable(
            room.phone(name),
            await testStore({
              'playerName': name,
              'playerId': name.padRight(32, '0'),
            }),
            address: "Gita's phone",
            phone: "Gita's phone",
          ),
      ];
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      addTearDown(() {
        for (final g in guests) {
          g.dispose();
        }
      });
    },
  );
  screen(
    '8_rules',
    (s) => RulesScreen(store: s..rules = RulePreset.bangladesh.rules),
    upright: true,
  );

  // Not for the store: every deck and back side by side, for checking by eye.
  testWidgets('decks', (tester) async {
    setScreen(tester, const Size(1090, 1120));
    Widget row(List<Widget> cards) => Padding(
      padding: const EdgeInsets.all(5),
      child: Row(
        children: [
          for (final c in cards)
            Padding(padding: const EdgeInsets.all(3), child: c),
        ],
      ),
    );
    await tester.pumpWidget(
      art(
        const Color(0xFF14573D),
        Column(
          children: [
            for (final style in CardStyle.values)
              Theme(
                data: buildTheme(Look.of(TableTheme.baize, cards: style)),
                child: Material(
                  type: MaterialType.transparency,
                  child: row([
                    for (final code in [
                      'JS',
                      'QH',
                      'KC',
                      'JD',
                      'AS',
                      '10H',
                      '9C',
                      '8D',
                      '7S',
                      'KH',
                    ])
                      CardView(PlayingCard.parse(code), width: 100),
                  ]),
                ),
              ),
            row([
              for (final b in BackStyle.values) CardBack(width: 100, style: b),
              for (final c in BackColour.values.skip(2))
                CardBack(
                  width: 100,
                  style: BackStyle.mandala,
                  color: Color(c.value!),
                ),
            ]),
          ],
        ),
      ),
    );
    await shoot(tester, '../build/decks');
  });
}
