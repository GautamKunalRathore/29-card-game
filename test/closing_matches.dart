import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:twentynine/engine/ai.dart';
import 'package:twentynine/engine/game.dart';

import 'dice.dart';

/// Whenever a player may close, every way the cards could lie and be played
/// must end with the very result that closing promises.
void closingMatches({required bool anyRules}) {
  test('closing never promises too much (${anyRules ? 'any' : 'usual'} rules)', () {
    final r = Random(7);
    final easy = Ai(Difficulty.easy, r);
    var offers = 0, waived = 0, doubled = 0, rest = 0, lost = 0, hands = 0;
    var offered = false, handsWith = 0, saved = 0;

    /// Plays on at random from what the player to act can see.
    int playOut(Game g, Closing end) {
      final me = g.actor, sim = easy.imagine(g, me);
      while (sim.phase == Phase.playing) {
        if (sim.canReveal && r.nextBool()) sim.revealTrump();
        final legal = sim.legalCards;
        sim.play(legal[r.nextInt(legal.length)]);
      }
      return sim.history.last.delta;
    }

    for (var match = 0; match < 18; match++) {
      final rules = anyRules ? randomRules(r) : const Rules();
      final g = Game(random: r, rules: rules);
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
        if (g.phase == Phase.playing && r.nextInt(3) > 0) {
          randomMove(g, r).apply(g);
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
