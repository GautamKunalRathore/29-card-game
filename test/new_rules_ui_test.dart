import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:twentynine/audio.dart';
import 'package:twentynine/controller.dart';
import 'package:twentynine/engine/ai.dart';
import 'package:twentynine/engine/cards.dart';
import 'package:twentynine/engine/game.dart';
import 'package:twentynine/engine/move.dart';
import 'package:twentynine/store.dart';
import 'package:twentynine/ui/card_back.dart';
import 'package:twentynine/ui/card_view.dart';
import 'package:twentynine/ui/felt.dart';
import 'package:twentynine/ui/score_board.dart';
import 'package:twentynine/ui/table_screen.dart';

import 'support.dart';

/// A match in which you have won the bid and hold [mine], four cards now and
/// four with the second deal.
Game bought(String mine, {int dealer = 3}) {
  final own = mine.split(' ').map(PlayingCard.parse).toList();
  final rest = [
    for (final c in PlayingCard.deck)
      if (!own.contains(c)) c,
  ]..shuffle(Random(4));
  final g = Game(dealer: dealer, random: Random(1))
    ..hands = [
      own.sublist(0, 4),
      for (var i = 0; i < 3; i++) rest.sublist(i * 4, i * 4 + 4),
    ]
    ..stock = [...own.sublist(4), ...rest.sublist(12)];
  while (g.phase == Phase.bidding) {
    g.actor == GameController.you && !g.canMatch ? g.placeBid(17) : g.pass();
  }
  return g;
}

/// The others never double, never play alone, and otherwise play as usual.
Future<Move> quiet(Game game, Difficulty level, RiskStyle style) async =>
    switch (game.phase) {
      Phase.doubling => const Move.double_(yes: false),
      Phase.single => const Move.single(yes: false),
      _ => Ai(Difficulty.easy, Random(2)).decide(game),
    };

void main() {
  setUpAll(loadFonts);

  Future<Store> show(
    WidgetTester tester,
    Game game, {
    Think think = quiet,
    Size size = const Size(800, 360),
  }) async {
    setScreen(tester, size);
    final store = await testStore({'speed': 'fast'});
    await tester.pumpWidget(
      app(
        store,
        home: TableScreen(game: game, store: store, think: think),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    return store;
  }

  Future<void> wait(WidgetTester tester, Finder f) async {
    for (var i = 0; i < 60 && f.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(f, findsOneWidget);
    // New buttons take a moment before they react.
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  Finder inHand(String code) => find.byWidgetPredicate(
    (w) => w is CardView && w.card == PlayingCard.parse(code),
  );

  testWidgets('choosing a suit keeps all eight cards in your hand', (
    tester,
  ) async {
    await show(tester, bought('JS 9S AH 7C QD KD 8H 10C'));
    expect(find.text('Your secret'), findsNothing);
    await tester.tap(find.byKey(const ValueKey(Suit.spades)));
    await wait(tester, find.text('Your lead'));
    for (final code in 'JS 9S AH 7C QD KD 8H 10C'.split(' ')) {
      expect(inHand(code), findsOneWidget);
    }
    expect(find.text('Your secret'), findsOneWidget);
    await close(tester);
  });

  testWidgets('your 7th card lies face down until trump is opened', (
    tester,
  ) async {
    await show(tester, bought('JS 9S AH 7C QD KD 8H 10C'));
    await tester.tap(find.text('7th card'));
    await tester.pump();
    // Named on the trump tile, but not dealt yet.
    expect(find.text('7th card'), findsOneWidget);
    await wait(tester, find.text('Your lead'));
    expect(inHand('8H'), findsNothing);
    expect(
      find.bySemanticsLabel('Your 7th card, face down, 8 of Hearts'),
      findsOneWidget,
    );
    await close(tester);
  });

  testWidgets('the leader is asked twice before playing single', (
    tester,
  ) async {
    final store = await show(tester, bought('JS 9S AS 10S JH 9H AH 7D'));
    await tester.tap(find.byKey(const ValueKey(Suit.spades)));
    await wait(tester, find.text('Your lead'));
    await tester.tap(find.text('Play single'));
    await tester.pumpAndSettle();
    expect(find.text('Play single?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(store.loadMatch()!.phase, Phase.single);

    await tester.tap(find.text('Play single'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Play single'));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(store.loadMatch()!.soloist, GameController.you);
    expect(find.text('Sits out'), findsOneWidget);
    expect(find.text('Win every round'), findsOneWidget);

    // Leading the loser first ends it at once.
    await tester.tap(inHand('7D'));
    await wait(tester, find.text('Single lost'));
    expect(store.loadMatch()!.scores, [-3, 0]);
    expect(
      find.descendant(
        of: find.byType(SixCard),
        matching: find.bySemanticsLabel('3 of 6 black spades'),
      ),
      findsWidgets,
    );
    await tester.tap(find.text('See every card'));
    await tester.pumpAndSettle();
    await tester.drag(
      find.text('Every card of this hand'),
      const Offset(0, -9),
    );
    expect(find.text('Not played', skipOffstage: false), findsOneWidget);
    await close(tester);
  });

  testWidgets('others are asked before the first lead, if they have a Jack', (
    tester,
  ) async {
    // Right deals, so Partner leads and you are asked before that.
    await show(tester, bought('JS 9S AH 7C QD KD 8H 10C', dealer: 1));
    await tester.tap(find.byKey(const ValueKey(Suit.spades)));
    await wait(tester, find.textContaining('Play single for 3 points?'));
    await tester.tap(find.text('No'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('Play single'), findsNothing);
    await close(tester);

    final store = await show(
      tester,
      bought('KS 9S AH 7C QD KD 8H 10C', dealer: 1),
    );
    await tester.tap(find.byKey(const ValueKey(Suit.spades)));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.textContaining('Play single'), findsNothing);
    }
    expect(store.loadMatch()!.phase, Phase.playing);
    await close(tester);
  });

  testWidgets('you watch while Partner plays single', (tester) async {
    var alone = false;
    final store = await show(
      tester,
      bought('KS 9S AH 7C QD KD 8H 10C'),
      think: (game, level, style) async {
        if (game.phase != Phase.single || game.actor != 2) {
          return quiet(game, level, style);
        }
        alone = true;
        return const Move.single(yes: true);
      },
      size: const Size(360, 760),
    );
    await tester.tap(find.byKey(const ValueKey(Suit.spades)));
    await wait(
      tester,
      find.text('Partner plays single. You sit this hand out'),
    );
    expect(alone, isTrue);
    await wait(tester, find.text('Next hand'));
    final h = store.loadMatch()!.history.single;
    expect((h.single, h.bidder, h.delta.abs()), (true, 2, 3));
    await close(tester);
  });

  testWidgets('a hint for the leader names a card when single is no good', (
    tester,
  ) async {
    await show(
      tester,
      bought('JS 9H AH 7C QD KD 8H 10C'),
      think: (g, l, s) {
        return g.actor == GameController.you
            ? thinkInline(g, l, s)
            : quiet(g, l, s);
      },
    );
    await tester.tap(find.byKey(const ValueKey(Suit.spades)));
    await wait(tester, find.text('Your lead'));
    await tester.tap(find.byTooltip('Hint'));
    await wait(tester, find.textContaining('Hint: lead the'));
    await close(tester);
  });

  testWidgets('trump nobody showed turns over for the last round', (
    tester,
  ) async {
    List<PlayingCard> two(String s) =>
        s.split(' ').map(PlayingCard.parse).toList();
    // Everybody could follow suit for seven rounds.
    final g = Game(dealer: 3, random: Random(1))
      ..hands = [two('7H 7S'), two('8H KC'), two('9H QC'), two('QH AC')]
      ..stock = []
      ..phase = Phase.playing
      ..bidder = 1
      ..bid = 17
      ..goal = 17
      ..trump = Suit.spades
      ..tricksDone = 6
      ..leader = 0
      ..actor = 0;
    await show(tester, g, think: thinkInline);
    await tester.tap(find.byKey(ValueKey(PlayingCard.parse('7H').id)));
    await wait(tester, find.text('Trump is Spades'));
    expect((g.tricksDone, g.trumpOpen), (7, true));
    expect(find.textContaining('Nobody showed it.'), findsOneWidget);
    // The last cards play themselves, and the 7 of trump takes them.
    for (var i = 0; i < 12 && g.phase == Phase.playing; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect((g.lastWinner, g.history.length), (0, 1));
    await close(tester);
  });

  testWidgets('a hand nobody opened trump in is cancelled quietly', (
    tester,
  ) async {
    final audio = RecordingAudio();
    final store = await testStore();
    final g =
        Game(dealer: 3, random: Random(1), rules: const Rules(lastOpens: false))
          ..hands = [
            for (final c in ['7H', '8H', '9H', 'QH']) [PlayingCard.parse(c)],
          ]
          ..stock = []
          ..phase = Phase.playing
          ..bidder = 1
          ..bid = 17
          ..goal = 17
          ..trump = Suit.spades
          ..tricksDone = 7
          ..leader = 0
          ..actor = 0;
    final c = GameController(g, store, think: thinkInline, audio: audio);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect((c.game.phase, c.handFinished), (Phase.voided, true));
    expect(c.game.voidReason, VoidReason.neverOpened);
    expect(audio.heard, isNot(contains(Sfx.handLost)));
    c.nextHand();
    expect(c.game.phase, Phase.bidding);
    c.dispose();
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a double tap on the bid does not choose trump as well', (
    tester,
  ) async {
    // You speak last, so winning the bid leads straight to choosing trump.
    final g = Game(dealer: 0, random: Random(1))
      ..pass()
      ..pass()
      ..pass();
    await show(tester, g);
    final at = tester.getCenter(find.text('Bid 16'));
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 100));
    expect(g.phase, Phase.chooseTrump);
    for (final target in [
      find.text('7th card'),
      find.byKey(const ValueKey(Suit.hearts)),
    ]) {
      await tester.tap(target, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(g.phase, Phase.chooseTrump);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey(Suit.hearts)));
    await tester.pump();
    expect(g.trump, Suit.hearts);
    await close(tester);
  });

  testWidgets('the stake and a 7th card are announced for what they are', (
    tester,
  ) async {
    final store = await testStore();
    GameController won(int bid) {
      final g = Game(
        dealer: 3,
        random: Random(1),
        rules: const Rules(highBids: true),
      )..placeBid(bid);
      while (g.phase == Phase.bidding) {
        g.pass();
      }
      return GameController(g, store, think: quiet);
    }

    final high = won(21)..act(Move.trump(Suit.clubs));
    expect(high.game.stake, 2);
    expect(high.notice, 'A bid of 21 counts double');
    final low = won(17)..act(const Move.seventh());
    expect(low.notice, 'Your 7th card will be trump');
    high.dispose();
    low.dispose();
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('the board shows who took each round, and trump', (tester) async {
    PlayingCard c(String s) => PlayingCard.parse(s);
    final g = Game(dealer: 3, random: Random(1))
      ..scores = [4, -2]
      ..phase = Phase.playing
      ..bidder = 1
      ..bid = 18
      ..goal = 18
      ..trump = Suit.hearts
      ..points = [5, 1]
      ..tricks = [
        [
          for (final (i, x) in ['JS', '9S', '7S', '8S'].indexed)
            Play(i, c(x), false),
        ],
        [
          for (final (i, x) in ['7C', '10C', '8C', 'QC'].indexed)
            Play(i, c(x), false),
        ],
      ];
    final table = GameController(g, await testStore(), think: thinkInline);
    addTearDown(table.dispose);
    Future<void> board() => tester.pumpWidget(
      MaterialApp(
        theme: buildThemeForTest(),
        home: Scaffold(
          body: Column(
            key: UniqueKey(),
            children: [
              ScoreBoard(
                game: g,
                seats: const Seats(),
                onScores: () {},
                onRounds: () {},
                oneLine: true,
              ),
              SizedBox(
                width: 66,
                height: 92,
                child: TrumpTile(controller: table),
              ),
            ],
          ),
        ),
      ),
    );
    await board();
    expect(find.bySemanticsLabel(RegExp('4 of 6 hearts')), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('2 of 6 black spades')),
      findsOneWidget,
    );
    expect(find.text('of 18'), findsOneWidget);
    expect(
      find.text('Right bid 18, 17 to go', findRichText: true),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Rounds. Us 5. Them 1.'), findsOneWidget);
    // Their secret suit is not given away.
    expect(find.text('Hidden'), findsOneWidget);
    expect(find.byType(CardBack), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Hearts')), findsNothing);
    g.trumpOpen = true;
    await board();
    expect(find.bySemanticsLabel('Trump is Hearts'), findsOneWidget);
  });
}
