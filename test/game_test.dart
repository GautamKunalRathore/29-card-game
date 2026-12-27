import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:twentynine/engine/ai.dart';
import 'package:twentynine/engine/cards.dart';
import 'package:twentynine/engine/game.dart';

List<PlayingCard> cards(String s) =>
    s.split(' ').map(PlayingCard.parse).toList();
PlayingCard c(String s) => PlayingCard.parse(s);

Game fresh() => Game(dealer: 3, random: Random(1)); // seat 0 speaks first

/// Skips the auction: [bidder] bid 18 with a hidden [indicator].
Game table(
  List<String> hands, {
  int bidder = 0,
  required String indicator,
  int leader = 0,
  int goal = 18,
}) => fresh()
  ..hands = [for (final h in hands) cards(h)]
  ..stock = []
  ..phase = Phase.playing
  ..bidder = bidder
  ..bid = goal
  ..goal = goal
  ..indicator = c(indicator)
  ..trump = c(indicator).suit
  ..leader = leader
  ..actor = leader;

void main() {
  group('cards', () {
    test('32 cards worth 28 points, 7 in each suit', () {
      final deck = PlayingCard.deck;
      expect(deck.toSet().length, 32);
      expect(deck.fold(0, (s, x) => s + x.points), 28);
    });
    test('rank order is J 9 A 10 K Q 8 7', () {
      final suit = PlayingCard.deck.where((x) => x.suit == Suit.hearts).toList()
        ..sort(PlayingCard.compare);
      expect(suit.map((x) => x.rank).join(' '), 'J 9 A 10 K Q 8 7');
    });
  });

  group('auction', () {
    test('starts right of the dealer, four cards each, minimum 16', () {
      final g = fresh();
      expect(g.actor, 0);
      expect(g.hands.every((h) => h.length == 4), isTrue);
      expect(() => g.placeBid(15), throwsA(isA<IllegalMove>()));
      expect(() => g.placeBid(29), throwsA(isA<IllegalMove>()));
      g.placeBid(16);
      expect(g.actor, 1);
    });
    test('holder may match a raise, challenger must then go higher', () {
      final g = fresh()
        ..placeBid(16)
        ..placeBid(17);
      expect(g.actor, 0);
      expect(g.canMatch, isTrue);
      expect(g.lowestBid, isNull);
      g.matchBid();
      expect(g.actor, 1);
      expect(g.lowestBid, 18);
      g.pass();
      expect(g.actor, 2);
      g
        ..pass()
        ..pass();
      expect((g.bidder, g.goal, g.phase), (0, 17, Phase.chooseTrump));
    });
    test('challenger takes over when the holder passes', () {
      final g = fresh()
        ..placeBid(16)
        ..placeBid(17)
        ..pass();
      expect((g.holder, g.actor), (1, 2));
      g
        ..pass()
        ..placeBid(18)
        ..pass();
      expect((g.bidder, g.goal), (3, 18));
    });
    test('late opener, and all four passing voids the hand', () {
      final g = fresh()
        ..pass()
        ..pass()
        ..pass()
        ..placeBid(16);
      expect(g.bidder, 3);
      final v = fresh();
      for (var i = 0; i < 4; i++) {
        v.pass();
      }
      expect((v.phase, v.voidReason), (Phase.voided, VoidReason.allPassed));
      v.nextHand();
      expect((v.dealer, v.handNo, v.scores.join()), (0, 1, '00'));
    });
    test('a bid of 28 ends the auction, but the holder may match it', () {
      final open = fresh()..placeBid(28);
      expect(open.bidder, 0);
      final g = fresh()
        ..placeBid(16)
        ..placeBid(28);
      expect(g.canMatch, isTrue);
      g.matchBid();
      expect((g.bidder, g.goal), (0, 28));
    });
  });

  group('trump and stakes', () {
    Game bought() => fresh()
      ..placeBid(16)
      ..pass()
      ..pass()
      ..pass();

    test('indicator leaves the hand and defenders are asked to double', () {
      final g = bought();
      final card = g.hands[0].first;
      g.chooseTrump(card);
      expect(g.hands[0], isNot(contains(card)));
      expect(g.trump, card.suit);
      expect((g.phase, g.actor), (Phase.doubling, 1));
      g.answerDouble(false);
      expect(g.actor, 3);
      g.answerDouble(true);
      expect((g.stake, g.phase, g.actor), (2, Phase.redoubling, 0));
      g.answerRedouble(false);
      expect(g.actor, 2);
      g.answerRedouble(true);
      expect(g.stake, 4);
      expect(g.owned(0).length, 8);
    });

    void dealtVoid(String four, List<String> stock, VoidReason reason) {
      final g = bought();
      g.hands[0] = cards(four);
      final rest = [
        for (final x in PlayingCard.deck)
          if (!g.hands[0].contains(x)) x,
      ];
      // Defenders get no spades; seats 0 and 2 share the rest.
      final spades = rest.where((x) => x.suit == Suit.spades).toList();
      final other = rest.where((x) => x.suit != Suit.spades).toList();
      if (reason == VoidReason.fourJacks) {
        g.hands[1] = rest.sublist(0, 4);
        g.hands[2] = rest.sublist(4, 8);
        g.hands[3] = rest.sublist(8, 12);
        g.stock = rest.sublist(12);
      } else {
        g.hands[1] = other.sublist(0, 4);
        g.hands[3] = other.sublist(4, 8);
        g.hands[2] = [...spades.take(4)];
        final left = [...spades.skip(4), ...other.skip(16)];
        g.stock = [
          ...left.sublist(0, 4),
          ...other.sublist(8, 12),
          ...left.sublist(4, 8),
          ...other.sublist(12, 16),
        ];
      }
      g
        ..chooseTrump(g.hands[0].first)
        ..answerDouble(false)
        ..answerDouble(false);
      expect((g.phase, g.voidReason), (Phase.voided, reason));
    }

    test('four jacks void the hand, counting the hidden card', () {
      dealtVoid('JS JH JC JD', [], VoidReason.fourJacks);
    });
    test('defenders without trumps void the hand', () {
      dealtVoid('7S 8S QS KS', [], VoidReason.noTrumps);
    });
  });

  group('play', () {
    test('must follow suit', () {
      final g = table(['7H 7C', 'JH 9C', '9S 8S', 'AH AC'], indicator: '7S')
        ..play(c('7H'));
      expect(g.legalCards, [c('JH')]);
      expect(g.canReveal, isFalse);
      expect(() => g.play(c('9C')), throwsA(isA<IllegalMove>()));
    });
    test('hidden trump has no power; opening it is optional', () {
      final g = table(['7H 7C', '8H 9C', 'JS 8S', 'QH AC'], indicator: '7S')
        ..play(c('7H'))
        ..play(c('8H'));
      expect(g.canReveal, isTrue);
      g
        ..play(c('JS'))
        ..play(c('QH'));
      expect(g.lastWinner, 3);
    });
    test('whoever opens trump must play one if able', () {
      final g = table(['7H 7C', '8H 9C', '7D 8S', 'QH AC'], indicator: '7S')
        ..play(c('7H'))
        ..play(c('8H'))
        ..revealTrump();
      expect(g.legalCards, [c('8S')]);
      expect(g.hands[0], contains(c('7S')));
      g
        ..play(c('8S'))
        ..play(c('QH'));
      expect(g.lastWinner, 2);
    });
    test('opener without a trump may play anything', () {
      final g = table(['7H 7C', '8H 9C', '7D 8D', 'QH AC'], indicator: '7S')
        ..play(c('7H'))
        ..play(c('8H'))
        ..revealTrump();
      expect(g.legalCards.length, 2);
    });
    test('trumps thrown before the reveal are not upgraded', () {
      final g = table(['7H 7C', 'JS 9C', '8S 8D', 'QH AC'], indicator: '7S')
        ..play(c('7H'))
        ..play(c('JS'))
        ..revealTrump()
        ..play(c('8S'))
        ..play(c('QH'));
      expect(g.lastWinner, 2);
    });
    test('trump opened while trump suit is led: highest card wins', () {
      final g =
          table(
              ['7D 7C', 'JS 9C', '8D 8C', '9D AC'],
              indicator: '7S',
              leader: 1,
            )
            ..play(c('JS'))
            ..play(c('8D'))
            ..play(c('9D'));
      expect(g.canReveal, isTrue);
      g.revealTrump();
      expect(g.legalCards, [c('7S')]);
      g.play(c('7S'));
      expect(g.lastWinner, 1);
    });
    test(
      'bidder cannot use the hidden card, which opens on the last trick',
      () {
        final g = table(['7H', '8H 9C', '7D 8D', 'QH AC'], indicator: '7S');
        expect(g.legalCards, [c('7H')]);
        g.play(c('7H'));
        expect(g.trumpOpen, isFalse);
        g
          ..play(c('8H'))
          ..play(c('7D'))
          ..play(c('QH'))
          ..play(c('AC'));
        expect(g.trumpOpen, isTrue);
        expect(g.hands[0], [c('7S')]);
      },
    );
  });

  group('pair', () {
    Game run(int bidder, int goal, {String mine = '9S KS QS'}) {
      // Seat 0 wins the first trick with trump already open.
      return table(
          [mine, '7S 7C 7D', '8S 8C 8D', '7H 8H QC'],
          bidder: bidder,
          indicator: '7S',
          goal: goal,
        )
        ..trumpOpen = true
        ..indicator = null
        ..play(c('9S'))
        ..play(c('7S'))
        ..play(c('8S'))
        ..play(c('7H'));
    }

    test('bidding side needs four fewer, never under 16', () {
      expect(run(0, 20).goal, 16);
      expect(run(2, 18).goal, 16);
      expect(run(0, 16).pairSeat, -1);
      expect(run(0, 22).pairSeat, 0);
    });
    test('defending side adds four, never over 28', () {
      expect(run(1, 18).goal, 22);
      expect(run(3, 26).goal, 28);
    });
    test('needs both cards in the same hand', () {
      expect(run(0, 20, mine: '9S KS QH').goal, 20);
    });
  });

  group('scoring', () {
    Game lastTrick({
      required int before,
      required int stake,
      int goal = 18,
      int score = 0,
    }) => table(['JS', '7S', '8S', '7C'], indicator: '9H', goal: goal)
      ..trumpOpen = true
      ..indicator = null
      ..tricksDone = 7
      ..stake = stake
      ..scores = [score, 0]
      ..points = [before, 25 - before]
      ..play(c('JS'))
      ..play(c('7S'))
      ..play(c('8S'))
      ..play(c('7C'));

    test('reaching the goal exactly wins the stake', () {
      final g = lastTrick(before: 15, stake: 2);
      expect((g.scores[0], g.history.last.made), (2, true));
    });
    test('one short loses the stake; defenders never score', () {
      final g = lastTrick(before: 14, stake: 4);
      expect(g.scores, [-4, 0]);
      expect(g.phase, Phase.handOver);
    });
    test('match ends at plus or minus target', () {
      final won = lastTrick(before: 20, stake: 1, score: 5);
      expect((won.phase, won.winner), (Phase.matchOver, 0));
      final lost = lastTrick(before: 0, stake: 4, score: -3);
      expect((lost.scores[0], lost.winner), (-6, 1));
    });
  });

  group('house rules', () {
    test('dealer can be made to bid 16', () {
      final g = Game(
        dealer: 3,
        random: Random(1),
        rules: const Rules(dealerMustBid: true),
      );
      for (var i = 0; i < 4; i++) {
        g.pass();
      }
      expect((g.phase, g.bidder, g.goal), (Phase.chooseTrump, 3, 16));
    });
    test('doubling can be switched off', () {
      final g =
          Game(
              dealer: 3,
              random: Random(1),
              rules: const Rules(doubling: false),
            )
            ..placeBid(16)
            ..pass()
            ..pass()
            ..pass();
      g.chooseTrump(g.hands[0].first);
      expect(g.phase, isNot(Phase.doubling));
      expect(g.stake, 1);
    });
    test('last trick point makes 29, and matches save their rules', () {
      final r = Random(4);
      final g = Game(random: r, rules: const Rules(lastTrickPoint: true));
      expect(g.maxBid, 29);
      while (g.phase != Phase.handOver) {
        if (g.phase == Phase.voided) {
          g.nextHand();
        } else {
          Ai(Difficulty.easy, r).act(g);
        }
      }
      expect(g.points[0] + g.points[1], 29);
      expect(g.tricks.length, 8);
      final back = Game.fromJson(g.toJson());
      expect((back.maxBid, back.tricks.length), (29, 8));
    });
    test('a match saved by version 1.0 still opens', () {
      final old = fresh().toJson()
        ..remove('rules')
        ..remove('tricks');
      expect(Game.fromJson(old).maxBid, 28);
    });
  });
}
