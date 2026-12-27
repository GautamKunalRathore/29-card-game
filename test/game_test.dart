import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:twentynine/engine/ai.dart';
import 'package:twentynine/engine/cards.dart';
import 'package:twentynine/engine/game.dart';

List<PlayingCard> cards(String s) =>
    s.split(' ').map(PlayingCard.parse).toList();
PlayingCard c(String s) => PlayingCard.parse(s);

Game fresh() => Game(dealer: 3, random: Random(1)); // seat 0 speaks first

/// Skips the auction: [bidder] bid 18 and hides either their seventh card
/// [indicator] or only the name of the suit [trump].
Game table(
  List<String> hands, {
  int bidder = 0,
  String? indicator,
  Suit? trump,
  int leader = 0,
  int goal = 18,
  Rules rules = const Rules(),
}) => Game(dealer: 3, random: Random(1), rules: rules)
  ..hands = [for (final h in hands) cards(h)]
  ..stock = []
  ..phase = Phase.playing
  ..bidder = bidder
  ..bid = goal
  ..goal = goal
  ..seventh = indicator != null
  ..indicator = indicator == null ? null : c(indicator)
  ..trump = indicator == null ? trump : c(indicator).suit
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

    test('choosing a suit hides no card, and defenders may double', () {
      final g = bought();
      g.chooseTrump(Suit.clubs);
      expect(g.hands[0].length, 4);
      expect((g.trump, g.indicator), (Suit.clubs, null));
      expect((g.phase, g.actor), (Phase.doubling, 1));
      g.answerDouble(false);
      expect(g.actor, 3);
      g.answerDouble(true);
      expect((g.stake, g.phase, g.actor), (2, Phase.redoubling, 0));
      g.answerRedouble(false);
      expect(g.actor, 2);
      g.answerRedouble(true);
      expect(g.stake, 4);
      expect(g.hands[0].length, 8);
      expect(g.trumpOpen, isFalse);
    });
    test('the seventh card is laid face down when the rest is dealt', () {
      final g = bought();
      final seventh = g.stock[2];
      g
        ..chooseSeventh()
        ..answerDouble(false);
      expect((g.trump, g.indicator), (null, null));
      g.answerDouble(false);
      expect(g.phase, Phase.single);
      expect((g.trump, g.indicator), (seventh.suit, seventh));
      expect(g.hands[0].length, 7);
      expect(g.hands[0], isNot(contains(seventh)));
      expect(g.owned(0).length, 8);
    });
    test('the seventh card can be switched off', () {
      final g = Game(
        dealer: 3,
        random: Random(1),
        rules: const Rules(seventh: false),
      )..placeBid(28);
      expect(g.chooseSeventh, throwsA(isA<IllegalMove>()));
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
        ..chooseTrump(g.hands[0].first.suit)
        ..answerDouble(false)
        ..answerDouble(false);
      expect((g.phase, g.voidReason), (Phase.voided, reason));
    }

    test('four jacks void the hand', () {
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

  group('suit chosen in secret', () {
    test('the bidder keeps every card and may play trumps unannounced', () {
      final g = table(['7H 7S', '8H 9C', 'JS 8D', 'QH AC'], trump: Suit.spades);
      expect(g.legalCards, [c('7H'), c('7S')]);
      g
        ..play(c('7H'))
        ..play(c('8H'))
        ..revealTrump();
      expect(g.shownIndicator, isNull);
      expect(g.hands[0], [c('7S')]);
      expect(g.legalCards, [c('JS')]);
      g
        ..play(c('JS'))
        ..play(c('QH'));
      expect(g.lastWinner, 2);
    });
    test('nobody asks for trump in eight rounds: the hand is cancelled', () {
      final g = table(['7H', '8H', '9H', 'QH'], trump: Suit.spades)
        ..tricksDone = 7
        ..points = [10, 14]
        ..play(c('7H'))
        ..play(c('8H'))
        ..play(c('9H'))
        ..play(c('QH'));
      expect((g.phase, g.voidReason), (Phase.voided, VoidReason.neverOpened));
      expect(g.scores, [0, 0]);
      expect(g.history, isEmpty);
    });
  });

  group('single', () {
    /// All eight cards dealt, first lead to come from seat 0.
    Game asked(List<String> hands) => table(hands, bidder: 1, indicator: '7S')
      ..phase = Phase.single
      ..actor = 1;

    // Seat 0 holds two Jacks and a weak card.
    const hands = ['JH JC 8D', 'AH 9C', '9H AC KC', '7H 10C 9D'];

    test('everyone is asked before the first lead, the leader last', () {
      final g = asked(hands);
      expect(g.legalCards, isEmpty);
      g
        ..answerSingle(false)
        ..answerSingle(false)
        ..answerSingle(false);
      expect((g.phase, g.actor), (Phase.single, 0));
      // Leading a card is the leader's way of saying no.
      g.play(c('8D'));
      expect((g.phase, g.soloist, g.actor), (Phase.playing, -1, 1));
      expect(g.indicator, c('7S'));
    });
    test('no trump, no doubles, partner sits out, caller leads', () {
      final g = asked(hands)
        ..stake = 4
        ..answerSingle(false)
        ..answerSingle(false)
        ..answerSingle(true);
      expect((g.soloist, g.sittingOut), (3, 1));
      expect((g.phase, g.actor, g.stake), (Phase.playing, 3, 1));
      expect((g.trump, g.indicator), (null, null));
      expect(g.hands[1], contains(c('7S')));
      g.play(c('9D'));
      expect(g.actor, 0);
      g.play(c('8D'));
      expect(g.actor, 2);
      expect(g.canReveal, isFalse);
      g.play(c('9H'));
      expect((g.lastWinner, g.tricksDone, g.actor), (3, 1, 3));
    });
    test('one lost trick ends it and costs three', () {
      final g = asked(hands)
        ..answerSingle(true) // Seat 1 plays alone, seat 3 sits out.
        ..play(c('AH'))
        ..play(c('9H'))
        ..play(c('JH'));
      expect((g.phase, g.scores[0], g.scores[1]), (Phase.handOver, 0, -3));
      final h = g.history.last;
      expect((h.single, h.bidder, h.points, h.made), (true, 1, 0, false));
    });
    test('winning all eight earns three', () {
      final g = asked(['JH', '7C', '8H', '7H'])
        ..scores = [3, 0]
        ..phase = Phase.playing
        ..soloist = 0
        ..actor = 0
        ..indicator = null
        ..tricks = [
          for (var i = 0; i < 7; i++) [Play(0, c('JC'), false)],
        ]
        ..tricksDone = 7
        ..play(c('JH'))
        ..play(c('7C'))
        ..play(c('7H'));
      expect((g.scores[0], g.phase, g.winner), (6, Phase.matchOver, 0));
    });
    test('a hand that cannot lose may not go single', () {
      bool weak(String hand) =>
          (fresh()..hands[0] = cards(hand)).hasWeakCard(0);
      expect(weak('JS 9S AS 10S KS QS 8S 7S'), isFalse);
      expect(weak('JS JH JC 9S 9H 9C AS AH'), isFalse);
      // Four from the top leave only four others, so the last one is safe.
      expect(weak('JS 9S AS 10S 7S JH 9H AH'), isFalse);
      expect(weak('JS JH JC 9S 9H 9C AS 7D'), isTrue);
      expect(weak('JS 9S AS 7S JH 9H AH 10H'), isTrue);
      final g = asked(['8D', 'JH', '9H', '7H'])..indicator = c('JS');
      expect(() => g.answerSingle(true), throwsA(isA<IllegalMove>()));
    });
    test('counts the tricks that are sure', () {
      int sure(String hand) => (fresh()..hands[0] = cards(hand)).sureTricks(0);
      expect(sure('JS 9S AS 10S 7S JH AH 7D'), 6);
      expect(sure('9S AS 10S KS QS 8S 7S 7D'), 0);
    });
    test('can be switched off', () {
      final g =
          Game(dealer: 3, random: Random(1), rules: const Rules(single: false))
            ..placeBid(28)
            ..chooseTrump(Suit.hearts)
            ..answerDouble(false)
            ..answerDouble(false);
      expect(g.phase, Phase.playing);
    });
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
      Rules rules = const Rules(),
    }) =>
        table(
            ['JS', '7S', '8S', '7C'],
            indicator: '9H',
            goal: goal,
            rules: rules,
          )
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
    test('taking less than half the bid can be made to cost double', () {
      const rules = Rules(halfPenalty: true);
      expect(lastTrick(before: 4, stake: 1, rules: rules).scores[0], -2);
      expect(lastTrick(before: 6, stake: 1, rules: rules).scores[0], -1);
      expect(lastTrick(before: 4, stake: 1).scores[0], -1);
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
      g.chooseTrump(g.hands[0].first.suit);
      expect(g.phase, isNot(Phase.doubling));
      expect(g.stake, 1);
    });
    test('high bids can start at two, and doubling then ends at four', () {
      Game bid(int amount) =>
          Game(dealer: 3, random: Random(1), rules: const Rules(highBids: true))
            ..placeBid(amount)
            ..pass()
            ..pass()
            ..pass()
            ..chooseTrump(Suit.hearts);
      expect(bid(20).stake, 1);
      final g = bid(21);
      expect(g.stake, 2);
      g.answerDouble(true);
      expect((g.stake, g.phase), (4, Phase.single));
    });
    test('last trick point makes 29, and matches save their rules', () {
      final r = Random(4);
      final g = Game(
        random: r,
        rules: const Rules(lastTrickPoint: true, single: false),
      );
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
    test('a card hidden in version 1.2 goes back before the deal', () {
      final g = fresh()
        ..placeBid(16)
        ..pass()
        ..pass()
        ..pass()
        ..chooseTrump(Suit.spades);
      final hidden = g.hands[0].first;
      final old = g.toJson()
        ..remove('seventh')
        ..remove('soloist')
        ..['trump'] = hidden.suit.name
        ..['indicator'] = hidden.id
        ..['hands'] = [
          [for (final x in g.hands[0].skip(1)) x.id],
          for (final h in g.hands.skip(1)) [for (final x in h) x.id],
        ];
      final back = Game.fromJson(old)
        ..answerDouble(false)
        ..answerDouble(false);
      expect((back.trump, back.indicator), (hidden.suit, null));
      expect(back.hands.map((h) => h.length), everyElement(8));
      expect({for (final h in back.hands) ...h}, hasLength(32));
    });
    test('a match saved by version 1.2 goes on with its hidden card', () {
      final g = table(['7H 7C', '8H 9C', '7D 8S', 'QH AC'], indicator: '7S');
      final old = g.toJson()
        ..remove('seventh')
        ..remove('soloist')
        ..['rules'] = [true, true, false, false]
        ..['history'] = [
          [
            1,
            0,
            16,
            16,
            20,
            1,
            [1, 0],
          ],
        ];
      final back = Game.fromJson(old);
      expect((back.seventh, back.indicator, back.soloist), (true, c('7S'), -1));
      expect((back.rules.seventh, back.rules.single), (true, true));
      expect((back.rules.highBids, back.rules.halfPenalty), (false, false));
      expect(back.history.single.single, isFalse);
      back
        ..play(c('7H'))
        ..play(c('8H'))
        ..revealTrump();
      expect(back.hands[0], contains(c('7S')));
    });
  });
}
