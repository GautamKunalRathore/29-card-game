import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:twentynine/engine/cards.dart';
import 'package:twentynine/engine/game.dart';
import 'package:twentynine/engine/move.dart';

import 'dice.dart';

/// Plays random legal matches, checking invariants and save/load each step.
void randomMatches(int shard) {
  test('random matches keep every invariant ($shard)', () {
    var singles = 0, asked = 0, pairs = 0, misdeals = 0, closed = 0;
    // The usual rules, those of version 1.4, and twice whatever comes up.
    Rules rules(Random r) => switch (shard) {
      0 => const Rules(),
      1 => Rules.fromJson(const [
        true, true, false, false, true, true, false, false, 1, false, //
      ]),
      _ => randomRules(r),
    };
    for (var seed = shard; seed < 400; seed += 4) {
      final r = Random(seed);
      var g = Game(random: r, rules: rules(r));
      while (g.phase != Phase.matchOver) {
        switch (g.phase) {
          case Phase.bidding ||
              Phase.chooseTrump ||
              Phase.doubling ||
              Phase.redoubling:
            randomMove(g, r).apply(g);
          case Phase.single:
            for (var s = 0; s < 4; s++) {
              expect(g.owned(s).length, 8);
              if (g.rules.minPoints != MinPoints.off) {
                expect(g.owned(s).any((c) => c.points > 0), isTrue);
              }
            }
            if (g.seventh && g.rules.seventhPoint != SeventhPoint.off) {
              bool point(PlayingCard c) => c.suit == g.trump && c.points > 0;
              expect(
                g.owned(g.bidder).where(point).length,
                greaterThan(
                  g.rules.seventhPoint == SeventhPoint.another &&
                          point(g.indicator!)
                      ? 1
                      : 0,
                ),
              );
            }
            randomMove(g, r).apply(g);
          case Phase.playing:
            if (g.closing != null && r.nextInt(8) == 0) {
              g.closeRound();
              break;
            }
            if (g.closing == null) {
              expect(g.closeRound, throwsA(isA<IllegalMove>()));
            }
            expect(g.legalCards, isNotEmpty);
            final move = randomMove(g, r);
            if (move.act == Act.pair) asked++;
            move.apply(g);
          case Phase.voided:
            if (g.misdeal) misdeals++;
            final dealer = g.dealer;
            g.nextHand();
            // Nobody deals twice in a row, unless that is the rule.
            if (!g.rules.sameDealer) expect(g.dealer, nextSeat(dealer));
          case Phase.handOver:
            if (g.soloist >= 0) {
              singles++;
              expect(g.history.last.delta.abs(), g.rules.singlePoints);
              expect(g.tricks.every((t) => t.length == 3), isTrue);
              expect(g.hands[g.sittingOut].length, 8);
            } else {
              expect(g.trumpOpen, isTrue);
              final h = g.history.last;
              expect(h.made, h.delta > 0);
              if (h.closed) {
                closed++;
                expect(g.trick, isEmpty);
                expect(g.tricksDone, lessThan(7));
                expect(
                  {for (final hand in g.hands) hand.length}.single,
                  8 - g.tricksDone,
                );
              } else {
                expect(g.points[0] + g.points[1], g.maxBid);
                expect(g.playedMask, 0xFFFFFFFF);
              }
              if (g.pairSeat < 0) {
                expect(g.goal, g.bid);
              } else {
                pairs++;
                expect(
                  g.goal,
                  teamOf(g.pairSeat) == teamOf(g.bidder)
                      ? max(g.minBid, g.bid - 4)
                      : min(g.maxBid, g.bid + 4),
                );
              }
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
    expect(asked, greaterThan(0));
    expect(pairs, greaterThan(3));
    expect(closed, greaterThan(20));
    if (shard == 0) expect(misdeals, 0);
    if (shard > 0) expect(misdeals, greaterThan(20));
  });
}
