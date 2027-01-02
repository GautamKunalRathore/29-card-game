import 'dart:math';

import 'cards.dart';
import 'game.dart';
import 'move.dart';

enum Difficulty {
  easy('Easy', 'Opponents miss a chance or two to show trump in every hand'),
  medium('Medium', 'Opponents show trump whenever they can and play to win'),
  hard('Hard', 'Opponents count cards and show trump only when it pays');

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

  /// Chance of winning every trick needed to play alone.
  double get _singleAbove => const [0.8, 0.65, 0.55][index];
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
  void act(Game g) => decide(g).apply(g);

  /// What whoever must act in [g] should do. Leaves [g] alone, and works just
  /// as well on a [Game.view], where everything secret is blanked out.
  Move decide(Game g) {
    switch (g.phase) {
      case Phase.bidding:
        return _bid(g);
      case Phase.chooseTrump:
        final suit = _bestTrump(g, g.actor).$1;
        return suit == null ? const Move.seventh() : Move.trump(suit);
      case Phase.doubling:
        return Move.double_(
          yes: level != Difficulty.easy && _makeChance(g) < style._doubleBelow,
        );
      case Phase.redoubling:
        return Move.redouble(
          yes:
              level != Difficulty.easy && _makeChance(g) > style._redoubleAbove,
        );
      case Phase.single:
        return Move.single(yes: _wouldPlaySingle(g));
      case Phase.playing:
        final card = _choosePlay(g);
        return card == null ? const Move.open() : Move.play(card);
      case Phase.voided || Phase.handOver || Phase.matchOver:
        throw StateError('Nobody to act');
    }
  }

  // ---------------------------------------------------------------- bidding

  Move _bid(Game g) {
    final me = g.actor;
    final limit = _bestTrump(g, me).$2;
    if (g.canMatch) {
      final againstPartner = teamOf(g.challenger) == teamOf(me);
      return !againstPartner && limit >= g.bid
          ? const Move.match()
          : const Move.pass();
    }
    final low = g.lowestBid;
    if (low == null) return const Move.pass();
    final partnerHolds = g.holder >= 0 && teamOf(g.holder) == teamOf(me);
    // The dealer stretches a little rather than have the hand redealt.
    final rescue = g.holder < 0 && me == g.dealer;
    final need = partnerHolds
        ? low + style._overPartner
        : (rescue ? low - 2 : low);
    if (limit < need) return const Move.pass();
    // With one turn each there is no answering a higher bid later on.
    final early = g.rules.oneTurn && !partnerHolds && me != g.dealer;
    return Move.bid(early ? low + max(0, limit - low) ~/ 2 : low);
  }

  /// Best trump for [me] and the highest bid it is worth. Null stands for
  /// leaving it to the seventh card.
  (Suit?, int) _bestTrump(Game g, int me) {
    final choices = <Suit?>{
      for (final c in g.hands[me]) c.suit,
      if (g.rules.seventh) null,
    };
    const samples = 60;
    // Every choice is tried on the same deals, so luck cannot decide.
    final deals = [
      for (var i = 0; i < samples; i++)
        _fullDeal(g, me)
          ..bidder = me
          ..bid = max(g.bid, g.minBid)
          ..goal = max(g.bid, g.minBid),
    ];
    var best = choices.first, bestMean = -1.0, limit = 0;
    for (final suit in choices) {
      final results = <int>[];
      for (final deal in deals) {
        final sim = deal.copy(_random)..trump = suit;
        if (suit == null && !_hideSeventh(sim)) continue;
        _rollout(sim);
        results.add(sim.points[teamOf(me)]);
      }
      if (results.isEmpty) continue;
      final mean = results.reduce((a, b) => a + b) / results.length;
      if (mean > bestMean) {
        results.sort();
        bestMean = mean;
        best = suit;
        limit = results[(results.length * style._quantile).floor()];
      }
    }
    if (level == Difficulty.easy) limit += _random.nextInt(4) - 2;
    return (best, limit);
  }

  double _makeChance(Game g) {
    const samples = 50;
    final me = g.actor;
    var made = 0, counted = 0;
    for (var i = 0; i < samples; i++) {
      final sim = _fullDeal(g, me);
      if (sim.seventh && !_hideSeventh(sim)) continue;
      _rollout(sim);
      if (sim.phase == Phase.voided) continue;
      counted++;
      if (sim.history.last.made) made++;
    }
    return counted == 0 ? 0.5 : made / counted;
  }

  bool _wouldPlaySingle(Game g) {
    final me = g.actor;
    if (level == Difficulty.easy || !g.hasWeakCard(me)) return false;
    if (g.sureTricks(me) < 3) return false;
    const samples = 60;
    var won = 0;
    for (var i = 0; i < samples; i++) {
      final sim = imagine(g, me)..answerSingle(true);
      _rollout(sim);
      if (sim.history.last.made) won++;
    }
    return won / samples > style._singleAbove;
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

  /// Lays the bidder's seventh card face down after a [_fullDeal]. False if
  /// these cards would be thrown in, so that they say nothing about the hand.
  bool _hideSeventh(Game sim) {
    final card = sim.hands[sim.bidder].removeAt(6);
    sim
      ..indicator = card
      ..trump = card.suit;
    return sim.seventhFits;
  }

  /// The suit the bidder probably picked, given the cards [sim] gives them
  /// and those they have played.
  Suit _likelyTrump(Game sim) {
    final weight = [0, 0, 0, 0];
    void count(PlayingCard c) => weight[c.suit.index] += 3 + c.points * 2;
    sim.hands[sim.bidder].forEach(count);
    for (final trick in [...sim.tricks, sim.trick]) {
      for (final p in trick) {
        if (p.seat == sim.bidder) count(p.card);
      }
    }
    return Suit.values[weight.indexOf(weight.reduce(max))];
  }

  // ---------------------------------------------------------- hidden cards

  /// A copy of [g] in which every card [me] cannot see is dealt at random.
  Game imagine(Game g, int me) {
    final sim = g.copy(_random);
    final trumpHidden = g.trumpChosen && !g.trumpOpen && me != g.bidder;
    var known = g.playedMask;
    for (final c in g.owned(me)) {
      known |= c.bit;
    }
    final need = [for (var s = 0; s < 4; s++) s == me ? 0 : g.hands[s].length];
    // Cards that everybody has seen and that are still in a hand.
    final shown = [
      if (g.shownIndicator case final card?) (g.bidder, card),
      if (g.pairSeat >= 0)
        for (final rank in [PlayingCard.king, PlayingCard.queen])
          (g.pairSeat, PlayingCard.of(g.trump!, rank)),
    ];
    final pinned = [
      for (final (i, (seat, card)) in shown.indexed)
        if (known & card.bit == 0 && shown.indexWhere((s) => s.$2 == card) == i)
          (seat, card),
    ];
    for (final (seat, card) in pinned) {
      known |= card.bit;
      need[seat]--;
    }
    final pool = [
      for (final c in PlayingCard.deck)
        if (known & c.bit == 0) c,
    ];
    if (trumpHidden && g.indicator != null) {
      // A face-down seventh card could be any card not seen yet.
      final card = pool.removeAt(_random.nextInt(pool.length));
      sim
        ..indicator = card
        ..trump = card.suit;
    }

    for (var attempt = 0; ; attempt++) {
      final dealt = _assign(pool, need, attempt < 12 ? g.voids : null);
      if (dealt == null) continue;
      for (var s = 0; s < 4; s++) {
        if (s != me) sim.hands[s] = dealt[s];
      }
      for (final (seat, card) in pinned) {
        sim.hands[seat].add(card);
      }
      sim.stock = dealt[4];
      break;
    }
    if (trumpHidden && g.indicator == null) sim.trump = _likelyTrump(sim);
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
    var legal = g.legalCards;
    if (legal.length == 1 && !g.canReveal) return legal.first;
    final me = g.actor;
    if (level == Difficulty.easy) {
      if (g.canReveal) return _instinct(g, mayOpen: !_forgetsTrump(g));
      return _random.nextInt(5) == 0
          ? legal[_random.nextInt(legal.length)]
          : _instinct(g);
    }
    var mayOpen = g.canReveal;
    final losing =
        g.soloist < 0 &&
        g.trick.isNotEmpty &&
        teamOf(g.winning(g.trick).seat) != teamOf(me);
    // Trumps that would take the trick from the other side.
    final cuts = [
      if (losing && g.trumpOpen && g.ledSuit != g.trump)
        for (final c in legal)
          if (c.suit == g.trump && _wins(g, c)) c,
    ];
    if (level == Difficulty.medium) {
      if (mayOpen) return null;
      if (cuts.isNotEmpty) legal = cuts;
    } else if (_partnerHasIt(g)) {
      // The trick is won already: keep trump back and add points to it.
      mayOpen = false;
      final gifts = [
        for (final c in legal)
          if (c.points == 1 || c.points == 2)
            if (!_knownTrump(g, c)) c,
      ];
      if (gifts.isNotEmpty) legal = gifts;
    } else {
      if (_cannotTrump(g)) mayOpen = false;
      if (losing && g.pot > 0) {
        // Letting points go looks like a mistake, and in test matches it is
        // no better than taking them.
        if (mayOpen) return null;
        if (cuts.isNotEmpty) legal = cuts;
      }
    }
    final options = <PlayingCard?>[if (mayOpen) null, ...legal];
    if (options.length == 1) return options.single;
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

  /// Whether a relaxed player misses this chance to show trump. It happens to
  /// them and their partner twice in a hand at most.
  bool _forgetsTrump(Game g) {
    var missed = 0;
    for (final trick in [...g.tricks, if (g.trick.isNotEmpty) g.trick]) {
      final led = trick.first.card.suit;
      for (final p in trick) {
        if (teamOf(p.seat) == teamOf(g.actor) &&
            p.card.suit != led &&
            !p.trumpActive) {
          missed++;
        }
      }
    }
    return missed < 2 && _random.nextInt(5) < 3;
  }

  /// Whether the bidder, who knows trump, has none left. Showing it would only
  /// help the others.
  bool _cannotTrump(Game g) =>
      g.actor == g.bidder && !g.owned(g.actor).any((c) => c.suit == g.trump);

  /// Whether [c] would be the best card of the trick so far.
  bool _wins(Game g, PlayingCard c) =>
      g.winning([...g.trick, Play(g.actor, c, g.trumpOpen)]).seat == g.actor;

  bool _knownTrump(Game g, PlayingCard c) =>
      (g.trumpOpen || g.actor == g.bidder) && c.suit == g.trump;

  /// Whether nobody can take this trick from partner any more.
  bool _partnerHasIt(Game g) =>
      g.soloist < 0 &&
      g.trick.length == 3 &&
      teamOf(g.winning(g.trick).seat) == teamOf(g.actor);

  double _value(Game sim, int team) {
    if (sim.phase == Phase.voided) return 0;
    final hand = sim.history.last;
    // Double wins and losses count, and beyond that every point helps a bit.
    final v = hand.delta / sim.stake + (hand.points - hand.goal) * 0.03;
    return team == teamOf(hand.bidder) ? v : -v;
  }

  void _rollout(Game sim) {
    while (sim.phase == Phase.playing) {
      final move = _instinct(sim);
      move == null ? sim.revealTrump() : sim.play(move);
    }
  }

  /// Quick rule-of-thumb play using only what the acting seat can see.
  PlayingCard? _instinct(Game g, {bool mayOpen = true}) {
    final me = g.actor;
    final legal = g.legalCards;
    if (g.soloist >= 0) return _instinctSingle(g, legal);
    if (g.trick.isEmpty) return _lead(g, legal);

    final best = g.winning(g.trick);
    final partnerWinning = teamOf(best.seat) == teamOf(me);
    final last = g.trick.length == 3;
    final safe =
        partnerWinning &&
        (last || _isBoss(g, me, best.card) || best.card.points == 3);
    if (g.canReveal && mayOpen && !safe) {
      // Opening trump helps when there is something to win.
      if (g.pot > 0 || me != g.bidder) return null;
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
        if (_wins(g, c)) c,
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

  /// Alone against two: every trick counts and points do not matter.
  PlayingCard _instinctSingle(Game g, List<PlayingCard> legal) {
    final me = g.actor;
    if (me == g.soloist) {
      // Safe cards first, so that the others have to throw something away.
      return _pick(legal, (c) {
        final length = legal.where((x) => x.suit == c.suit).length;
        return length * 2 + c.strength - 50 * _higherUnseen(g, me, c);
      });
    }
    final winners = [
      for (final c in legal)
        if (g.winning([...g.trick, Play(me, c, false)]).seat == me) c,
    ];
    return _pick(winners.isEmpty ? legal : winners, (c) => -c.strength);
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
  bool _isBoss(Game g, int me, PlayingCard card) =>
      _higherUnseen(g, me, card) == 0;

  /// How many cards that [me] cannot see would beat [card] in its suit.
  int _higherUnseen(Game g, int me, PlayingCard card) {
    var unseen = 0;
    for (var s = card.strength + 1; s < 8; s++) {
      final higher = PlayingCard.of(card.suit, s);
      if (g.playedMask & higher.bit == 0 &&
          !g.hands[me].contains(higher) &&
          !(me == g.bidder && g.indicator == higher)) {
        unseen++;
      }
    }
    return unseen;
  }

  static PlayingCard _pick(
    List<PlayingCard> cards,
    int Function(PlayingCard) score,
  ) => cards.reduce((a, b) => score(b) > score(a) ? b : a);
}
