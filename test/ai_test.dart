import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:twentynine/engine/ai.dart';
import 'package:twentynine/engine/game.dart';

void main() {
  test('computer never uses cards it cannot see', () {
    final r = Random(5);
    var checked = 0;
    final driver = Ai(Difficulty.medium, r);
    var g = Game(random: r);
    while (checked < 60) {
      if (g.actor < 0) {
        g.phase == Phase.matchOver ? g = Game(random: r) : g.nextHand();
        continue;
      }
      if (g.phase == Phase.playing) {
        // Same public view, different hidden cards: same decision.
        final me = g.actor;
        final other = Ai(Difficulty.medium, Random(99)).imagine(g, me);
        if (g.indicator == null || me == g.bidder || other.trump != g.trump) {
          final x = g.copy(Random(0)), y = other;
          Ai(Difficulty.medium, Random(7)).act(x);
          Ai(Difficulty.medium, Random(7)).act(y);
          expect(
            (x.playedMask, x.trumpOpen, x.trick.length),
            (y.playedMask, y.trumpOpen, y.trick.length),
          );
          checked++;
        }
      }
      driver.act(g);
    }
  });
}
