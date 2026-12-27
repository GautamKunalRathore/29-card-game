import 'dart:math';

import 'cards.dart';
import 'game.dart';

enum Difficulty {
  easy('Easy', 'Relaxed opponents who miss chances'),
  medium('Medium', 'Solid all-round players'),
  hard('Hard', 'Counts cards and plans ahead');

  const Difficulty(this.label, this.blurb);
  final String label, blurb;
}

/// How much a computer player gambles when bidding and doubling.
enum RiskStyle {
  careful('Careful', 'Bids only with a strong hand and leaves your bids alone'),
  balanced('Balanced', 'Bids what the cards are worth'),
  bold('Bold', 'Bids high, competes and doubles more often');

  const RiskStyle(this.label, this.blurb);
  final String label, blurb;

  /// Position in the sorted sample results used as the bidding limit.
  double get _quantile => const [0.36, 0.5, 0.64][index];

  /// Extra points needed before taking the bid from a partner.
  int get _overPartner => const [5, 3, 2][index];
  double get _doubleBelow => const [0.05, 0.12, 0.22][index];
  double get _redoubleAbove => const [0.93, 0.85, 0.72][index];
}

/// Computer player.
///
/// It never looks at hidden information. It deals the cards it cannot see at
/// random (respecting what play has revealed), plays each layout to the end
/// and picks the move that does best on average.
class Ai {
  Ai(this.level, [Random? random, this.style = RiskStyle.balanced])
    : _random = random ?? Random();

  final Difficulty level;
  final RiskStyle style;
  final Random _random;

  int get _playSamples => switch (level) {
    Difficulty.easy => 0,
    Difficulty.medium => 10,
    Difficulty.hard => 40,
  };

  /// Performs one action for whoever must act in [g].
  void act(Game g) {
    switch (g.phase) {
      case Phase.bidding:
        _bid(g);
      case Phase.chooseTrump:
        final suit = _bestSuit(g, g.actor).$1;
        g.chooseTrump(
          g.hands[g.actor]
              .where((c) => c.suit == suit)
              .reduce((a, b) => a.strength < b.strength ? a : b),
        );
      case Phase.doubling:
        g.answerDouble(
          level != Difficulty.easy && _makeChance(g) < style._doubleBelow,
        );
      case Phase.redoubling:
        g.answerRedouble(
          level != Difficulty.easy && _makeChance(g) > style._redoubleAbove,
        );
      case Phase.playing:
        final move = _choosePlay(g);
        move == null ? g.revealTrump() : g.play(move);
      case Phase.voided || Phase.handOver || Phase.matchOver:
        throw StateError('Nobody to act');
    }
  }

  // ---------------------------------------------------------------- bidding

  void _bid(Game g) {
    final me = g.actor;
    final limit = _bestSuit(g, me).$2;
    if (g.canMatch) {
      final againstPartner = teamOf(g.challenger) == teamOf(me);
      !againstPartner && limit >= g.bid ? g.matchBid() : g.pass();
      return;
    }
    final low = g.lowestBid;
    if (low == null) return g.pass();
    final partnerHolds = g.holder >= 0 && teamOf(g.holder) == teamOf(me);
    // The dealer stretches a little rather than have the hand redealt.
    final rescue = g.holder < 0 && me == g.dealer;
    final need = partnerHolds
        ? low + style._overPartner
        : (rescue ? low - 2 : low);
    limit >= need ? g.placeBid(low) : g.pass();
  }

  /// Best trump suit for [me] and the highest bid it is worth.
  (Suit, int) _bestSuit(Game g, int me) {
    final suits = {for (final c in g.hands[me]) c.suit};
    const samples = 40;
    var best = suits.first, bestMean = -1.0, limit = 0;
    for (final suit in suits) {
      final results = <int>[];
      for (var i = 0; i < samples; i++) {
        final sim = _fullDeal(g, me)
          ..bidder = me
          ..bid = max(g.bid, Game.minBid)
          ..goal = max(g.bid, Game.minBid);
        _setTrump(sim, suit);
        _rollout(sim);
        results.add(sim.points[teamOf(me)]);
      }
      results.sort();
      final mean = results.reduce((a, b) => a + b) / samples;
      if (mean > bestMean) {
        bestMean = mean;
        best = suit;
        limit = results[(samples * style._quantile).floor()];
      }
    }
    if (level == Difficulty.easy) limit += _random.nextInt(4) - 2;
    return (best, limit);
  }

  double _makeChance(Game g) {
    const samples = 50;
    final me = g.actor;
    var made = 0;
    for (var i = 0; i < samples; i++) {
      final sim = _fullDeal(g, me);
      _rollout(sim);
      if (sim.points[teamOf(sim.bidder)] >= sim.goal) made++;
    }
    return made / samples;
  }

  /// [g] as [me] sees it, hidden cards shuffled and all eight cards dealt.
  Game _fullDeal(Game g, int me) {
    final sim = imagine(g, me);
    for (var s = 0; s < 4; s++) {
      sim.hands[s].addAll(sim.stock.sublist(s * 4, s * 4 + 4));
    }
    return sim
      ..stock = []
      ..phase = Phase.playing
      ..leader = nextSeat(g.dealer)
      ..actor = nextSeat(g.dealer);
  }

  void _setTrump(Game sim, Suit suit) {
    final hand = sim.hands[sim.bidder];
    final card = hand
        .where((c) => c.suit == suit)
        .reduce((a, b) => a.strength < b.strength ? a : b);
    hand.remove(card);
    sim
      ..indicator = card
      ..trump = suit;
  }

  /// The suit the bidder would have picked from their first [count] cards.
  Suit _likelyTrump(Game sim, int count) {
    final weight = [0, 0, 0, 0];
    for (final c in sim.hands[sim.bidder].take(count)) {
      weight[c.suit.index] += 3 + c.points * 2;
    }
    return Suit.values[weight.indexOf(weight.reduce(max))];
  }

  // ---------------------------------------------------------- hidden cards

  /// A copy of [g] in which every card [me] cannot see is dealt at random.
  Game imagine(Game g, int me) {
    final sim = g.copy(_random);
    final trumpHidden = g.trump != null && !g.trumpOpen && me != g.bidder;
    var known = g.playedMask;
    for (final c in g.owned(me)) {
      known |= c.bit;
    }
    final need = [for (var s = 0; s < 4; s++) s == me ? 0 : g.hands[s].length];
    final fixed = g.shownIndicator;
    final pinned =
        fixed != null && me != g.bidder && g.hands[g.bidder].contains(fixed);
    if (pinned) {
      known |= fixed.bit;
      need[g.bidder]--;
    }
    if (trumpHidden) need[g.bidder]++;
    final pool = [
      for (final c in PlayingCard.deck)
        if (known & c.bit == 0) c,
    ];

    for (var attempt = 0; ; attempt++) {
      final dealt = _assign(pool, need, attempt < 12 ? g.voids : null);
      if (dealt == null) continue;
      for (var s = 0; s < 4; s++) {
        if (s != me) sim.hands[s] = dealt[s];
      }
      if (pinned) sim.hands[g.bidder].add(fixed);
      sim.stock = dealt[4];
      break;
    }
    if (trumpHidden) {
      sim
        ..indicator = null
        ..trump = null;
      _setTrump(sim, _likelyTrump(sim, 8));
    }
    return sim;
  }

  /// Splits [pool] into four hands of size [need] plus the undealt rest.
  List<List<PlayingCard>>? _assign(
    List<PlayingCard> pool,
    List<int> need,
    List<int>? voids,
  ) {
    final left = [...need, pool.length - need.reduce((a, b) => a + b)];
    final out = List.generate(5, (_) => <PlayingCard>[]);
    bool fits(int s, PlayingCard c) =>
        left[s] > 0 &&
        (voids == null || s == 4 || voids[s] & (1 << c.suit.index) == 0);
    final order = List.of(pool)..shuffle(_random);
    if (voids != null) {
      // Place the most restricted suits first so we rarely get stuck.
      final freedom = [
        for (final suit in Suit.values)
          [
            for (var s = 0; s < 4; s++)
              if (voids[s] & (1 << suit.index) == 0) s,
          ].length,
      ];
      order.sort((a, b) => freedom[a.suit.index] - freedom[b.suit.index]);
    }
    for (final c in order) {
      var room = 0;
      for (var s = 0; s < 5; s++) {
        if (fits(s, c)) room += left[s];
      }
      if (room == 0) return null;
      var pick = _random.nextInt(room);
      for (var s = 0; s < 5; s++) {
        if (!fits(s, c)) continue;
        if (pick < left[s]) {
          out[s].add(c);
          left[s]--;
          break;
        }
        pick -= left[s];
      }
    }
    return out;
  }

  // ------------------------------------------------------------------- play

  /// The card to play, or null to open trump first.
  PlayingCard? _choosePlay(Game g) {
    final legal = g.legalCards;
    if (legal.length == 1 && !g.canReveal) return legal.first;
    if (_playSamples == 0) {
      return _random.nextInt(5) == 0 && !g.canReveal
          ? legal[_random.nextInt(legal.length)]
          : _instinct(g);
    }
    final me = g.actor;
    final options = <PlayingCard?>[if (g.canReveal) null, ...legal];
    final totals = List.filled(options.length, 0.0);
    for (var i = 0; i < _playSamples; i++) {
      final world = imagine(g, me);
      for (var o = 0; o < options.length; o++) {
        final sim = world.copy(_random);
        final move = options[o];
        move == null ? sim.revealTrump() : sim.play(move);
        _rollout(sim);
        totals[o] += _value(sim, teamOf(me));
      }
    }
    return options[totals.indexOf(totals.reduce(max))];
  }

  double _value(Game sim, int team) {
    final mine = sim.points[teamOf(sim.bidder)];
    final v = (mine >= sim.goal ? 1.0 : -1.0) + (mine - sim.goal) * 0.03;
    return team == teamOf(sim.bidder) ? v : -v;
  }

  void _rollout(Game sim) {
    while (sim.phase == Phase.playing) {
      final move = _instinct(sim);
      move == null ? sim.revealTrump() : sim.play(move);
    }
  }

  /// Quick rule-of-thumb play using only what the acting seat can see.
  PlayingCard? _instinct(Game g) {
    final me = g.actor;
    final legal = g.legalCards;
    if (g.trick.isEmpty) return _lead(g, legal);

    final best = g.winning(g.trick);
    final partnerWinning = teamOf(best.seat) == teamOf(me);
    final last = g.trick.length == 3;
    final safe =
        partnerWinning &&
        (last || _isBoss(g, me, best.card) || best.card.points == 3);
    if (g.canReveal && !safe) {
      // Opening trump helps when there is something to win.
      final pot = g.trick.fold(0, (sum, p) => sum + p.card.points);
      if (pot > 0 || me != g.bidder) return null;
    }
    if (safe) {
      // Give partner points, but keep Jacks that will win on their own.
      return _pick(
        legal,
        (c) => c.strength == 7 ? -1 : c.points * 10 - c.strength,
      );
    }
    final winners = [
      for (final c in legal)
        if (g.winning([...g.trick, Play(me, c, g.trumpOpen)]).seat == me) c,
    ];
    if (winners.isNotEmpty) {
      if (last) return _pick(winners, (c) => c.points * 10 - c.strength);
      final led = g.ledSuit;
      final trumping = g.trumpOpen && winners.first.suit != led;
      if (trumping) return _pick(winners, (c) => -c.strength);
      final boss = winners.where((c) => _isBoss(g, me, c));
      if (boss.isNotEmpty) return boss.first;
    }
    return _pick(
      legal,
      (c) => -c.points * 10 - c.strength - _trumpCost(g, me, c),
    );
  }

  PlayingCard _lead(Game g, List<PlayingCard> legal) {
    final bosses = [
      for (final c in legal)
        if (_isBoss(g, g.actor, c)) c,
    ];
    if (bosses.isNotEmpty) {
      return _pick(bosses, (c) => c.points * 10 - _trumpCost(g, g.actor, c));
    }
    return _pick(
      legal,
      (c) => -c.points * 10 - c.strength - _trumpCost(g, g.actor, c),
    );
  }

  int _trumpCost(Game g, int me, PlayingCard c) =>
      (g.trumpOpen || me == g.bidder) && c.suit == g.trump ? 8 : 0;

  /// True if no card that could still beat [card] in its suit is unseen.
  bool _isBoss(Game g, int me, PlayingCard card) {
    for (var s = card.strength + 1; s < 8; s++) {
      final higher = PlayingCard.of(card.suit, s);
      if (g.playedMask & higher.bit == 0 && !g.hands[me].contains(higher)) {
        return false;
      }
    }
    return true;
  }

  static PlayingCard _pick(
    List<PlayingCard> cards,
    int Function(PlayingCard) score,
  ) => cards.reduce((a, b) => score(b) > score(a) ? b : a);
}
