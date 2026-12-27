import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:twentynine/engine/cards.dart';
import 'package:twentynine/engine/game.dart';

/// Plays random legal matches, checking invariants and save/load each step.
void randomMatches(int shard) {
  test('random matches keep every invariant ($shard)', () {
    var singles = 0;
    for (var seed = shard; seed < 200; seed += 4) {
      final r = Random(seed);
      var g = Game(random: r);
      while (g.phase != Phase.matchOver) {
        switch (g.phase) {
          case Phase.bidding:
            final low = g.lowestBid;
            if (g.canMatch && r.nextBool()) {
              g.matchBid();
            } else if (low != null && low < 21 && r.nextInt(3) == 0) {
              g.placeBid(low);
            } else {
              g.pass();
            }
          case Phase.chooseTrump:
            r.nextInt(3) == 0
                ? g.chooseSeventh()
                : g.chooseTrump(Suit.values[r.nextInt(4)]);
          case Phase.doubling:
            g.answerDouble(r.nextInt(5) == 0);
          case Phase.redoubling:
            g.answerRedouble(r.nextInt(3) == 0);
          case Phase.single:
            for (var s = 0; s < 4; s++) {
              expect(g.owned(s).length, 8);
            }
            g.answerSingle(g.hasWeakCard(g.actor) && r.nextInt(12) == 0);
          case Phase.playing:
            if (g.canReveal && r.nextBool()) g.revealTrump();
            final legal = g.legalCards;
            expect(legal, isNotEmpty);
            g.play(legal[r.nextInt(legal.length)]);
          case Phase.voided:
            g.nextHand();
          case Phase.handOver:
            if (g.soloist >= 0) {
              singles++;
              expect(g.history.last.delta.abs(), 3);
              expect(g.tricks.every((t) => t.length == 3), isTrue);
              expect(g.hands[g.sittingOut].length, 8);
            } else {
              expect(g.points[0] + g.points[1], 28);
              expect(g.playedMask, 0xFFFFFFFF);
              expect(g.trumpOpen, isTrue);
            }
            g.nextHand();
          case Phase.matchOver:
        }
        if (g.phase == Phase.playing || g.phase == Phase.bidding) {
          var mask = g.playedMask;
          for (final x in [
            for (var s = 0; s < 4; s++) ...g.owned(s),
            ...g.stock,
          ]) {
            expect(mask & x.bit, 0, reason: 'duplicate card');
            mask |= x.bit;
          }
          expect(mask, 0xFFFFFFFF);
        }
        final text = jsonEncode(g.toJson());
        final back = Game.fromJson(jsonDecode(text) as Map<String, dynamic>);
        expect(jsonEncode(back.toJson()), text);
      }
      expect(g.winner, isNotNull);
    }
    expect(singles, greaterThan(20));
  });
}
