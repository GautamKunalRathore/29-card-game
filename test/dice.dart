import 'dart:math';

import 'package:twentynine/engine/cards.dart';
import 'package:twentynine/engine/game.dart';
import 'package:twentynine/engine/move.dart';

/// House rules set by throwing dice, to find mixes that do not work together.
Rules randomRules(Random r) {
  T any<T>(List<T> l) => l[r.nextInt(l.length)];
  return Rules(
    pair: r.nextInt(4) > 0,
    doubling: r.nextInt(4) > 0,
    dealerMustBid: r.nextBool(),
    lastTrickPoint: r.nextBool(),
    seventh: r.nextInt(4) > 0,
    single: r.nextInt(4) > 0,
    highBids: r.nextBool(),
    halfPenalty: r.nextInt(4) > 0,
    minPoints: any(MinPoints.values),
    trumpWaits: r.nextBool(),
    sweep: r.nextInt(4) > 0,
    minBid: any(const [15, 16, 17]),
    oneTurn: r.nextBool(),
    sameDealer: r.nextBool(),
    fourJacks: r.nextBool(),
    needTrumps: r.nextBool(),
    clockwise: r.nextBool(),
    seventhPoint: any(SeventhPoint.values),
    openerTrumps: r.nextBool(),
    singlePoints: any(const [3, 6, 8]),
    halfOfGoal: r.nextBool(),
    oneMore: r.nextBool(),
    lastOpens: r.nextBool(),
  );
}

/// Some legal move, without thinking. Over a hundred times faster than asking
/// a computer player, and it leads to stranger hands.
Move randomMove(Game g, Random r) {
  switch (g.phase) {
    case Phase.bidding:
      final low = g.lowestBid;
      if (g.canMatch && r.nextBool()) return const Move.match();
      return low != null && low < 23 && r.nextInt(3) == 0
          ? Move.bid(low)
          : const Move.pass();
    case Phase.chooseTrump:
      return g.rules.seventh && r.nextInt(3) == 0
          ? const Move.seventh()
          : Move.trump(Suit.values[r.nextInt(4)]);
    case Phase.doubling:
      return Move.double_(yes: r.nextInt(5) == 0);
    case Phase.redoubling:
      return Move.redouble(yes: r.nextInt(3) == 0);
    case Phase.single:
      return Move.single(yes: g.hasWeakCard(g.actor) && r.nextInt(12) == 0);
    case Phase.playing:
      if (g.canReveal && r.nextBool()) return const Move.open();
      if (g.canShowPair && r.nextBool()) return const Move.pair();
      final legal = g.legalCards;
      return Move.play(legal[r.nextInt(legal.length)]);
    case Phase.voided || Phase.handOver || Phase.matchOver:
      throw StateError('Nobody has to act');
  }
}
