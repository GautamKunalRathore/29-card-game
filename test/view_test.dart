import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:twentynine/engine/ai.dart';
import 'package:twentynine/engine/cards.dart';
import 'package:twentynine/engine/game.dart';
import 'package:twentynine/engine/move.dart';

import 'dice.dart';

/// Every rule that can change what is secret, switched on.
const _rules = Rules(lastTrickPoint: true, highBids: true, trumpWaits: true);

/// Plays [hands] hands by itself and calls [look] before every move.
void _play(int seed, int hands, void Function(Game g, Move next) look) {
  final r = Random(seed);
  final ai = Ai(Difficulty.easy, r);
  // Every other match goes by whatever rules come up.
  var odd = false;
  Game match() =>
      Game(random: r, rules: (odd = !odd) ? _rules : randomRules(r));
  var g = match();
  while (hands > 0) {
    if (g.actor < 0) {
      if (!g.misdeal) hands--;
      g.phase == Phase.matchOver ? g = match() : g.nextHand();
      continue;
    }
    var move = ai.decide(g);
    // The computer plays single far too rarely to be tested by waiting.
    if (g.phase == Phase.single &&
        r.nextInt(12) == 0 &&
        g.hasWeakCard(g.actor)) {
      move = const Move.single(yes: true);
    }
    look(g, move);
    move.apply(g);
  }
}

String _seen(Game g, int seat) => jsonEncode(g.view(seat).toJson());

void main() {
  test('a view does not depend on anything its player cannot see', () {
    var checked = 0;
    _play(3, 40, (g, _) {
      for (var seat = 0; seat < 4; seat++) {
        // The same table with every card this player cannot see dealt anew,
        // and another secret trump.
        final other = Ai(Difficulty.easy, Random(checked)).imagine(g, seat)
          ..history = List.of(g.history);
        if (g.trumpChosen &&
            !g.trumpOpen &&
            g.bidder != seat &&
            g.indicator == null &&
            !(g.seventh && g.stock.isNotEmpty)) {
          other.trump = Suit.values[checked % 4];
        }
        expect(_seen(other, seat), _seen(g, seat));
        checked++;
      }
    });
    expect(checked, greaterThan(4000));
  });

  test('a view is the same table, seen from the other side', () {
    var closings = 0;
    _play(8, 25, (g, move) {
      final me = g.actor, v = g.view(me);
      expect((v.actor, v.phase, v.bid, v.goal), (0, g.phase, g.bid, g.goal));
      expect(v.dealer, (g.dealer - me) % 4);
      expect(v.points, [g.points[teamOf(me)], g.points[1 - teamOf(me)]]);
      expect(v.scores, [g.scores[teamOf(me)], g.scores[1 - teamOf(me)]]);
      expect(v.hands[0], g.hands[me]);
      expect(
        v.hands.skip(1).expand((h) => h),
        everyElement(PlayingCard.hidden),
      );
      // Everything a player may do, they may do on their own screen.
      expect(v.legalCards, g.legalCards);
      expect(
        (v.canMatch, v.lowestBid, v.canReveal, v.pairSeat < 0, v.mustTrump),
        (g.canMatch, g.lowestBid, g.canReveal, g.pairSeat < 0, g.mustTrump),
      );
      expect(v.worthSingle(0), g.worthSingle(me));
      expect(
        (v.trumpChosen, v.trump, v.indicator != null),
        (
          g.trumpChosen,
          g.trumpOpen || g.bidder == me ? g.trump : null,
          g.indicator != null,
        ),
      );
      Object? end(Closing? c) =>
          c == null ? null : (c.points, c.delta, c.waives, c.rest);
      expect(end(v.closing), end(g.closing));
      if (g.closing != null) closings++;
      if (g.bidder >= 0) expect((v.bidder + me) % 4, g.bidder);
      // It survives the trip to another phone.
      expect(jsonEncode(Game.fromJson(v.toJson()).toJson()), _seen(g, me));
    });
    expect(closings, greaterThan(20));
  });

  test('hints work on a view, and give a move the real table accepts', () {
    var checked = 0;
    _play(5, 6, (g, _) {
      final seat = g.actor;
      final advice = Ai(Difficulty.medium, Random(1)).decide(g.view(seat));
      advice.apply(g.copy(Random(1)));
      checked++;
    });
    expect(checked, greaterThan(150));
  });

  test('moves can be sent, and nonsense is refused', () {
    _play(2, 10, (g, move) {
      expect(Move.fromJson(jsonDecode(jsonEncode(move.toJson()))), move);
    });
    for (final bad in [
      null,
      'pass',
      [],
      [0],
      [0, 16, 3],
      [99, 0],
      [-1, 0],
      [Act.play.index, 32],
      [Act.play.index, -1],
      [Act.trump.index, 4],
      [Act.bid.index, 1.5],
      ['0', 0],
    ]) {
      expect(() => Move.fromJson(bad), throwsFormatException, reason: '$bad');
    }
  });

  test('a move that is not allowed changes nothing', () {
    var refused = 0;
    _play(6, 8, (g, _) {
      final before = jsonEncode(g.toJson());
      for (final act in Act.values) {
        for (final value in [0, 1, 3, 15, 16, 29, 31]) {
          final Move move;
          try {
            move = Move.fromJson([act.index, value]);
          } on FormatException {
            continue;
          }
          final copy = g.copy(Random(1))..history = List.of(g.history);
          try {
            move.apply(copy);
          } on IllegalMove {
            refused++;
            expect(jsonEncode(copy.toJson()), before, reason: '$move');
          }
        }
      }
    });
    expect(refused, greaterThan(1000));
  });
}
