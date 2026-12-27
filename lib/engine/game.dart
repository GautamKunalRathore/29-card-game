import 'dart:math';

import 'cards.dart';

/// Seats are 0 = you (south), 1 = right, 2 = partner, 3 = left.
/// Play runs counter-clockwise, so the next seat is always `(seat + 1) % 4`.
int nextSeat(int seat) => (seat + 1) % 4;
int teamOf(int seat) => seat % 2;

enum Phase {
  bidding,
  chooseTrump,
  doubling,
  redoubling,
  playing,
  voided,
  handOver,
  matchOver,
}

enum VoidReason {
  allPassed('Everyone passed'),
  fourJacks('One player was dealt all four Jacks'),
  noTrumps('The defenders hold no trumps');

  const VoidReason(this.label);
  final String label;
}

class Play {
  const Play(this.seat, this.card, this.trumpActive);
  final int seat;
  final PlayingCard card;

  /// Whether trump was already open when this card was played. A card of the
  /// trump suit thrown before the reveal does not become a trump afterwards.
  final bool trumpActive;

  List<int> toJson() => [seat, card.id, trumpActive ? 1 : 0];
  static Play fromJson(List<dynamic> j) =>
      Play(j[0] as int, PlayingCard(j[1] as int), j[2] == 1);
}

/// House rules, which differ from table to table.
class Rules {
  const Rules({
    this.pair = true,
    this.doubling = true,
    this.dealerMustBid = false,
    this.lastTrickPoint = false,
  });

  /// King and Queen of trump move the target by four.
  final bool pair;
  final bool doubling;

  /// If the first three pass, the dealer plays at 16 instead of a redeal.
  final bool dealerMustBid;

  /// The last trick is worth one more point, making 29.
  final bool lastTrickPoint;

  Rules copyWith({
    bool? pair,
    bool? doubling,
    bool? dealerMustBid,
    bool? lastTrickPoint,
  }) => Rules(
    pair: pair ?? this.pair,
    doubling: doubling ?? this.doubling,
    dealerMustBid: dealerMustBid ?? this.dealerMustBid,
    lastTrickPoint: lastTrickPoint ?? this.lastTrickPoint,
  );

  List<bool> toJson() => [pair, doubling, dealerMustBid, lastTrickPoint];
  static Rules fromJson(List<dynamic> j) => Rules(
    pair: j[0] as bool,
    doubling: j[1] as bool,
    dealerMustBid: j[2] as bool,
    lastTrickPoint: j[3] as bool,
  );
}

class HandResult {
  const HandResult({
    required this.hand,
    required this.bidder,
    required this.bid,
    required this.goal,
    required this.points,
    required this.delta,
    required this.scores,
  });

  final int hand, bidder, bid, goal;

  /// Points taken by the bidding team.
  final int points;

  /// Game points added to the bidding team (negative when the bid failed).
  final int delta;
  final List<int> scores;
  bool get made => delta > 0;

  List<Object> toJson() => [hand, bidder, bid, goal, points, delta, scores];
  static HandResult fromJson(List<dynamic> j) => HandResult(
    hand: j[0] as int,
    bidder: j[1] as int,
    bid: j[2] as int,
    goal: j[3] as int,
    points: j[4] as int,
    delta: j[5] as int,
    scores: (j[6] as List).cast<int>(),
  );
}

/// Raised when something tries to break the rules.
class IllegalMove extends StateError {
  IllegalMove(super.message);
}

/// The complete rules and state of a 29 match. No Flutter dependencies.
class Game {
  Game({
    this.target = 6,
    this.rules = const Rules(),
    int? dealer,
    Random? random,
  }) : _random = random ?? Random() {
    this.dealer = dealer ?? _random.nextInt(4);
    _deal();
  }

  Game._(this.target, this.rules, this._random);

  static const minBid = 16, pairShift = 4;

  /// All the points in a hand, which is also the highest bid.
  int get maxBid => rules.lastTrickPoint ? 29 : 28;

  final int target;
  final Rules rules;
  final Random _random;
  List<int> scores = [0, 0];
  int dealer = 0;
  int handNo = 1;
  Phase phase = Phase.bidding;
  VoidReason? voidReason;
  List<HandResult> history = [];

  List<List<PlayingCard>> hands = [[], [], [], []];
  List<PlayingCard> stock = [];

  /// Who must act now, or -1 when waiting for [nextHand].
  int actor = 0;

  // Auction.
  int bid = 0;
  int holder = -1;
  int challenger = -1;
  int _entered = 0;

  /// Last auction call by each seat: 0 none, -1 pass, otherwise the bid.
  List<int> calls = [0, 0, 0, 0];

  // Contract.
  int bidder = -1;

  /// Points the bidding team needs, after any pair.
  int goal = 0;
  Suit? trump;
  bool trumpOpen = false;

  /// The bidder's face-down card; null before it is set and once revealed.
  PlayingCard? indicator;

  /// The indicator after it was shown. Everyone knows who holds it.
  PlayingCard? shownIndicator;
  int stake = 1;
  int pairSeat = -1;

  // Play.
  int leader = 0;
  bool mustTrump = false;
  List<Play> trick = [];
  List<Play> lastTrick = [];
  int lastWinner = -1;
  int tricksDone = 0;

  /// Every finished trick of this hand, for looking back.
  List<List<Play>> tricks = [];
  List<int> points = [0, 0];

  /// Bitmask of cards already played, and suits each seat has shown out of.
  int playedMask = 0;
  List<int> voids = [0, 0, 0, 0];

  // ---------------------------------------------------------------- dealing

  void _deal() {
    final deck = PlayingCard.deck..shuffle(_random);
    hands = [
      for (var s = 0; s < 4; s++)
        deck.sublist(s * 4, s * 4 + 4)..sort(PlayingCard.compare),
    ];
    stock = deck.sublist(16);
    phase = Phase.bidding;
    voidReason = null;
    bid = 0;
    holder = challenger = bidder = pairSeat = lastWinner = -1;
    calls = [0, 0, 0, 0];
    goal = 0;
    trump = indicator = shownIndicator = null;
    trumpOpen = mustTrump = false;
    stake = 1;
    trick = [];
    lastTrick = [];
    tricks = [];
    tricksDone = playedMask = 0;
    points = [0, 0];
    voids = [0, 0, 0, 0];
    actor = nextSeat(dealer);
    _entered = 1;
  }

  void nextHand() {
    _require(phase == Phase.handOver || phase == Phase.voided, 'Hand not over');
    if (phase == Phase.handOver) handNo++;
    dealer = nextSeat(dealer);
    _deal();
  }

  void _void(VoidReason reason) {
    voidReason = reason;
    phase = Phase.voided;
    actor = -1;
  }

  // ---------------------------------------------------------------- auction

  /// True when the actor holds the bid and may keep it by matching a raise.
  bool get canMatch => phase == Phase.bidding && actor == holder;

  /// Lowest number the actor may bid, or null if only match/pass is possible.
  int? get lowestBid {
    if (phase != Phase.bidding || canMatch) return null;
    if (bid == 0) return minBid;
    return bid < maxBid ? bid + 1 : null;
  }

  void placeBid(int amount) {
    final low = lowestBid;
    _require(low != null && amount >= low && amount <= maxBid, 'Illegal bid');
    bid = amount;
    calls[actor] = amount;
    if (holder < 0) {
      holder = actor;
      _nextChallenger();
    } else {
      actor = holder;
    }
  }

  void matchBid() {
    _require(canMatch, 'Nothing to match');
    calls[actor] = bid;
    if (bid == maxBid) {
      calls[challenger] = -1;
      _nextChallenger();
    } else {
      actor = challenger;
    }
  }

  void pass() {
    _require(phase == Phase.bidding, 'No auction');
    calls[actor] = -1;
    if (holder < 0) {
      if (_entered == 4) {
        if (!rules.dealerMustBid) return _void(VoidReason.allPassed);
        holder = actor;
        bid = calls[actor] = minBid;
        return _nextChallenger();
      }
      actor = (dealer + ++_entered) % 4;
      return;
    }
    if (actor == holder) holder = challenger;
    _nextChallenger();
  }

  void _nextChallenger() {
    if (_entered == 4 || bid == maxBid) {
      bidder = actor = holder;
      goal = bid;
      phase = Phase.chooseTrump;
      return;
    }
    challenger = actor = (dealer + ++_entered) % 4;
  }

  // ------------------------------------------------------ trump and doubling

  void chooseTrump(PlayingCard card) {
    _require(
      phase == Phase.chooseTrump && hands[bidder].contains(card),
      'Not your card',
    );
    hands[bidder].remove(card);
    indicator = card;
    trump = card.suit;
    if (!rules.doubling) return _dealRest();
    phase = Phase.doubling;
    actor = nextSeat(bidder);
  }

  void answerDouble(bool yes) {
    _require(phase == Phase.doubling, 'Cannot double now');
    if (yes) {
      stake = 2;
      phase = Phase.redoubling;
      actor = bidder;
    } else if (actor == nextSeat(bidder)) {
      actor = (bidder + 3) % 4;
    } else {
      _dealRest();
    }
  }

  void answerRedouble(bool yes) {
    _require(phase == Phase.redoubling, 'Cannot redouble now');
    if (yes) {
      stake = 4;
      _dealRest();
    } else if (actor == bidder) {
      actor = (bidder + 2) % 4;
    } else {
      _dealRest();
    }
  }

  void _dealRest() {
    for (var s = 0; s < 4; s++) {
      hands[s]
        ..addAll(stock.sublist(s * 4, s * 4 + 4))
        ..sort(PlayingCard.compare);
    }
    stock = [];
    for (var s = 0; s < 4; s++) {
      if (owned(s).where((c) => c.strength == PlayingCard.jack).length == 4) {
        return _void(VoidReason.fourJacks);
      }
    }
    final defenders = [...hands[nextSeat(bidder)], ...hands[(bidder + 3) % 4]];
    if (!defenders.any((c) => c.suit == trump)) {
      return _void(VoidReason.noTrumps);
    }
    phase = Phase.playing;
    leader = actor = nextSeat(dealer);
  }

  /// All cards a seat owns, including its face-down indicator.
  List<PlayingCard> owned(int seat) => [
    ...hands[seat],
    if (seat == bidder && indicator != null) indicator!,
  ];

  // ------------------------------------------------------------------- play

  Suit? get ledSuit => trick.isEmpty ? null : trick.first.card.suit;

  bool _has(int seat, Suit suit) => hands[seat].any((c) => c.suit == suit);

  /// A player who cannot follow suit may ask for trump to be opened.
  bool get canReveal =>
      phase == Phase.playing &&
      !trumpOpen &&
      trick.isNotEmpty &&
      !_has(actor, ledSuit!);

  void revealTrump() {
    _require(canReveal, 'Trump cannot be opened now');
    voids[actor] |= 1 << ledSuit!.index;
    _open();
    mustTrump = true;
  }

  void _open() {
    trumpOpen = true;
    shownIndicator = indicator;
    hands[bidder]
      ..add(indicator!)
      ..sort(PlayingCard.compare);
    // The returned card may belong to a suit the bidder seemed to be out of.
    voids[bidder] &= ~(1 << trump!.index);
    indicator = null;
  }

  List<PlayingCard> get legalCards {
    if (phase != Phase.playing) return const [];
    final hand = hands[actor];
    final led = ledSuit;
    if (led != null && _has(actor, led)) {
      return [
        for (final c in hand)
          if (c.suit == led) c,
      ];
    }
    if (mustTrump && _has(actor, trump!)) {
      return [
        for (final c in hand)
          if (c.suit == trump) c,
      ];
    }
    return List.of(hand);
  }

  void play(PlayingCard card) {
    _require(legalCards.contains(card), 'Illegal card');
    final led = ledSuit;
    if (led != null && card.suit != led) voids[actor] |= 1 << led.index;
    if (mustTrump && card.suit != trump) voids[actor] |= 1 << trump!.index;
    hands[actor].remove(card);
    trick.add(Play(actor, card, trumpOpen));
    playedMask |= card.bit;
    mustTrump = false;
    if (trick.length < 4) {
      actor = nextSeat(actor);
    } else {
      _finishTrick();
    }
    // The face-down card is the bidder's last card: it opens by itself.
    if (phase == Phase.playing && actor == bidder && hands[bidder].isEmpty) {
      _open();
    }
  }

  /// The play currently winning [plays].
  Play winning(List<Play> plays) {
    final led = plays.first.card.suit;
    int power(Play p) {
      if (p.card.suit == led) return p.card.strength;
      return p.trumpActive && p.card.suit == trump ? 10 + p.card.strength : -1;
    }

    return plays.reduce((a, b) => power(b) > power(a) ? b : a);
  }

  void _finishTrick() {
    final winner = winning(trick).seat;
    points[teamOf(winner)] += trick.fold(0, (sum, p) => sum + p.card.points);
    lastTrick = trick;
    tricks.add(trick);
    lastWinner = winner;
    trick = [];
    tricksDone++;
    if (tricksDone == 8 && rules.lastTrickPoint) points[teamOf(winner)]++;
    leader = actor = winner;
    if (rules.pair && trumpOpen && pairSeat < 0) _checkPair(teamOf(winner));
    if (tricksDone == 8) _finishHand();
  }

  /// King and Queen of trump still in one hand count once that side wins a
  /// trick with trump open. It always helps, so it is declared automatically.
  void _checkPair(int team) {
    for (final seat in [team, team + 2]) {
      final hand = hands[seat];
      if (!hand.contains(PlayingCard.of(trump!, PlayingCard.king)) ||
          !hand.contains(PlayingCard.of(trump!, PlayingCard.queen))) {
        continue;
      }
      final changed = team == teamOf(bidder)
          ? max(minBid, goal - pairShift)
          : min(maxBid, goal + pairShift);
      if (changed == goal) return;
      goal = changed;
      pairSeat = seat;
    }
  }

  void _finishHand() {
    final team = teamOf(bidder);
    final delta = points[team] >= goal ? stake : -stake;
    scores[team] = (scores[team] + delta).clamp(-target, target);
    history.add(
      HandResult(
        hand: handNo,
        bidder: bidder,
        bid: bid,
        goal: goal,
        points: points[team],
        delta: delta,
        scores: List.of(scores),
      ),
    );
    actor = -1;
    phase = scores[team].abs() >= target ? Phase.matchOver : Phase.handOver;
  }

  /// Winning team once the match is over, otherwise null.
  int? get winner {
    if (phase != Phase.matchOver) return null;
    if (scores[0] >= target || scores[1] <= -target) return 0;
    return 1;
  }

  void _require(bool ok, String message) {
    if (!ok) throw IllegalMove(message);
  }

  // --------------------------------------------------------- copy and saving

  /// Independent copy for the computer players to think with.
  Game copy(Random random) => Game._(target, rules, random)
    ..scores = List.of(scores)
    ..dealer = dealer
    ..handNo = handNo
    ..phase = phase
    ..voidReason = voidReason
    ..hands = [for (final h in hands) List.of(h)]
    ..stock = List.of(stock)
    ..actor = actor
    ..bid = bid
    ..holder = holder
    ..challenger = challenger
    .._entered = _entered
    ..calls = List.of(calls)
    ..bidder = bidder
    ..goal = goal
    ..trump = trump
    ..trumpOpen = trumpOpen
    ..indicator = indicator
    ..shownIndicator = shownIndicator
    ..stake = stake
    ..pairSeat = pairSeat
    ..leader = leader
    ..mustTrump = mustTrump
    ..trick = List.of(trick)
    ..lastTrick = lastTrick
    ..tricks = List.of(tricks)
    ..lastWinner = lastWinner
    ..tricksDone = tricksDone
    ..points = List.of(points)
    ..playedMask = playedMask
    ..voids = List.of(voids);

  Map<String, dynamic> toJson() => {
    'v': 1,
    'target': target,
    'rules': rules.toJson(),
    'scores': scores,
    'dealer': dealer,
    'handNo': handNo,
    'phase': phase.name,
    'voidReason': voidReason?.name,
    'history': [for (final h in history) h.toJson()],
    'hands': [
      for (final h in hands) [for (final c in h) c.id],
    ],
    'stock': [for (final c in stock) c.id],
    'actor': actor,
    'bid': bid,
    'holder': holder,
    'challenger': challenger,
    'entered': _entered,
    'calls': calls,
    'bidder': bidder,
    'goal': goal,
    'trump': trump?.name,
    'trumpOpen': trumpOpen,
    'indicator': indicator?.id,
    'shownIndicator': shownIndicator?.id,
    'stake': stake,
    'pairSeat': pairSeat,
    'leader': leader,
    'mustTrump': mustTrump,
    'trick': [for (final p in trick) p.toJson()],
    'lastTrick': [for (final p in lastTrick) p.toJson()],
    'tricks': [
      for (final t in tricks) [for (final p in t) p.toJson()],
    ],
    'lastWinner': lastWinner,
    'tricksDone': tricksDone,
    'points': points,
    'playedMask': playedMask,
    'voids': voids,
  };

  factory Game.fromJson(Map<String, dynamic> j) {
    if (j['v'] != 1) throw const FormatException('Unknown save version');
    List<int> ints(String k) => (j[k] as List).cast<int>().toList();
    List<PlayingCard> cards(Object? l) => [
      for (final id in l! as List) PlayingCard(id as int),
    ];
    PlayingCard? card(String k) =>
        j[k] == null ? null : PlayingCard(j[k] as int);
    List<Play> plays(String k) => [
      for (final p in j[k] as List) Play.fromJson(p as List),
    ];
    return Game._(
        j['target'] as int,
        // Matches saved by version 1.0 have no rules or trick list.
        j['rules'] == null ? const Rules() : Rules.fromJson(j['rules'] as List),
        Random(),
      )
      ..scores = ints('scores')
      ..dealer = j['dealer'] as int
      ..handNo = j['handNo'] as int
      ..phase = Phase.values.byName(j['phase'] as String)
      ..voidReason = j['voidReason'] == null
          ? null
          : VoidReason.values.byName(j['voidReason'] as String)
      ..history = [
        for (final h in j['history'] as List) HandResult.fromJson(h as List),
      ]
      ..hands = [for (final h in j['hands'] as List) cards(h)]
      ..stock = cards(j['stock'])
      ..actor = j['actor'] as int
      ..bid = j['bid'] as int
      ..holder = j['holder'] as int
      ..challenger = j['challenger'] as int
      .._entered = j['entered'] as int
      ..calls = ints('calls')
      ..bidder = j['bidder'] as int
      ..goal = j['goal'] as int
      ..trump = j['trump'] == null
          ? null
          : Suit.values.byName(j['trump'] as String)
      ..trumpOpen = j['trumpOpen'] as bool
      ..indicator = card('indicator')
      ..shownIndicator = card('shownIndicator')
      ..stake = j['stake'] as int
      ..pairSeat = j['pairSeat'] as int
      ..leader = j['leader'] as int
      ..mustTrump = j['mustTrump'] as bool
      ..trick = plays('trick')
      ..lastTrick = plays('lastTrick')
      ..tricks = [
        for (final t in j['tricks'] as List? ?? const [])
          [for (final p in t as List) Play.fromJson(p as List)],
      ]
      ..lastWinner = j['lastWinner'] as int
      ..tricksDone = j['tricksDone'] as int
      ..points = ints('points')
      ..playedMask = j['playedMask'] as int
      ..voids = ints('voids');
  }
}
