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
import 'package:twentynine/ui/home_screen.dart';
import 'package:twentynine/ui/learn_screen.dart';
import 'package:twentynine/ui/settings_screen.dart';
import 'package:twentynine/ui/table_screen.dart';
import 'package:twentynine/ui/theme.dart';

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
      await shoot(tester, name);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  }

  Widget table(Store store, bool Function(Game) stop) =>
      TableScreen(game: reach(stop), store: store, think: thinkInline);
  bool midTrick(Game g) =>
      g.actor == 0 &&
      g.phase == Phase.playing &&
      g.tricksDone == 2 &&
      g.trick.length == 3 &&
      g.legalCards.length > 1;

  screen('1_play', (s) => table(s, (g) => midTrick(g) && g.bidder == 2));
  screen(
    '2_bidding',
    (s) => table(
      s,
      (g) => g.actor == 0 && g.phase == Phase.bidding && g.bid >= 17,
    ),
    settings: {'theme': 'baize'},
  );
  screen(
    '3_open_trump',
    (s) => table(s, (g) => g.actor == 0 && g.canReveal && g.tricksDone == 1),
    settings: {'theme': 'royal'},
  );
  screen(
    '4_upright',
    (s) => table(s, (g) => midTrick(g) && g.bidder == 0 && !g.trumpOpen),
    settings: {'theme': 'baize'},
    upright: true,
  );
  screen('5_settings', (s) => SettingsScreen(store: s), upright: true);
  screen('6_learn', (_) => const LearnScreen(), upright: true);
  screen(
    '7_home',
    (s) => HomeScreen(store: s, think: thinkInline),
    upright: true,
  );
  screen(
    '8_result',
    (s) => table(
      s,
      (g) =>
          g.phase == Phase.handOver &&
          teamOf(g.bidder) == 0 &&
          g.history.last.made,
    ),
    settings: {'theme': 'charcoal'},
  );
}
