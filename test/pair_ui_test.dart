import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:twentynine/controller.dart';
import 'package:twentynine/engine/game.dart';
import 'package:twentynine/store.dart';
import 'package:twentynine/ui/card_view.dart';
import 'package:twentynine/ui/hand.dart';
import 'package:twentynine/ui/table_screen.dart';

import 'support.dart';

/// Cards are looked at before the bidding, as was usual until version 1.4.
const _four = Rules(minPoints: MinPoints.firstFour);

/// The pair and hands that are dealt again, as seen on the table.
void main() {
  /// One of every kind of screen, found once and used by several tests.
  late final List<Map<String, dynamic>> states;
  setUpAll(() async {
    await loadFonts();
    final doubled = reach((g) => g.phase == Phase.doubling && g.bidder == 0)
      ..answerDouble(true);
    expect((doubled.phase, doubled.actor), (Phase.redoubling, 0));
    states = [
      doubled.toJson(),
      for (final state in <bool Function(Game)>[
        (g) => pairComes(g, 0),
        (g) => g.voidReason == VoidReason.noTrumpPoint,
        (g) => g.phase == Phase.chooseTrump && g.actor == 0,
        (g) => g.phase == Phase.single && g.actor == 0 && g.leader != 0,
        (g) => g.canReveal && g.actor == 0,
        (g) => g.trick.length == 3 && g.actor == 0 && g.trumpOpen,
        (g) => g.phase == Phase.matchOver,
      ])
        reach(state).toJson(),
      reach((g) => g.misdeal && g.voidSeat != 0, rules: _four).toJson(),
    ];
  });

  Future<Store> show(
    WidgetTester tester,
    Game game, {
    Size size = const Size(800, 360),
    double textScale = 1,
  }) async {
    setScreen(tester, size);
    final store = await testStore({'speed': 'normal'});
    await tester.pumpWidget(
      app(
        store,
        textScale: textScale,
        home: TableScreen(game: game, store: store, think: thinkInline),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    return store;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  Finder tags() =>
      find.descendant(of: find.byType(Hand), matching: find.text('Pair'));

  testWidgets('showing your pair lowers your own bid', (tester) async {
    final g = reach((g) => pairComes(g, 0) && g.bidder == 0);
    final bid = g.bid, goal = g.goalWithPair(0);
    expect(goal, lessThan(bid));
    final store = await show(tester, g);
    expect(tags(), findsNWidgets(2));
    expect(find.text('Show pair'), findsNothing);
    await tester.tap(find.text('Show trump'));
    await tester.pump(const Duration(milliseconds: 400));
    // One after the other: first trump, then the pair.
    expect(find.text('Trump is ${g.trump!.label}'), findsOneWidget);
    expect(find.text('You show the pair'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1800));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('You show the pair'), findsOneWidget);
    expect(find.text('The bid is now $goal instead of $bid'), findsOneWidget);
    expect(tags(), findsNothing);
    expect(store.loadMatch()!.goal, goal);
    // The table goes on by itself, and it is still your turn.
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('You show the pair'), findsNothing);
    expect(store.loadMatch()!.actor, 0);
    await close(tester);
  });

  testWidgets('against you, a pair raises the bid', (tester) async {
    final g = reach((g) => pairComes(g, 0) && g.bidder == 1);
    final goal = g.goalWithPair(0);
    expect(goal, greaterThan(g.bid));
    await show(tester, g);
    await tester.tap(find.text('Show trump'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('The bid is now $goal'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a pair in a trump you do not know is not given away', (
    tester,
  ) async {
    Game secret(bool Function(Game) stop) =>
        reach(stop, rules: const Rules(seventh: false));
    bool holding(Game g) =>
        g.phase == Phase.playing &&
        g.actor == 0 &&
        !g.trumpOpen &&
        g.goalWithPair(0) != g.goal &&
        g.holdsPair(0);
    await show(tester, secret((g) => holding(g) && g.bidder != 0));
    expect(find.text('Hidden'), findsOneWidget);
    expect(tags(), findsNothing);
    await close(tester);
    await show(tester, secret((g) => holding(g) && g.bidder == 0));
    expect(tags(), findsNWidgets(2));
    await close(tester);
  });

  testWidgets('cards without points are shown and shuffled again', (
    tester,
  ) async {
    final g = reach((g) => g.misdeal && g.handNo > 1, rules: _four);
    final seat = g.voidSeat, dealer = g.dealer;
    final store = await show(tester, g);
    expect(find.textContaining('no points'), findsNothing, reason: 'dealing');
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('no points'), findsOneWidget);
    for (final card in g.hands[seat]) {
      expect(
        find.byWidgetPredicate((w) => w is CardView && w.card == card),
        findsAtLeastNWidgets(1),
      );
    }
    expect(find.text('Deal again'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('no points'), findsNothing);
    expect(store.loadMatch()!.dealer, (dealer + 1) % 4);
    expect(store.loadMatch()!.playedMask, 0);
    await close(tester);
  });

  testWidgets('a 7th card without points is explained', (tester) async {
    final g = reach((g) => g.voidReason == VoidReason.noTrumpPoint);
    await show(tester, g);
    expect(find.text('New deal'), findsOneWidget);
    expect(
      find.textContaining('The 7th card made ${g.trump!.label} trump. '),
      findsOneWidget,
    );
    for (final card in g.owned(g.voidSeat)) {
      expect(
        find.byWidgetPredicate((w) => w is CardView && w.card == card),
        findsOneWidget,
      );
    }
    await tester.tap(find.text('Deal again'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('New deal'), findsNothing);
    await close(tester);
  });

  // Anything that does not fit fails these tests by itself.
  for (final (size, scale) in [
    (const Size(568, 320), 1.0),
    (const Size(568, 320), 1.6),
    (const Size(320, 568), 1.0),
    (const Size(360, 640), 1.6),
    (const Size(1280, 800), 1.0),
    (const Size(800, 1280), 1.3),
  ]) {
    testWidgets('it all fits on ${size.width} x ${size.height} at $scale', (
      tester,
    ) async {
      for (final state in states) {
        final game = Game.fromJson(state);
        await show(tester, game, size: size, textScale: scale);
        await tester.pump(const Duration(milliseconds: 600));
        if (pairComes(game)) {
          await tester.tap(find.text('Show trump'));
          await tester.pump(const Duration(seconds: 2));
          await tester.pump(const Duration(milliseconds: 400));
          expect(find.textContaining('the pair'), findsOneWidget);
        }
        await close(tester);
      }
    });
  }
}
