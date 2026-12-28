import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:twentynine/engine/ai.dart';
import 'package:twentynine/engine/cards.dart';
import 'package:twentynine/engine/game.dart';
import 'package:twentynine/engine/move.dart';

import 'dice.dart';

List<PlayingCard> _cards(String s) => [
  for (final code in s.split(' ')) PlayingCard.parse(code),
];
Game _fresh(Rules rules) => Game(dealer: 3, random: Random(1), rules: rules);

/// Every rule that is not the same everywhere, set to something else.
void main() {
  test('rules survive being saved, in every mix', () {
    final r = Random(1);
    for (var i = 0; i < 300; i++) {
      final rules = randomRules(r);
      expect(Rules.fromJson(rules.toJson()), rules);
    }
    expect(const Rules().copyWith(minBid: 15), const Rules(minBid: 15));
    expect(const Rules().copyWith(minBid: 15), isNot(const Rules()));
  });

  test('presets differ from each other and are recognised', () {
    expect({for (final p in RulePreset.values) p.rules.hashCode}, hasLength(5));
    for (final p in RulePreset.values) {
      expect(p.rules.preset, p);
      expect(Rules.fromJson(p.rules.toJson()).preset, p);
    }
    expect(const Rules(trumpWaits: true).preset, isNull);
  });

  test('a match of version 1.5 goes on as it was', () {
    final now = const Rules(singlePoints: 6, minBid: 15).toJson();
    final old = Rules.fromJson(now.sublist(0, 11));
    expect(old, const Rules());
    // One switch stood for both checks of points.
    final off = const Rules(minPoints: MinPoints.off).toJson().sublist(0, 11);
    expect(Rules.fromJson(off).seventhPoint, SeventhPoint.off);
  });

  test('the lowest bid also limits what a pair can do', () {
    for (final low in [15, 16, 17]) {
      final g = _fresh(Rules(minBid: low));
      expect(g.lowestBid, low);
      expect(() => g.placeBid(low - 1), throwsA(isA<IllegalMove>()));
      g
        ..placeBid(low + 2)
        ..pass()
        ..pass()
        ..pass();
      expect(g.goalWithPair(teamOf(g.bidder)), low);
    }
    final dealer = _fresh(const Rules(minBid: 15, dealerMustBid: true));
    for (var i = 0; i < 4; i++) {
      dealer.pass();
    }
    expect((dealer.bidder, dealer.bid), (3, 15));
  });

  test('with one turn each, nobody may match', () {
    final g = _fresh(const Rules(oneTurn: true))
      ..placeBid(16)
      ..placeBid(18);
    expect((g.actor, g.canMatch, g.lowestBid), (2, false, 19));
    g.pass();
    expect(g.actor, 3);
    g.placeBid(19);
    expect((g.bidder, g.goal, g.phase), (3, 19, Phase.chooseTrump));
    // The highest bid ends it at once.
    final top = _fresh(const Rules(oneTurn: true))..placeBid(29);
    expect(top.bidder, 0);
    final none = _fresh(const Rules(oneTurn: true));
    for (var i = 0; i < 4; i++) {
      none.pass();
    }
    expect(none.voidReason, VoidReason.allPassed);
  });

  test('computers bid higher when they get only one turn', () {
    int total(Rules rules) {
      var sum = 0;
      for (var seed = 0; seed < 60; seed++) {
        final g = Game(random: Random(seed), rules: rules);
        final move = Ai(Difficulty.medium, Random(seed)).decide(g);
        if (move.act == Act.bid) sum += move.value - 15;
      }
      return sum;
    }

    final once = total(const Rules(oneTurn: true)),
        often = total(const Rules());
    expect(once, greaterThan(often));
  });

  /// Seat 0 bid 16. [last] are the second four cards of the bidder, then of
  /// the next players.
  Game dealt(Rules rules, List<String> hands, List<String> last) {
    final g = _fresh(rules)
      ..hands = [for (final h in hands) _cards(h)]
      ..stock = [for (final h in last) ..._cards(h)]
      ..placeBid(16)
      ..pass()
      ..pass()
      ..pass()
      ..chooseSeventh()
      ..answerDouble(false)
      ..answerDouble(false);
    return g;
  }

  const spread = ['7S 8H QC JD', 'JS 7H 7C 7D', 'JH 8S 8C 8D', 'JC QS QH QD'];
  // The 7th card is the third of these: the Ace of spades.
  const lastCards = [
    'KH KC AS KD',
    '9S 9H 9C 9D',
    '10S 10H 10C 10D',
    'KS AH AC AD',
  ];

  test('a 7th card counts as a point of its suit, or needs another one', () {
    Game with_(SeventhPoint p, [List<String> last = lastCards]) =>
        dealt(Rules(seventhPoint: p), spread, last);
    expect(with_(SeventhPoint.any).phase, Phase.single);
    expect(with_(SeventhPoint.off).phase, Phase.single);
    final none = with_(SeventhPoint.another);
    expect((none.voidReason, none.voidSeat), (VoidReason.noTrumpPoint, 0));
    // With the 9 as well there are two.
    const two = [
      '9S KC AS KD',
      'KH 9H 9C 9D',
      '10S 10H 10C 10D',
      'KS AH AC AD',
    ];
    expect(with_(SeventhPoint.another, two).phase, Phase.single);
  });

  test('after cards are thrown in the next player deals, or the same', () {
    for (final (rules, next) in [
      (const Rules(seventhPoint: SeventhPoint.another), 0),
      (const Rules(seventhPoint: SeventhPoint.another, sameDealer: true), 3),
    ]) {
      final g = dealt(rules, spread, lastCards);
      expect(g.phase, Phase.voided);
      g.nextHand();
      expect((g.dealer, g.handNo), (next, 1));
    }
    // That is about the cards. When everybody passes, the deal moves on.
    final passed = _fresh(const Rules(sameDealer: true));
    for (var i = 0; i < 4; i++) {
      passed.pass();
    }
    passed.nextHand();
    expect(passed.dealer, 0);
  });

  test('four Jacks and defenders without trump can be played', () {
    const jacks = ['JS JH JC JD', '7S 7H 7C 7D', '8S 8H 8C 8D', 'QS QH QC QD'];
    const rest = [
      'KH KC AS KD',
      '9S 9H 9C 9D',
      '10S 10H 10C 10D',
      'KS AH AC AD',
    ];
    expect(dealt(const Rules(), jacks, rest).voidReason, VoidReason.fourJacks);
    expect(
      dealt(const Rules(fourJacks: false), jacks, rest).phase,
      Phase.single,
    );
    // All eight spades are with the bidders.
    const mine = ['JS 9S 7S QD', '7H 8H 7C JD', 'KS QS 8S QC', 'JH QH JC 7D'];
    const none = [
      'KH 8C AS KD',
      '9H KC 9C 9D',
      '10S 10H 10C 10D',
      '8D AH AC AD',
    ];
    expect(dealt(const Rules(), mine, none).voidReason, VoidReason.noTrumps);
    expect(
      dealt(const Rules(needTrumps: false), mine, none).phase,
      Phase.single,
    );
  });

  test('whoever opens trump must play one, or need not', () {
    Game open(Rules rules) => Game(dealer: 3, random: Random(1), rules: rules)
      ..hands = [
        _cards('7H 8H'),
        _cards('9S 7C'),
        _cards('JH 8S'),
        _cards('QH AC'),
      ]
      ..stock = []
      ..phase = Phase.playing
      ..bidder = 0
      ..bid = 18
      ..goal = 18
      ..trump = Suit.spades
      ..leader = 0
      ..actor = 0
      ..play(PlayingCard.parse('7H'))
      ..revealTrump();
    expect(open(const Rules()).legalCards, _cards('9S'));
    final free = open(const Rules(openerTrumps: false));
    expect(free.legalCards, hasLength(2));
    free.play(PlayingCard.parse('7C'));
    expect(free.trick, hasLength(2));
  });

  /// The bidders have [taken] when the last card is played, worth 1 to the
  /// others.
  HandResult end(
    Rules rules, {
    required int taken,
    int bid = 20,
    int goal = 20,
    int stake = 1,
    bool all = false,
  }) {
    final g = Game(dealer: 3, random: Random(1), rules: rules)
      ..hands = [
        _cards(all ? 'JH' : '7H'),
        _cards('QH'),
        _cards('8H'),
        _cards(all ? '7H' : 'JH'),
      ]
      ..stock = []
      ..phase = Phase.playing
      ..bidder = 0
      ..bid = bid
      ..goal = goal
      ..stake = stake
      ..trump = Suit.spades
      ..trumpOpen = true
      ..leader = 0
      ..actor = 0
      ..tricksDone = 7
      ..points = [taken, 25 - taken];
    if (!all) {
      g.tricks = [
        [
          for (final s in [1, 2, 3, 0])
            Play(s, PlayingCard.parse(s == 1 ? 'JD' : '7D'), true),
        ],
      ];
    }
    while (g.phase == Phase.playing) {
      g.play(g.legalCards.first);
    }
    return g.history.last;
  }

  test('all eight rounds and less than half: double, or one more', () {
    const more = Rules(oneMore: true);
    expect(end(const Rules(), taken: 25, all: true, stake: 2).delta, 4);
    expect(end(more, taken: 25, all: true, stake: 2).delta, 3);
    expect(end(more, taken: 25, all: true).delta, 2);
    expect(end(const Rules(), taken: 5, stake: 2).delta, -4);
    final h = end(more, taken: 5, stake: 2);
    expect((h.delta, h.heavy), (-3, true));
  });

  test('half is measured on the original bid, or after a pair', () {
    // 20 became 16 by a pair. Half is 10 or 8.
    HandResult nine(Rules rules) => end(rules, taken: 9, goal: 16);
    expect((nine(const Rules()).delta, nine(const Rules()).heavy), (-2, true));
    expect(nine(const Rules(halfOfGoal: true)).delta, -1);
    expect(end(const Rules(), taken: 10, goal: 16).delta, -1);
    // And the other way round, when the defenders raised 16 to 20.
    const after = Rules(halfOfGoal: true);
    expect(end(after, taken: 9, bid: 16).delta, -2);
    expect(end(const Rules(), taken: 9, bid: 16).delta, -1);
  });

  test('computers cope with every mix of rules', () {
    final r = Random(9);
    for (var i = 0; i < 40; i++) {
      final rules = randomRules(r);
      final g = Game(random: r, rules: rules);
      final ai = Ai(Difficulty.medium, r);
      for (var hands = 0; hands < 2 && g.phase != Phase.matchOver;) {
        if (g.actor >= 0) {
          ai.act(g);
        } else {
          if (g.phase == Phase.handOver) hands++;
          g.nextHand();
        }
      }
    }
  });
}
