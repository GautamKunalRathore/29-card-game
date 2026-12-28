import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:twentynine/engine/ai.dart';
import 'package:twentynine/engine/cards.dart';
import 'package:twentynine/engine/game.dart';
import 'package:twentynine/engine/move.dart';

List<PlayingCard> _cards(String s) => [
  for (final code in s.split(' ')) PlayingCard.parse(code),
];

/// Hearts are trump and open, and seat 0 leads. Every card that is not in
/// [hands] has been played.
Game _table(
  List<String> hands, {
  required List<int> points,
  int bidder = 0,
  int bid = 18,
  int goal = 0,
  int stake = 1,
  bool swept = false,
  Rules rules = const Rules(),
}) {
  final g = Game(dealer: 3, random: Random(1), rules: rules)
    ..hands = [for (final h in hands) _cards(h)]
    ..stock = []
    ..phase = Phase.playing
    ..bidder = bidder
    ..bid = bid
    ..goal = goal == 0 ? bid : goal
    ..stake = stake
    ..trump = Suit.hearts
    ..trumpOpen = true
    ..leader = 0
    ..actor = 0
    ..points = points
    ..tricksDone = 8 - hands.first.split(' ').length;
  g.playedMask = 0xFFFFFFFF;
  for (final c in g.hands.expand((h) => h)) {
    g.playedMask &= ~c.bit;
  }
  // One earlier trick decides whether all eight are still possible.
  final winner = swept ? bidder : nextSeat(bidder);
  g.tricks = [
    [
      Play(winner, PlayingCard.parse('JS'), true),
      for (var i = 1; i < 4; i++)
        Play((winner + i) % 4, PlayingCard.parse('7S'), true),
    ],
  ];
  return g;
}

void main() {
  group('closing the round', () {
    // Nobody can be sure of the rest, and both trump court cards are gone.
    const open = ['7D 8C', '9D 8D', 'QD 9C', 'JD 7C'];

    test('is possible once the bid is made', () {
      final g = _table(open, points: [18, 2]);
      expect((g.closing!.delta, g.closing!.waives), (1, false));
      g.closeRound();
      final h = g.history.last;
      expect((g.phase, g.actor, g.scores[0]), (Phase.handOver, -1, 1));
      expect((h.closed, h.made, h.points, h.stake), (true, true, 18, 1));
      expect(g.hands.map((h) => h.length), everyElement(2));
      expect(_table(open, points: [17, 3]).closing, isNull);
    });
    test('is up to the other side as well', () {
      expect(_table(open, points: [2, 18], bidder: 1).closing!.delta, 1);
    });
    test('is possible once the bid cannot be made any more', () {
      // Nine points are left, and seven would do.
      final g = _table(open, points: [9, 11], stake: 2);
      expect(g.closing, isNull);
      final lost = _table(open, points: [8, 13], stake: 2);
      expect(lost.maxBid - 21, 8);
      expect(lost.closing, isNull, reason: 'half of 18 may still be reached');
      final certain = _table(open, points: [9, 13], stake: 2);
      expect((certain.closing!.delta, certain.closing!.waives), (-2, false));
      final heavy = _table(open, points: [0, 21]);
      expect((heavy.closing!.delta, heavy.closing!.waives), (-2, false));
    });
    test('defenders may give up the double loss, bidders may not', () {
      final g = _table(open, points: [13, 8], bidder: 1);
      expect((g.closing!.delta, g.closing!.waives), (-1, true));
      expect(_table(open, points: [8, 13]).closing, isNull);
    });
    test('bidders may give up all eight tricks, defenders may not', () {
      final g = _table(open, points: [20, 0], swept: true, stake: 2);
      expect((g.closing!.delta, g.closing!.waives), (2, true));
      g.closeRound();
      expect((g.scores[0], g.history.last.swept), (2, false));
      final theirs = _table(open, points: [0, 20], bidder: 1, swept: true);
      expect(theirs.closing, isNull);
      const off = Rules(sweep: false);
      final plain = _table(
        open,
        points: [0, 20],
        bidder: 1,
        swept: true,
        rules: off,
      );
      expect(plain.closing!.delta, 1);
    });
    test('whoever wins the rest for certain gets all of it', () {
      const mine = ['9H 9D', '8H AD', '10D QD', 'KD 7C'];
      expect(
        _table(mine, points: [12, 9]).closing,
        isNull,
        reason: 'the 8 of trump could take the 9 of diamonds',
      );
      const sure = ['9H 9D', '8C AD', '10D QD', 'KD 7C'];
      final g = _table(sure, points: [12, 10]);
      expect((g.closing!.points, g.closing!.rest), (19, true));
      g.closeRound();
      expect((g.points[0], g.scores[0]), (19, 1));
      // All of them were won by the bidders, so it counts double.
      final all = _table(sure, points: [22, 0], swept: true);
      expect((all.closing!.delta, all.closing!.waives), (2, false));
      expect((all..closeRound()).history.last.swept, isTrue);
      // The defenders keep the bidders at what they have.
      final kept = _table(sure, points: [10, 14], bidder: 1);
      expect((kept.closing!.points, kept.closing!.delta), (14, -1));
    });
    test('waits while a pair could change the bid', () {
      const pair = ['7D 8C QC', 'KH QH 8D', 'QD 9C 8S', 'JD 7C 7S'];
      expect(_table(pair, points: [18, 2]).closing, isNull);
      expect(_table(pair, points: [22, 2]).closing!.delta, 1);
      // Whoever holds one of the two knows better.
      const known = ['7D KH QC', '8C QH 8D', 'QD 9C 8S', 'JD 7C 7S'];
      expect(_table(known, points: [18, 2]).closing!.delta, 1);
      // So does everybody once the two are known not to be together.
      final voids = _table(pair, points: [18, 2])..voids = [0, 2, 0, 2];
      expect(voids.closing!.delta, 1);
      const off = Rules(pair: false);
      expect(_table(pair, points: [18, 2], rules: off).closing!.delta, 1);
    });
    test('needs an open trump, and at least two cards each', () {
      final g = _table(open, points: [18, 2])..trumpOpen = false;
      expect(g.closing, isNull);
      expect(g.closeRound, throwsA(isA<IllegalMove>()));
      final last = _table(['7D', '9D', 'QD', 'JD'], points: [18, 2]);
      expect(last.closing, isNull);
      final single = _table(open, points: [18, 2])..soloist = 0;
      expect(single.closing, isNull);
    });
    test('takes back the cards of an unfinished trick', () {
      final g = _table(open, points: [18, 2])..play(PlayingCard.parse('7D'));
      expect(g.closing!.delta, 1);
      g.closeRound();
      expect(g.trick, isEmpty);
      expect(g.hands[0], unorderedEquals(_cards('7D 8C')));
    });
  });

  // Whenever a player may close, every way the cards could lie and be played
  // must end with the very result that closing promises.
  test('never promises anything but the certain result', () {
    final r = Random(7);
    final easy = Ai(Difficulty.easy, r);
    var offers = 0, waived = 0, doubled = 0, rest = 0, lost = 0, hands = 0;
    var offered = false, handsWith = 0, saved = 0;

    /// Plays on at random from what the player to act can see.
    int playOut(Game g, Closing end) {
      final me = g.actor, sim = easy.imagine(g, me);
      while (sim.phase == Phase.playing) {
        if (sim.canShowPair && r.nextBool()) sim.showPair();
        final legal = sim.legalCards;
        sim.play(legal[r.nextInt(legal.length)]);
      }
      return sim.history.last.delta;
    }

    for (var match = 0; match < 24; match++) {
      var g = Game(random: r);
      while (g.phase != Phase.matchOver) {
        if (g.actor < 0) {
          if (g.phase == Phase.handOver) {
            hands++;
            if (offered) handsWith++;
          }
          offered = false;
          g.nextHand();
          continue;
        }
        final end = g.closing;
        if (end != null) {
          offers++;
          if (!offered) saved += 8 - g.tricksDone;
          offered = true;
          if (end.waives) waived++;
          if (end.rest) rest++;
          if (!end.made) lost++;
          if (end.delta.abs() > g.stake) doubled++;
          final mine = teamOf(g.actor) == teamOf(g.bidder) ? 1 : -1;
          for (var i = 0; i < 12; i++) {
            final delta = playOut(g, end);
            if (end.waives) {
              expect(delta * mine, greaterThanOrEqualTo(end.delta * mine));
              expect(delta.sign, end.delta.sign);
            } else {
              expect(delta, end.delta);
            }
          }
        }
        // Playing at random leads to stranger hands than playing well.
        if (g.phase == Phase.playing && r.nextInt(3) == 0) {
          if (g.canReveal) g.revealTrump();
          final legal = g.legalCards;
          Move.play(legal[r.nextInt(legal.length)]).apply(g);
        } else {
          easy.act(g);
        }
      }
    }
    // ignore: avoid_print
    print(
      '$hands hands, $handsWith could be closed with '
      '${(saved / handsWith).toStringAsFixed(1)} rounds to go; '
      '$offers offers, $waived waive, $rest rest, $lost lost, $doubled double',
    );
    expect(handsWith / hands, greaterThan(0.3));
    for (final n in [waived, rest, lost, doubled]) {
      expect(n, greaterThan(5));
    }
  });
}
