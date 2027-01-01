import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:twentynine/engine/ai.dart';
import 'package:twentynine/engine/cards.dart';
import 'package:twentynine/engine/game.dart';

List<PlayingCard> cards(String s) =>
    s.split(' ').map(PlayingCard.parse).toList();
PlayingCard c(String s) => PlayingCard.parse(s);

/// Seat 0 speaks first.
Game fresh() => Game(dealer: 3, random: Random(1));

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
      expect(() => g.placeBid(30), throwsA(isA<IllegalMove>()));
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
    test('a bid of 29 ends the auction, but the holder may match it', () {
      final open = fresh()..placeBid(29);
      expect(open.bidder, 0);
      final g = fresh()
        ..placeBid(16)
        ..placeBid(29);
      expect(g.canMatch, isTrue);
      g.matchBid();
      expect((g.bidder, g.goal), (0, 29));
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
    test('trump nobody asked for opens before the last round', () {
      for (final hidden in [true, false]) {
        final g = table(
          [hidden ? '7H' : '7H 7S', '8H KC', '9H QC', 'QH AC'],
          indicator: hidden ? '7S' : null,
          trump: Suit.spades,
        )..tricksDone = 6;
        for (final code in ['7H', '8H', '9H']) {
          g.play(c(code));
        }
        expect(g.trumpOpen, isFalse);
        g.play(c('QH'));
        expect((g.tricksDone, g.trumpOpen, g.actor), (7, true, 2));
        expect(g.hands[0], [c('7S')]);
        for (final code in ['QC', 'AC', '7S', 'KC']) {
          g.play(c(code));
        }
        expect(g.lastWinner, 0);
        expect(g.history, hasLength(1), reason: 'this hand counts');
      }
    });
    test('nobody asks for trump in eight rounds: the hand is cancelled', () {
      final g =
          table(
              ['7H', '8H', '9H', 'QH'],
              trump: Suit.spades,
              rules: const Rules(lastOpens: false),
            )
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
            ..placeBid(29)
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

    int shown(int bidder, int goal) => (run(bidder, goal)..showPair()).goal;

    test('bidding side needs four fewer, never under 16', () {
      expect(shown(0, 21), 17);
      expect(shown(0, 20), 16);
      expect(shown(2, 18), 16);
      expect(run(0, 16).canShowPair, isFalse, reason: 'it changes nothing');
      expect((run(0, 22)..showPair()).pairSeat, 0);
    });
    test('defending side adds four, never over 29', () {
      expect(shown(1, 18), 22);
      expect(shown(3, 26), 29);
    });
    test('is only shown when its holder decides, and only once', () {
      final g = run(0, 20);
      expect((g.goal, g.pairSeat, g.canShowPair), (20, -1, true));
      g.showPair();
      expect((g.goal, g.canShowPair, g.actor), (16, false, 0));
      expect(g.showPair, throwsA(isA<IllegalMove>()));
    });
    test('needs both cards in the same hand', () {
      expect(run(0, 20, mine: '9S KS QH').canShowPair, isFalse);
    });
    test('needs a round won by that side since trump was opened', () {
      // Left opens trump in the first round and Partner has already won it
      // with the Jack, so the round counts. Before that, nothing does.
      final g = table(
        ['8H KS QS', '7H 7C 7D', 'JH 8C 8D', '9C 10C AC'],
        trump: Suit.spades,
        goal: 20,
      );
      expect(g.canShowPair, isFalse);
      g
        ..play(c('8H'))
        ..play(c('7H'))
        ..play(c('JH'))
        ..revealTrump()
        ..play(c('9C'));
      expect((g.lastWinner, g.canShowPair), (2, false));
      g
        ..play(c('8C'))
        ..play(c('10C'));
      expect((g.actor, g.canShowPair), (0, true));

      // The other side wins it: no pair for you.
      final lost = table(
        ['8H KS QS', '7H 7C 7D', '9H 8C 8D', 'JH 10C AC'],
        trump: Suit.spades,
        goal: 20,
      )..trumpOpen = true;
      lost
        ..play(c('8H'))
        ..play(c('7H'))
        ..play(c('9H'))
        ..play(c('JH'))
        ..play(c('10C'));
      expect((lost.actor, lost.canShowPair), (0, false));
    });
    test('is shown by itself when one of the two is played', () {
      final g = run(0, 20)..play(c('KS'));
      expect((g.goal, g.pairSeat), (16, 0));
      expect((run(0, 20, mine: '9S KS QS 7D')..play(c('7D'))).goal, 20);
    });
    test('can be switched off', () {
      final g = run(0, 20);
      final off = Game.fromJson(
        g.toJson()..['rules'] = const Rules(pair: false).toJson(),
      );
      expect((g.canShowPair, off.canShowPair), (true, false));
    });
  });

  group('minimum points', () {
    /// The first deal in which [wanted] is true.
    Game deal(bool Function(Game) wanted, {Rules rules = const Rules()}) {
      for (var seed = 0; ; seed++) {
        final g = Game(dealer: 1, random: Random(seed), rules: rules);
        if (wanted(g)) return g;
      }
    }

    bool empty(List<PlayingCard> hand) => hand.every((x) => x.points == 0);
    const four = Rules(minPoints: MinPoints.firstFour);
    const eight = Rules();
    const off = Rules(minPoints: MinPoints.off);

    test(
      'four cards without a point are thrown in, and the next player deals',
      () {
        final g = deal((g) => g.hands.any(empty), rules: four);
        expect((g.phase, g.voidReason), (Phase.voided, VoidReason.noPoints));
        expect(
          (g.misdeal, g.actor, empty(g.hands[g.voidSeat])),
          (true, -1, true),
        );
        g.nextHand();
        expect((g.dealer, g.handNo, g.scores.join()), (2, 1, '00'));
      },
    );
    test('nobody starts the bidding without a point', () {
      for (var seed = 0; seed < 300; seed++) {
        final g = Game(random: Random(seed), rules: four);
        while (g.misdeal) {
          g.nextHand();
        }
        expect(g.phase, Phase.bidding);
        expect(g.hands.any(empty), isFalse);
      }
    });

    /// Seat 2 bids 16 and leaves trump to the seventh card, or not.
    Game finish(Game g, {bool seventh = true}) {
      g
        ..placeBid(16)
        ..pass()
        ..pass()
        ..pass();
      seventh ? g.chooseSeventh() : g.chooseTrump(Suit.spades);
      return g
        ..answerDouble(false)
        ..answerDouble(false);
    }

    /// Four cards with a point each, then [last] for the bidder and [other]
    /// for the next player.
    Game set(String last, String other, Rules rules) {
      final hands = [
        'JS 7S 8S 7H',
        'JH 8H QH 7C',
        'JC 8C QC 7D',
        '9D 8D QD KD',
      ];
      final used = {
        for (final h in hands) ...cards(h),
        ...cards('$last $other'),
      };
      final rest = [
        for (final x in PlayingCard.deck)
          if (!used.contains(x)) x,
      ];
      return Game(dealer: 1, random: Random(1), rules: off)
        ..hands = [
          cards(hands[0]),
          cards(hands[1]),
          cards(hands[2]),
          cards(hands[3]),
        ]
        ..stock = [
          ...rest.sublist(0, 4),
          ...rest.sublist(4, 8),
          ...cards(last),
          ...cards(other),
        ];
    }

    test('the bidder needs a point of the suit their 7th card made trump', () {
      Game with_(String last, Rules rules) {
        final g = set(last, 'AD KC QS KH', rules);
        return finish(Game.fromJson(g.toJson()..['rules'] = rules.toJson()));
      }

      // Seat 2 holds the Jack of clubs but no point in spades.
      final none = with_('AH 10H KS 10D', eight);
      expect((none.voidReason, none.voidSeat), (VoidReason.noTrumpPoint, 2));
      none.nextHand();
      expect(none.dealer, 2, reason: 'the bidding is over, so the deal passes');
      // The seventh card counts itself, and so does any other of that suit.
      expect(with_('AH 10H 9S 10D', eight).phase, Phase.single);
      expect(with_('AH 10S KS 10D', eight).phase, Phase.single);
      expect(with_('AH 10H 9C 10D', eight).phase, Phase.single);
      final free = eight.copyWith(seventhPoint: SeventhPoint.off);
      expect(with_('AH 10H KS 10D', free).phase, Phase.single);
    });
    test('with all eight cards, one player may still have nothing', () {
      final g = Game.fromJson(
        set('AH 10H 9S 10D', 'AD KC QS KH', off).toJson()
          ..['rules'] = eight.toJson(),
      );
      g.hands[3] = cards('7S 8D QD KD');
      g.stock[15] = c('8S');
      g.stock[12] = c('QS');
      g.stock[14] = c('8C');
      finish(g, seventh: false);
      expect(
        (g.voidReason, g.voidSeat, g.misdeal),
        (VoidReason.noPoints, 3, false),
      );
    });
    test('can be switched off', () {
      final g = deal((g) => g.hands.any(empty), rules: off);
      expect(g.phase, Phase.bidding);
      // By default nobody looks before all eight cards are dealt.
      expect(deal((g) => g.hands.any(empty)).phase, Phase.bidding);
    });
    test('a match from version 1.3 goes on, with the new rule', () {
      final g = deal((g) => g.phase == Phase.bidding);
      final old = g.toJson()
        ..remove('voidSeat')
        ..['rules'] = [true, true, false, false, true, true, false, false];
      final back = Game.fromJson(old);
      expect((back.rules.minPoints, back.voidSeat), (MinPoints.firstFour, -1));
      expect(back.rules.trumpWaits, isFalse);
    });
  });

  group('trump has to wait', () {
    const rules = Rules(trumpWaits: true);
    test('the bidder leads something else until trump is open', () {
      final g = table(
        ['7H 7S', '8H 9C', 'JS 8D', 'QH AC'],
        trump: Suit.spades,
        rules: rules,
      );
      expect(g.legalCards, [c('7H')]);
      expect(g.leadingSecretTrump, isTrue);
      g.trumpOpen = true;
      expect(g.legalCards.length, 2);
    });
    test('unless they hold nothing else, and others may always', () {
      final only = table(
        ['8S 7S', '8H 9C', 'JS 8D', 'QH AC'],
        trump: Suit.spades,
        rules: rules,
      );
      expect(only.legalCards.length, 2);
      final other = table(
        ['7H 7S', '8H 9C', 'JS 8D', 'QH AC'],
        trump: Suit.spades,
        bidder: 1,
        rules: rules,
      );
      expect(other.legalCards.length, 2);
    });
  });

  group('scoring', () {
    /// The defenders have won some trick before, unless [all].
    Game lastTrick({
      bool all = false,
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
          ..tricks = [
            [
              Play(all ? 2 : 3, c('JD'), false),
              for (final s in [0, 1, all ? 3 : 2]) Play(s, c('7D'), false),
            ],
          ]
          ..play(c('JS'))
          ..play(c('7S'))
          ..play(c('8S'))
          ..play(c('7C'));

    test('reaching the goal exactly wins the stake', () {
      // The Jack is worth 3, and the last trick 1.
      final g = lastTrick(before: 14, stake: 2);
      expect((g.scores[0], g.history.last.made), (2, true));
      expect(g.history.last.points, 18);
    });
    test('one short loses the stake; defenders never score', () {
      final g = lastTrick(before: 13, stake: 4);
      expect(g.scores, [-4, 0]);
      expect(g.phase, Phase.handOver);
    });
    test('match ends at plus or minus target', () {
      final won = lastTrick(before: 20, stake: 1, score: 5);
      expect((won.phase, won.winner), (Phase.matchOver, 0));
      final lost = lastTrick(before: 0, stake: 4, score: -3);
      expect((lost.scores[0], lost.winner), (-6, 1));
    });
    test('taking less than half the bid costs double', () {
      final bad = lastTrick(before: 4, stake: 1);
      expect((bad.scores[0], bad.history.last.heavy), (-2, true));
      expect(lastTrick(before: 4, stake: 2).scores[0], -4);
      // Exactly half of 18 is enough.
      final half = lastTrick(before: 5, stake: 1);
      expect((half.scores[0], half.history.last.heavy), (-1, false));
      const off = Rules(halfPenalty: false);
      expect(lastTrick(before: 4, stake: 1, rules: off).scores[0], -1);
    });
    test('taking all eight tricks wins double, but not for defenders', () {
      final g = lastTrick(before: 25, stake: 1, all: true);
      expect((g.scores[0], g.history.last.swept), (2, true));
      expect(lastTrick(before: 25, stake: 2, all: true).scores[0], 4);
      expect(lastTrick(before: 25, stake: 1).scores[0], 1);
      const off = Rules(sweep: false);
      expect(
        lastTrick(before: 25, stake: 1, all: true, rules: off).scores[0],
        1,
      );
    });
    test('results keep what they were worth when saved', () {
      final h = lastTrick(before: 4, stake: 2).history.last;
      final back = HandResult.fromJson(h.toJson());
      expect((back.heavy, back.swept, back.closed), (true, false, false));
      // Version 1.4 did not save the stake.
      final old = HandResult.fromJson(h.toJson().sublist(0, 8));
      expect((old.heavy, old.delta), (false, -4));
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
      final g = Game(random: r, rules: const Rules(single: false));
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
    test('a match saved by version 1.4 goes on with its own rules', () {
      final old = fresh().toJson()
        ..['rules'] = [
          true, true, false, false, true, true, false, false, 1, false, //
        ];
      final r = Game.fromJson(old).rules;
      expect(
        (r.lastTrickPoint, r.halfPenalty, r.sweep, r.minPoints),
        (false, false, false, MinPoints.firstFour),
      );
      expect(
        Rules.fromJson(const Rules().toJson()).toJson(),
        const Rules().toJson(),
      );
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
