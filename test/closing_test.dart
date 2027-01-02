import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:twentynine/engine/cards.dart';
import 'package:twentynine/engine/game.dart';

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
      const wait = Rules(pairWaits: true);
      expect(_table(pair, points: [18, 2], rules: wait).closing, isNull);
      final enough = _table(pair, points: [22, 2], rules: wait);
      expect(enough.closing!.delta, 1);
      // If it is shown together with trump, there is none any more.
      expect(_table(pair, points: [18, 2]).closing!.delta, 1);
      // Whoever holds one of the two knows better.
      const known = ['7D KH QC', '8C QH 8D', 'QD 9C 8S', 'JD 7C 7S'];
      final knows = _table(known, points: [18, 2], rules: wait);
      expect(knows.closing!.delta, 1);
      // So does everybody once the two are known not to be together.
      final voids = _table(pair, points: [18, 2], rules: wait)
        ..voids = [0, 2, 0, 2];
      expect(voids.closing!.delta, 1);
      const off = Rules(pair: false);
      expect(_table(pair, points: [18, 2], rules: off).closing!.delta, 1);
    });
    test('with trump hidden, a pair may come, and trump must come', () {
      expect(
        (_table(open, points: [18, 2])..trumpOpen = false).closing,
        isNull,
        reason: 'the defenders may have the pair',
      );
      final g = _table(open, points: [22, 2])..trumpOpen = false;
      expect(g.closing!.delta, 1);
      const cancels = Rules(lastOpens: false);
      final off = _table(open, points: [22, 2], rules: cancels)
        ..trumpOpen = false;
      expect(off.closing, isNull);
      expect(off.closeRound, throwsA(isA<IllegalMove>()));
      g.closeRound();
      expect((g.trumpOpen, g.scores[0]), (true, 1));
    });
    test('needs at least two cards each', () {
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
}
