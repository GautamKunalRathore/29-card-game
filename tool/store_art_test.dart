// Renders the launcher icon, feature graphic and store screenshots from the
// real app widgets. Run: flutter test --update-goldens tool/store_art_test.dart
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:twentynine/controller.dart';
import 'package:twentynine/engine/ai.dart';
import 'package:twentynine/engine/cards.dart';
import 'package:twentynine/engine/game.dart';
import 'package:twentynine/store.dart';
import 'package:twentynine/ui/card_view.dart';
import 'package:twentynine/ui/learn_screen.dart';
import 'package:twentynine/ui/table_screen.dart';
import 'package:twentynine/ui/theme.dart';

import '../test/support.dart';

Future<void> shoot(WidgetTester tester, String name) async {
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

/// Plays on until [stop] is true for a match started from [seed].
Game reach(bool Function(Game) stop) {
  for (var seed = 1; ; seed++) {
    final r = Random(seed);
    final ai = Ai(Difficulty.medium, r);
    final g = Game(random: r);
    while (g.actor >= 0) {
      if (stop(g)) return g;
      ai.act(g);
    }
    if (stop(g)) return g;
  }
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
    child: RepaintBoundary(
      key: const Key('art'),
      child: ColoredBox(color: color ?? const Color(0x00000000), child: child),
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
        Palette.table,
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

  void screen(String name, Widget Function(Store) build, {int ms = 600}) {
    testWidgets(name, (tester) async {
      setScreen(tester, const Size(1080 / 2.625, 1920 / 2.625), ratio: 2.625);
      final store = await testStore();
      await tester.pumpWidget(app(store, home: build(store)));
      await tester.pump(Duration(milliseconds: ms ~/ 2));
      await tester.pump(Duration(milliseconds: ms ~/ 2));
      await shoot(tester, name);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  }

  Widget table(Store store, bool Function(Game) stop) =>
      TableScreen(game: reach(stop), store: store, think: thinkInline);

  testWidgets('1_home', (tester) async {
    setScreen(tester, const Size(1080 / 2.625, 1920 / 2.625), ratio: 2.625);
    await tester.pumpWidget(app(await testStore()));
    await shoot(tester, '1_home');
  });
  screen(
    '2_play',
    (s) => table(
      s,
      (g) =>
          g.actor == 0 &&
          g.phase == Phase.playing &&
          g.tricksDone == 2 &&
          g.trumpOpen &&
          g.trick.length == 3 &&
          g.legalCards.length > 1,
    ),
  );
  screen(
    '3_bidding',
    (s) => table(
      s,
      (g) => g.actor == 0 && g.phase == Phase.bidding && g.bid >= 17,
    ),
  );
  screen(
    '4_open_trump',
    (s) => table(s, (g) => g.actor == 0 && g.canReveal && g.tricksDone == 1),
  );
  screen('5_learn', (_) => const LearnScreen());
  screen(
    '6_result',
    (s) => table(
      s,
      (g) =>
          g.phase == Phase.handOver &&
          teamOf(g.bidder) == 0 &&
          g.history.last.made,
    ),
  );
}
