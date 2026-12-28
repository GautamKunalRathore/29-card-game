import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:twentynine/engine/ai.dart';
import 'package:twentynine/engine/game.dart';

/// Plays [hands] hands, team 0 at level [a] and team 1 at level [b].
({
  int made,
  int scored,
  int voided,
  int net,
  int bids,
  int slowest,
  int allPassed,
  int misdeals,
})
arena(Difficulty a, Difficulty b, int hands, int seed) {
  final r = Random(seed);
  final ais = [Ai(a, r), Ai(b, r)];
  var made = 0,
      scored = 0,
      voided = 0,
      net = 0,
      bids = 0,
      slowest = 0,
      allPassed = 0,
      misdeals = 0;
  var g = Game(random: r);
  while (scored < hands) {
    if (g.actor >= 0) {
      final w = Stopwatch()..start();
      ais[teamOf(g.actor)].act(g);
      slowest = max(slowest, w.elapsedMicroseconds);
      continue;
    }
    if (g.phase == Phase.voided) {
      // Cards thrown in before the bidding say nothing about the players.
      g.misdeal ? misdeals++ : voided++;
      if (g.voidReason == VoidReason.allPassed) allPassed++;
      g.nextHand();
      continue;
    }
    final h = g.history.last;
    scored++;
    bids += h.bid;
    if (h.made) made++;
    net += (teamOf(h.bidder) == 0) == h.made ? 1 : -1;
    g.phase == Phase.matchOver ? g = Game(random: r) : g.nextHand();
  }
  return (
    made: made,
    scored: scored,
    voided: voided,
    net: net,
    bids: bids,
    slowest: slowest,
    allPassed: allPassed,
    misdeals: misdeals,
  );
}

void compare(Difficulty a, Difficulty b, {required int floor}) {
  test('${a.name} against ${b.name}', () {
    final s = arena(a, b, 150, 11);
    printOnFailure('$s');
    // ignore: avoid_print
    print('${a.name} v ${b.name}: $s avgBid ${s.bids / s.scored}');
    expect(s.net, greaterThan(floor));
    expect(s.made / s.scored, inInclusiveRange(0.35, 0.8));
    expect(s.voided / (s.voided + s.scored), lessThan(0.25));
  });
}
