import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:twentynine/engine/ai.dart';
import 'package:twentynine/engine/cards.dart';
import 'package:twentynine/engine/game.dart';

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
