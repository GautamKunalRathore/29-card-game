import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:twentynine/engine/ai.dart';
import 'package:twentynine/engine/cards.dart';
import 'package:twentynine/engine/game.dart';
import 'package:twentynine/engine/move.dart';

void main() {
  test('computer never uses cards it cannot see', () {
    final r = Random(5);
    var checked = 0;
    final driver = Ai(Difficulty.medium, r);
    var g = Game(random: r);
    while (checked < 150) {
      if (g.actor < 0) {
        g.phase == Phase.matchOver ? g = Game(random: r) : g.nextHand();
        continue;
      }
      if (g.phase == Phase.playing || g.phase == Phase.single) {
        // Same public view, different hidden cards: same decision.
        final x = g.copy(Random(0));
        final y = Ai(Difficulty.medium, Random(99)).imagine(g, g.actor);
        Ai(Difficulty.medium, Random(7)).act(x);
        Ai(Difficulty.medium, Random(7)).act(y);
        expect(
          (x.playedMask, x.trumpOpen, x.trick.length, x.soloist),
          (y.playedMask, y.trumpOpen, y.trick.length, y.soloist),
        );
        checked++;
      }
      driver.act(g);
    }
  });

  group('trump, when out of the suit led,', () {
    List<PlayingCard> cards(String s) =>
        s.split(' ').map(PlayingCard.parse).toList();

    /// Seat 3 is last and has no spade. Seats 0 to 2 have played [trick].
    Game last(String trick, String mine, {int bidder = 0}) {
      final played = cards(trick), own = cards(mine);
      final rest = [
        for (final c in PlayingCard.deck)
          if (!played.contains(c) && !own.contains(c)) c,
      ]..shuffle(Random(4));
      final n = own.length - 1;
      return Game(dealer: 3, random: Random(1))
        ..hands = [
          for (var s = 0; s < 3; s++) rest.sublist(s * n, s * n + n),
          own,
        ]
        ..stock = []
        ..phase = Phase.playing
        ..bidder = bidder
        ..bid = 18
        ..goal = 18
        ..trump = Suit.hearts
        ..tricksDone = 8 - own.length
        ..trick = [for (final (s, c) in played.indexed) Play(s, c, false)]
        // What was played before, so that the cards add up.
        ..playedMask = [
          ...played,
          ...rest.skip(3 * n),
        ].fold(0, (m, c) => m | c.bit)
        ..actor = 3;
    }

    const mine = '8H KH 10D 7D 9C 8C';
    Iterable<Move> tries(Difficulty level, Game g) => [
      for (var i = 0; i < 40; i++) Ai(level, Random(i)).decide(g),
    ];
    // Seat 1, the partner of seat 3, wins the first and loses the second.
    const ours = '9S JS 8S', theirs = 'JS 7S 9S';

    test('medium always shows it', () {
      for (final trick in [ours, theirs, '8S 7S QS']) {
        expect(
          tries(Difficulty.medium, last(trick, mine)).map((m) => m.act),
          everyElement(Act.open),
        );
      }
    });

    test('hard shows it for points, and feeds a round its partner has', () {
      expect(
        tries(Difficulty.hard, last(theirs, mine)).map((m) => m.act),
        everyElement(Act.open),
      );
      for (final m in tries(Difficulty.hard, last(ours, mine))) {
        expect(m.act, Act.play);
        expect(m.card.points, greaterThan(0));
      }
    });

    /// The same once trump is open.
    Game open(String trick, String mine) => last(trick, mine)..trumpOpen = true;
    bool trumps(Move m) => m.act == Act.play && m.card.suit == Suit.hearts;

    test('once it is open, medium and hard take rounds with it', () {
      for (final level in [Difficulty.medium, Difficulty.hard]) {
        expect(tries(level, open(theirs, mine)).every(trumps), isTrue);
      }
      expect(
        tries(Difficulty.medium, open('8S 7S QS', mine)).every(trumps),
        isTrue,
      );
    });

    test('in the middle of a round, hard goes for points as well', () {
      final g = last(theirs, mine);
      final early = g
        ..trick.removeLast()
        ..trick.removeAt(0)
        ..trick[0] = Play(2, PlayingCard.parse('9S'), false)
        ..hands[0].add(PlayingCard.parse('JS'))
        ..hands[1].add(PlayingCard.parse('7S'))
        ..playedMask &=
            ~(PlayingCard.parse('JS').bit | PlayingCard.parse('7S').bit);
      expect(
        tries(Difficulty.hard, early).map((m) => m.act),
        everyElement(Act.open),
      );
    });

    test('easy forgets it at times, but not more than twice', () {
      final g = last(theirs, mine);
      final shown = tries(
        Difficulty.easy,
        g,
      ).where((m) => m.act == Act.open).length;
      expect(shown, inInclusiveRange(5, 30));
      // Once by each of the two opponents, which is enough for this hand.
      for (final seat in [1, 3]) {
        g.tricks.add([
          Play(0, PlayingCard.parse('QS'), false),
          Play(seat, PlayingCard.parse('7C'), false),
        ]);
      }
      expect(
        tries(Difficulty.easy, g).map((m) => m.act),
        everyElement(Act.open),
      );
    });

    test('a bidder without any trump left keeps quiet', () {
      // Except on medium, which always shows it.
      for (final (level, act) in [
        (Difficulty.medium, Act.open),
        (Difficulty.hard, Act.play),
      ]) {
        final g = last(theirs, '10D 7D 9C 8C KC QD', bidder: 3);
        expect(tries(level, g).map((m) => m.act), everyElement(act));
      }
    });
  });

  /// Seat 0 has bid 16 and holds [mine]; [stock] is what they get next.
  Game bought(String mine, {String? next}) {
    final g =
        Game(
            dealer: 3,
            random: Random(1),
            rules: const Rules(
              minPoints: MinPoints.off,
              seventhPoint: SeventhPoint.off,
            ),
          )
          ..placeBid(16)
          ..pass()
          ..pass()
          ..pass();
    List<PlayingCard> cards(String s) =>
        s.split(' ').map(PlayingCard.parse).toList();
    final own = cards(mine), later = next == null ? null : cards(next);
    final rest = [
      for (final c in PlayingCard.deck)
        if (!own.contains(c) && !(later?.contains(c) ?? false)) c,
    ]..shuffle(Random(3));
    g.hands[0] = own;
    for (var s = 1; s < 4; s++) {
      g.hands[s] = rest.sublist(s * 4 - 4, s * 4);
    }
    return g..stock = [...?later, ...rest.sublist(12)];
  }

  test('takes a long suit as trump, and the seventh card with none', () {
    final strong = bought('JS 9S AS 7H');
    Ai(Difficulty.hard, Random(1)).act(strong);
    expect((strong.trump, strong.seventh), (Suit.spades, false));
    final weak = bought('7S 7H 7C 7D');
    Ai(Difficulty.hard, Random(1)).act(weak);
    expect((weak.trump, weak.seventh), (null, true));
  });

  test('plays single with a hand that wins, not with an ordinary one', () {
    bool single(String four, String next) {
      final g = bought(four, next: next)
        ..chooseSeventh()
        ..answerDouble(false)
        ..answerDouble(false)
        ..answerSingle(false)
        ..answerSingle(false)
        ..answerSingle(false);
      expect((g.phase, g.actor), (Phase.single, 0));
      Ai(Difficulty.hard, Random(2)).act(g);
      return g.soloist == 0;
    }

    expect(single('JS 9S AS 10S', 'JH 9H AH KH'), isTrue);
    expect(single('JS 9H AS 7D', 'JH 8H 7C KD'), isFalse);
  });

  test('a bold partner bids more often than a careful one', () {
    int bids(RiskStyle style) {
      var n = 0;
      for (var seed = 0; seed < 150; seed++) {
        final g = Game(
          dealer: 3,
          random: Random(seed),
          rules: const Rules(minPoints: MinPoints.off),
        );
        Ai(Difficulty.hard, Random(seed), style).act(g);
        if (g.bid > 0) n++;
      }
      return n;
    }

    final n = [for (final s in RiskStyle.values) bids(s)];
    // ignore: avoid_print
    print('opening bids out of 150: $n');
    expect(n[0] + 15, lessThan(n[1]));
    expect(n[1] + 15, lessThan(n[2]));
  });
}
