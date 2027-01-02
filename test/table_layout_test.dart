import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:twentynine/controller.dart';
import 'package:twentynine/engine/game.dart';
import 'package:twentynine/ui/actions.dart';
import 'package:twentynine/ui/card_view.dart';
import 'package:twentynine/ui/felt.dart';
import 'package:twentynine/ui/hand.dart';
import 'package:twentynine/ui/review_sheet.dart';
import 'package:twentynine/ui/score_board.dart';
import 'package:twentynine/ui/table_screen.dart';

import 'support.dart';

bool _turn(Game g, int cards) =>
    g.actor == 0 && g.phase == Phase.playing && g.trick.length == cards;

/// One of every situation in which something is asked or shown.
final _situations = <String, bool Function(Game)>{
  'bidding': (g) => g.actor == 0 && g.phase == Phase.bidding && g.bid > 0,
  'keep the bid': (g) => g.actor == 0 && g.canMatch,
  'trump': (g) => g.actor == 0 && g.phase == Phase.chooseTrump,
  'double': (g) => g.actor == 0 && g.phase == Phase.doubling,
  'redouble': (g) => g.actor == 0 && g.phase == Phase.redoubling,
  'single': (g) =>
      g.actor == 0 &&
      g.phase == Phase.single &&
      g.leader != 0 &&
      g.worthSingle(0),
  'lead': (g) => _turn(g, 0) && g.tricksDone == 3,
  'second': (g) => _turn(g, 1) && g.trumpOpen,
  'third': (g) => _turn(g, 2) && !g.trumpOpen && g.bidder != 0,
  'last': (g) => _turn(g, 3) && g.trumpOpen,
  'secret': (g) => _turn(g, 3) && !g.trumpOpen && g.bidder == 0,
  'no suit': (g) => _turn(g, 3) && g.canReveal,
  'their 7th': (g) => _turn(g, 2) && g.indicator != null && g.bidder == 1,
  'your 7th': (g) => _turn(g, 2) && g.indicator != null && g.bidder == 0,
  'pair': (g) => _turn(g, 2) && pairComes(g, 2),
  'closing': (g) => _turn(g, 3) && g.closing != null,
  'alone': (g) => _turn(g, 0) && g.soloist == 0 && g.tricksDone > 0,
  'against single': (g) => _turn(g, 2) && g.soloist.isOdd,
  'no points': (g) => g.misdeal,
};

void main() {
  setUpAll(loadFonts);

  Finder named(String type) =>
      find.byWidgetPredicate((w) => w.runtimeType.toString() == type);

  /// Everything on the table that may not cover anything else.
  Map<String, Rect> things(WidgetTester tester) {
    final found = <String, Rect>{};
    void add(String what, Finder f) {
      for (final (i, e) in f.evaluate().indexed) {
        found['$what $i'] = tester.getRect(
          find.byElementPredicate((x) => x == e),
        );
      }
    }

    add('trump', find.byType(TrumpTile));
    add(
      'played card',
      find.descendant(of: named('_TrickCard'), matching: find.byType(CardView)),
    );
    add('player', named('_Seat'));
    add('message', find.byType(Notice));
    add('round won', find.byType(RoundWon));
    add('shown', find.byType(Shown));
    add('no points', named('_Misdeal'));
    add('score', find.byType(ScoreBoard));
    add('hint', find.byType(HintButton));
    final asked = find.byType(ActionArea);
    if (find.byType(RoundWon).evaluate().isEmpty &&
        find.byType(Shown).evaluate().isEmpty) {
      add('question', find.descendant(of: asked, matching: find.byType(Text)));
    }
    Rect? hand;
    for (final e
        in find
            .descendant(of: find.byType(Hand), matching: find.byType(CardView))
            .evaluate()) {
      final card = tester.getRect(find.byElementPredicate((x) => x == e));
      hand = hand?.expandToInclude(card) ?? card;
    }
    if (hand != null) found['your cards'] = hand;
    return found;
  }

  void check(WidgetTester tester, String when) {
    final all = things(tester).entries.toList();
    final screen = Offset.zero & tester.view.physicalSize;
    for (final (i, a) in all.indexed) {
      expect(
        screen.inflate(1).contains(a.value.topLeft) &&
            screen.inflate(1).contains(a.value.bottomRight),
        isTrue,
        reason: '$when: ${a.key} leaves the screen, ${a.value}',
      );
      for (final b in all.skip(i + 1)) {
        final both = a.value.deflate(1).intersect(b.value.deflate(1));
        expect(
          both.width > 0 && both.height > 0,
          isFalse,
          reason: '$when: ${a.key} ${a.value} covers ${b.key} ${b.value}',
        );
      }
    }
    expect(tester.takeException(), isNull, reason: when);
  }

  /// Every played card lies on the side of whoever played it.
  void checkCross(WidgetTester tester, Game g, String when) {
    final at = {
      for (final p in g.trick)
        g.rules.place(p.seat): tester.getCenter(
          find.descendant(
            of: named('_TrickCard'),
            matching: find.byWidgetPredicate(
              (w) => w is CardView && w.card == p.card,
            ),
          ),
        ),
    };
    final middle = tester.getCenter(find.byType(Felt));
    for (final MapEntry(key: place, value: card) in at.entries) {
      final off = card - middle;
      if (place.isOdd) {
        expect(place == 1 ? off.dx : -off.dx, greaterThan(30), reason: when);
      } else {
        expect(off.dx.abs(), lessThan(1), reason: when);
        if (at[2 - place] case final other?) {
          expect(
            place == 0 ? card.dy - other.dy : other.dy - card.dy,
            greaterThan(50),
            reason: when,
          );
        }
      }
    }
  }

  for (final (size, scale) in [
    (const Size(568, 320), 1.0),
    (const Size(640, 340), 1.3),
    (const Size(800, 360), 1.0),
    (const Size(870, 392), 1.0),
    (const Size(915, 412), 1.6),
    (const Size(1280, 800), 1.0),
    (const Size(800, 750), 1.0),
    (const Size(600, 620), 1.0),
    (const Size(320, 568), 1.0),
    (const Size(360, 640), 1.3),
    (const Size(360, 720), 1.0),
    (const Size(412, 915), 1.6),
    (const Size(800, 1280), 1.0),
  ]) {
    testWidgets('nothing covers anything at $size, text x$scale', (
      tester,
    ) async {
      setScreen(tester, size);
      final store = await testStore({'speed': 'normal', 'haptics': false});
      for (final clockwise in [false, true]) {
        for (final MapEntry(key: name, value: stop) in _situations.entries) {
          final when = '$name${clockwise ? ', to the left' : ''}';
          final g = reach(
            stop,
            rules: Rules(clockwise: clockwise, minPoints: MinPoints.firstFour),
          );
          await tester.pumpWidget(
            app(
              store,
              textScale: scale,
              home: TableScreen(
                key: ValueKey(when),
                store: store,
                game: g,
                think: thinkInline,
              ),
            ),
          );
          await tester.pump(const Duration(seconds: 1));
          check(tester, when);
          checkCross(tester, g, when);
          // Something is announced at the same time.
          final trump = find.byType(TrumpTile);
          expect(
            trump,
            g.phase.index > Phase.chooseTrump.index && !g.misdeal
                ? findsOneWidget
                : findsNothing,
            reason: when,
          );
          if (trump.evaluate().isNotEmpty && !g.canReveal) {
            await tester.tap(trump);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            expect(find.byType(Notice), findsOneWidget, reason: when);
            check(tester, '$when, message');
          }
          // Trump or a pair is shown to everybody.
          if (g.canReveal && !clockwise) {
            final pair = pairComes(g);
            await tester.tap(find.text('Show trump'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            expect(find.byType(Shown), findsOneWidget, reason: when);
            check(tester, '$when, trump');
            if (pair) {
              await tester.pump(const Duration(seconds: 2));
              await tester.pump(const Duration(milliseconds: 400));
              expect(find.textContaining('the pair'), findsOneWidget);
              check(tester, '$when, pair');
            }
            await tester.pump(const Duration(seconds: 3));
            expect(find.byType(Shown), findsNothing, reason: when);
          }
          // The round is over and lies there for a moment.
          if (g.trick.length == 3 && !clockwise) {
            // The part of the card that no other card lies on.
            await tester.tapAt(
              tester.getTopLeft(find.byKey(ValueKey(g.legalCards.first.id))) +
                  const Offset(12, 30),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            if (g.phase == Phase.playing) {
              expect(find.byType(RoundWon), findsOneWidget, reason: when);
              check(tester, '$when, round over');
            }
          }
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 5));
        }
      }
    });
  }

  for (final size in [const Size(800, 360), const Size(360, 720)]) {
    testWidgets('a tap on trump shows it at ${size.width}', (tester) async {
      setScreen(tester, size);
      final store = await testStore({'speed': 'normal', 'haptics': false});
      for (final seventh in [true, false]) {
        final g = reach(
          (g) =>
              _turn(g, 3) &&
              g.canReveal &&
              g.bidder == 1 &&
              (g.indicator != null) == seventh,
        );
        await tester.pumpWidget(
          app(
            store,
            home: TableScreen(
              key: ValueKey(seventh),
              store: store,
              game: g,
              think: thinkInline,
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Tap to show'), findsOneWidget);
        expect(find.text('Show trump'), findsOneWidget);
        await tester.tap(find.byType(TrumpTile));
        await tester.pump(const Duration(milliseconds: 400));
        expect(g.trumpOpen, isTrue);
        final suit = g.trump!.label;
        expect(find.text('Trump is $suit'), findsOneWidget);
        expect(find.textContaining('You show it.'), findsOneWidget);
        expect(
          find.textContaining("Right's 7th card was the"),
          seventh ? findsOneWidget : findsNothing,
        );
        // Then it lies in its corner, and it is your turn again.
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Trump is $suit'), findsNothing);
        expect(find.bySemanticsLabel('Trump is $suit'), findsOneWidget);
        expect(g.actor, 0);
        expect(g.trick, hasLength(3));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 5));
      }
    });
  }

  testWidgets('a card you may not play tells you why', (tester) async {
    setScreen(tester, const Size(800, 360));
    final store = await testStore({'speed': 'normal', 'haptics': false});
    Future<Game> sit(bool Function(Game) stop, [Rules? rules]) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
      final g = reach(stop, rules: rules ?? const Rules());
      await tester.pumpWidget(
        app(
          store,
          home: TableScreen(store: store, game: g, think: thinkInline),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      return g;
    }

    Future<void> tapBlocked(Game g) async {
      final legal = g.legalCards;
      final card = g.hands[0].firstWhere((c) => !legal.contains(c));
      await tester.tapAt(
        tester.getTopLeft(find.byKey(ValueKey(card.id))) + const Offset(9, 30),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(g.hands[0], contains(card));
    }

    bool some(Game g) => g.legalCards.length < g.hands[0].length;
    var g = await sit(
      (g) =>
          _turn(g, 2) && some(g) && g.hands[0].any((c) => c.suit == g.ledSuit),
    );
    await tapBlocked(g);
    expect(
      find.text('Follow suit: you have ${g.ledSuit!.label}'),
      findsOneWidget,
    );
    // Once you have played, it is gone.
    await tester.tapAt(
      tester.getTopLeft(find.byKey(ValueKey(g.legalCards.first.id))) +
          const Offset(9, 30),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Follow suit'), findsNothing);

    g = await sit(
      (g) => _turn(g, 0) && g.leadingSecretTrump,
      const Rules(trumpWaits: true),
    );
    await tapBlocked(g);
    expect(find.textContaining("can't lead trump"), findsOneWidget);

    // Your own 7th card lies face down among your cards.
    g = await sit(
      (g) =>
          _turn(g, 3) && g.bidder == 0 && g.indicator != null && !g.canReveal,
    );
    await tester.tap(find.bySemanticsLabel(RegExp('Your 7th card, face down')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(g.trumpOpen, isFalse);
    expect(find.textContaining('Only you know it'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('the bulb gives a hint, the menu shows the rounds', (
    tester,
  ) async {
    setScreen(tester, const Size(800, 360));
    final store = await testStore({'speed': 'normal', 'haptics': false});
    final g = reach((g) => _turn(g, 1) && g.tricksDone == 2 && !g.canReveal);
    await tester.pumpWidget(
      app(
        store,
        home: TableScreen(store: store, game: g, think: thinkInline),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byTooltip('Hint'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Hint: the'), findsOneWidget);
    expect(find.byIcon(Icons.lightbulb), findsOneWidget);
    check(tester, 'hint');
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rounds so far'));
    await tester.pumpAndSettle();
    expect(find.text('Rounds so far'), findsWidgets);
    expect(find.byType(ReviewSheet), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
    // Without hints there is no bulb.
    store.hints = false;
    await tester.pumpWidget(
      app(
        store,
        home: TableScreen(store: store, game: g, think: thinkInline),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byTooltip('Hint'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
