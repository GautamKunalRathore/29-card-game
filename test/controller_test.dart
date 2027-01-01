import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:twentynine/audio.dart';
import 'package:twentynine/controller.dart';
import 'package:twentynine/engine/cards.dart';
import 'package:twentynine/engine/game.dart';
import 'package:twentynine/engine/move.dart';
import 'package:twentynine/store.dart';
import 'package:twentynine/ui/card_view.dart';
import 'package:twentynine/ui/table_screen.dart';

import 'support.dart';

List<PlayingCard> cards(String s) => [
  for (final code in s.split(' ').where((c) => c.isNotEmpty))
    PlayingCard.parse(code),
];

/// A hand in play. [hands] start with yours, then Right, Partner and Left.
Game playing(
  List<String> hands, {
  required String indicator,
  required int bidder,
  required int leader,
  int tricksDone = 0,
  Rules rules = const Rules(),
}) => Game(dealer: 3, random: Random(1), rules: rules)
  ..hands = [for (final h in hands) cards(h)]
  ..stock = []
  ..phase = Phase.playing
  ..bidder = bidder
  ..bid = 18
  ..goal = 18
  ..indicator = PlayingCard.parse(indicator)
  ..trump = PlayingCard.parse(indicator).suit
  ..tricksDone = tricksDone
  ..leader = leader
  ..actor = leader;

GameController control(
  Game game,
  Store store, [
  GameAudio audio = const GameAudio(),
]) => GameController(game, store, think: thinkInline, audio: audio);

void main() {
  setUpAll(loadFonts);

  testWidgets('your last card waits if you could open trump with it', (
    tester,
  ) async {
    // Left leads the last trick. You can only win it by opening trump.
    final c = control(
      playing(
        ['JS', '', '8H', 'AH'],
        indicator: '7S',
        bidder: 1,
        leader: 3,
        tricksDone: 7,
        rules: const Rules(lastOpens: false),
      ),
      await testStore(),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 3));
    expect(c.game.canReveal, isTrue);
    expect(c.yourTurn, isTrue);
    c.act(const Move.open());
    expect((c.showingTrump, c.trumpShownBy, c.yourTurn), (true, 0, false));
    await tester.pump(const Duration(milliseconds: 2100));
    expect(c.showingTrump, isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(c.game.hands[0], isEmpty, reason: 'nothing left to decide');
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(c.game.lastWinner, GameController.you);
    c.dispose();
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('your last card plays itself when there is no choice', (
    tester,
  ) async {
    final c = control(
      playing(
        ['7H', '', '8H', 'AH'],
        indicator: '7S',
        bidder: 1,
        leader: 3,
        tricksDone: 7,
        rules: const Rules(lastOpens: false),
      ),
      await testStore(),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(c.game.hands[0], isEmpty);
    c.dispose();
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('nothing can be pressed until the shuffle is over', (
    tester,
  ) async {
    final c = control(Game(dealer: 3, random: Random(1)), await testStore());
    expect(c.yourTurn, isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(c.yourTurn, isTrue);
    c.act(const Move.bid(16));
    expect(c.game.bid, 16);
    c.dispose();
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a new match is saved before anyone acts', (tester) async {
    final store = await testStore();
    final game = Game(dealer: 3, target: 3, random: Random(1));
    final c = control(game, store);
    expect(store.loadMatch()?.target, 3);
    expect(store.loadMatch()?.hands, game.hands);
    c.dispose();
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a finished match can be followed by another', (tester) async {
    final store = await testStore({'target': 3});
    final audio = RecordingAudio();
    final c = control(
      playing(
        ['7H', '', '8H', 'AH'],
        indicator: '7S',
        bidder: 1,
        leader: 3,
        tricksDone: 7,
      )..scores = [0, -5],
      store,
      audio,
    );
    c.playAgain();
    expect(c.game.tricksDone, 7, reason: 'not while a match is on');
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(c.game.winner, 0);
    expect(store.loadMatch(), isNull);
    expect((store.played, store.won, store.streak), (1, 1, 1));

    audio.heard.clear();
    c.playAgain();
    expect(c.game.scores, [0, 0]);
    expect(c.game.target, 3, reason: 'uses the current settings');
    expect(audio.heard, [Sfx.shuffle]);
    expect(store.loadMatch(), isNotNull);
    c.dispose();
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a picked card is let go once it cannot be played', (
    tester,
  ) async {
    setScreen(tester, const Size(800, 360));
    final store = await testStore({'tapTwice': true});
    await tester.pumpWidget(
      app(
        store,
        home: TableScreen(
          game: playing(
            ['JS 8C', '9D', '8H KD', 'AH QD'],
            indicator: '7S',
            bidder: 1,
            leader: 3,
            tricksDone: 6,
          ),
          store: store,
          think: thinkInline,
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    final club = find.byWidgetPredicate(
      (w) => w is CardView && w.card == PlayingCard.parse('8C'),
    );
    await tester.tap(club);
    await tester.pump();
    expect(tester.widget<CardView>(club).highlight, isNotNull);
    await tester.tap(find.text('Show trump'));
    await tester.pump();
    expect(tester.widget<CardView>(club).highlight, isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
