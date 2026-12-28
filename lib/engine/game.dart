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
  single,
  playing,
  voided,
  handOver,
  matchOver,
}

/// Why a hand is not played, or does not count.
enum VoidReason {
  allPassed,
  fourJacks,
  noTrumps,
  neverOpened,

  /// Someone was dealt no J, 9, A or 10 at all.
  noPoints,

  /// The seventh card became trump, but the bidder has no point card in it.
  noTrumpPoint,
}

/// When a hand without a single point is thrown in.
enum MinPoints {
  off('Off'),
  firstFour('First 4 cards'),
  allEight('All 8 cards');

  const MinPoints(this.label);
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
    this.lastTrickPoint = true,
    this.seventh = true,
    this.single = true,
    this.highBids = false,
    this.halfPenalty = true,
    this.minPoints = MinPoints.allEight,
    this.trumpWaits = false,
    this.sweep = true,
  });

  /// King and Queen of trump move the target by four.
  final bool pair;
  final bool doubling;

  /// If the first three pass, the dealer plays at 16 instead of a redeal.
  final bool dealerMustBid;

  /// The last trick is worth one more point, making 29.
  final bool lastTrickPoint;

  /// The bidder may let their seventh card decide the trump suit.
  final bool seventh;

  /// Anyone may play alone, without trump, to win every trick.
  final bool single;

  /// Bids of [highBid] or more start at a stake of two.
  final bool highBids;

  /// Taking less than half the bid doubles the loss.
  final bool halfPenalty;

  /// Every player needs at least one point, and a bidder who left trump to
  /// their seventh card needs one in that suit. Otherwise the cards are
  /// shuffled again.
  final MinPoints minPoints;

  /// The bidder may not lead trump before it is open, unless they hold
  /// nothing else.
  final bool trumpWaits;

  /// Bidders who take every trick win double.
  final bool sweep;

  static const highBid = 21;

  Rules copyWith({
    bool? pair,
    bool? doubling,
    bool? dealerMustBid,
    bool? lastTrickPoint,
    bool? seventh,
    bool? single,
    bool? highBids,
    bool? halfPenalty,
    MinPoints? minPoints,
    bool? trumpWaits,
    bool? sweep,
  }) => Rules(
    pair: pair ?? this.pair,
    doubling: doubling ?? this.doubling,
    dealerMustBid: dealerMustBid ?? this.dealerMustBid,
    lastTrickPoint: lastTrickPoint ?? this.lastTrickPoint,
    seventh: seventh ?? this.seventh,
    single: single ?? this.single,
    highBids: highBids ?? this.highBids,
    halfPenalty: halfPenalty ?? this.halfPenalty,
    minPoints: minPoints ?? this.minPoints,
    trumpWaits: trumpWaits ?? this.trumpWaits,
    sweep: sweep ?? this.sweep,
  );

  List<Object> toJson() => [
    pair,
    doubling,
    dealerMustBid,
    lastTrickPoint,
    seventh,
    single,
    highBids,
    halfPenalty,
    minPoints.index,
    trumpWaits,
    sweep,
  ];

  static Rules fromJson(List<dynamic> j) {
    // Matches saved before version 1.3 have only the first four, those of
    // version 1.3 the first eight and those of 1.4 the first ten. They go on
    // with the rules they were started with.
    bool at(int i, {bool fallback = false}) =>
        i < j.length ? j[i] as bool : fallback;
    return Rules(
      pair: at(0),
      doubling: at(1),
      dealerMustBid: at(2),
      lastTrickPoint: at(3),
      seventh: at(4, fallback: true),
      single: at(5, fallback: true),
      highBids: at(6),
      halfPenalty: at(7),
      minPoints: j.length > 8
          ? MinPoints.values[j[8] as int]
          : MinPoints.firstFour,
      trumpWaits: at(9),
      sweep: at(10),
    );
  }
}

/// What a player gets by closing the round before all cards are played.
class Closing {
  const Closing({
    required this.points,
    required this.delta,
    this.waives = false,
    this.rest = false,
  });

  /// Points the bidding team ends up with.
  final int points;

  /// Game points for the bidding team.
  final int delta;

  /// Whether the player who closes gives up a chance to do better: a double
  /// win for every trick, or a double loss for less than half the bid.
  final bool waives;

  /// Whether the player who closes wins every trick from here on.
  final bool rest;

  bool get made => delta > 0;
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
    this.single = false,
    this.closed = false,
    this.stake = 0,
  });

  final int hand, bidder, bid, goal;

  /// Points taken by the bidding team.
  final int points;

  /// Whether [bidder] played alone. Then [goal] and [points] count tricks.
  final bool single;

  /// Game points added to the bidding team (negative when the bid failed).
  final int delta;
  final List<int> scores;

  /// Whether somebody closed the round before all cards were played.
  final bool closed;

  /// What the hand was played for, or 0 in matches saved before version 1.5.
  final int stake;

  bool get made => delta > 0;

  /// Won double by taking every trick.
  bool get swept => _double && made;

  /// Lost double by taking less than half the bid.
  bool get heavy => _double && !made;
  bool get _double => !single && stake > 0 && delta.abs() > stake;

  /// The same result with the seats turned round by [turn].
  HandResult turned(int Function(int) turn, List<int> scores) => HandResult(
    hand: hand,
    bidder: turn(bidder),
    bid: bid,
    goal: goal,
    points: points,
    delta: delta,
    scores: scores,
    single: single,
    closed: closed,
    stake: stake,
  );

  List<Object> toJson() => [
    hand,
    bidder,
    bid,
    goal,
    points,
    delta,
    scores,
    single,
    closed,
    stake,
  ];
  static HandResult fromJson(List<dynamic> j) => HandResult(
    hand: j[0] as int,
    bidder: j[1] as int,
    bid: j[2] as int,
    goal: j[3] as int,
    points: j[4] as int,
    delta: j[5] as int,
    scores: (j[6] as List).cast<int>(),
    single: j.length > 7 && j[7] as bool,
    closed: j.length > 8 && j[8] as bool,
    stake: j.length > 9 ? j[9] as int : 0,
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

  static const minBid = 16, pairShift = 4, singlePoints = 3;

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

  /// Whose cards are the reason, or -1.
  int voidSeat = -1;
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

  /// Whether the bidder's seventh card decides the trump suit.
  bool seventh = false;

  /// That seventh card while it lies face down, otherwise null.
  PlayingCard? indicator;

  /// The seventh card after it was shown. Everyone knows who holds it.
  PlayingCard? shownIndicator;
  int stake = 1;
  int pairSeat = -1;

  /// Who plays alone in this hand, or -1.
  int soloist = -1;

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
    holder = challenger = bidder = pairSeat = soloist = lastWinner = -1;
    voidSeat = -1;
    calls = [0, 0, 0, 0];
    goal = 0;
    trump = indicator = shownIndicator = null;
    trumpOpen = mustTrump = seventh = false;
    stake = 1;
    trick = [];
    lastTrick = [];
    tricks = [];
    tricksDone = playedMask = 0;
    points = [0, 0];
    voids = [0, 0, 0, 0];
    actor = nextSeat(dealer);
    _entered = 1;
    if (rules.minPoints == MinPoints.firstFour) _checkPoints();
  }

  /// Whether the cards were thrown in before anyone could bid.
  bool get misdeal => voidReason == VoidReason.noPoints && stock.isNotEmpty;

  void nextHand() {
    _require(phase == Phase.handOver || phase == Phase.voided, 'Hand not over');
    if (phase == Phase.handOver) handNo++;
    // After a misdeal the same player shuffles and deals again.
    if (!misdeal) dealer = nextSeat(dealer);
    _deal();
  }

  /// Throws the cards in if somebody has none worth a point.
  void _checkPoints() {
    for (var i = 1; i <= 4; i++) {
      final seat = (dealer + i) % 4;
      if (owned(seat).every((c) => c.points == 0)) {
        return _void(VoidReason.noPoints, seat);
      }
    }
  }

  void _void(VoidReason reason, [int seat = -1]) {
    voidReason = reason;
    voidSeat = seat;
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

  /// Picks [suit] in secret. The bidder keeps all their cards.
  void chooseTrump(Suit suit) {
    _require(phase == Phase.chooseTrump, 'Not the time to choose trump');
    trump = suit;
    _trumpChosen();
  }

  /// Leaves the trump suit to the bidder's seventh card, still to be dealt.
  void chooseSeventh() {
    _require(
      phase == Phase.chooseTrump && rules.seventh,
      'The seventh card cannot be used',
    );
    seventh = true;
    _trumpChosen();
  }

  void _trumpChosen() {
    if (rules.highBids && bid >= Rules.highBid) stake = 2;
    if (!rules.doubling) return _dealRest();
    phase = Phase.doubling;
    actor = nextSeat(bidder);
  }

  void answerDouble(bool yes) {
    _require(phase == Phase.doubling, 'Cannot double now');
    if (yes) {
      stake *= 2;
      // A high bid that is doubled is already at the limit.
      if (stake == 4) return _dealRest();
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
    // Four cards were dealt before, so the third of these is the seventh.
    if (seventh) {
      indicator = stock[bidder * 4 + 2];
      trump = indicator!.suit;
    }
    for (var s = 0; s < 4; s++) {
      hands[s]
        ..addAll(stock.sublist(s * 4, s * 4 + 4))
        ..sort(PlayingCard.compare);
    }
    if (seventh) hands[bidder].remove(indicator);
    stock = [];
    for (var s = 0; s < 4; s++) {
      if (owned(s).where((c) => c.strength == PlayingCard.jack).length == 4) {
        return _void(VoidReason.fourJacks, s);
      }
    }
    final defenders = [...hands[nextSeat(bidder)], ...hands[(bidder + 3) % 4]];
    if (!defenders.any((c) => c.suit == trump)) {
      return _void(VoidReason.noTrumps);
    }
    if (rules.minPoints != MinPoints.off) {
      _checkPoints();
      if (phase == Phase.voided) return;
      if (seventh && !hasTrumpPoint) {
        return _void(VoidReason.noTrumpPoint, bidder);
      }
    }
    leader = nextSeat(dealer);
    if (rules.single) {
      phase = Phase.single;
      // The leader is asked last, and may answer by simply leading a card.
      actor = nextSeat(leader);
    } else {
      phase = Phase.playing;
      actor = leader;
    }
  }

  /// Whether the bidder owns a point card of the trump suit.
  bool get hasTrumpPoint =>
      owned(bidder).any((c) => c.suit == trump && c.points > 0);

  /// Whether a trump suit has been settled in this hand. Everybody knows that
  /// much, even while the suit itself is a secret.
  bool get trumpChosen =>
      bidder >= 0 && soloist < 0 && phase.index > Phase.chooseTrump.index;

  // ------------------------------------------------------------ single hand

  /// Whether some card of [seat] could lose a trick with that player leading
  /// and no trump. A hand that is certain to win them all may not go single.
  bool hasWeakCard(int seat) {
    final mine = owned(seat);
    for (final suit in Suit.values) {
      final held = [
        for (final c in mine)
          if (c.suit == suit) c.strength,
      ]..sort((a, b) => b - a);
      final top = _unbeatable(held);
      if (top < held.length && 8 - held.length > top) return true;
    }
    return false;
  }

  /// Whether to ask [seat] about playing single. Without a Jack nobody can win
  /// every trick, so then the question is left out.
  bool worthSingle(int seat) =>
      hasWeakCard(seat) &&
      owned(seat).any((c) => c.strength == PlayingCard.jack);

  /// How many cards of [seat] win for certain when led from the top.
  int sureTricks(int seat) {
    final mine = owned(seat);
    var sure = 0;
    for (final suit in Suit.values) {
      final held = [
        for (final c in mine)
          if (c.suit == suit) c.strength,
      ]..sort((a, b) => b - a);
      final top = _unbeatable(held);
      sure += 8 - held.length <= top ? held.length : top;
    }
    return sure;
  }

  /// Length of the unbroken run from the Jack down in sorted [strengths].
  static int _unbeatable(List<int> strengths) {
    var n = 0;
    while (n < strengths.length && strengths[n] == PlayingCard.jack - n) {
      n++;
    }
    return n;
  }

  void answerSingle(bool yes) {
    _require(phase == Phase.single, 'Too late to play single');
    if (yes) {
      _require(hasWeakCard(actor), 'Single needs a card that could lose');
      if (indicator != null) {
        hands[bidder]
          ..add(indicator!)
          ..sort(PlayingCard.compare);
      }
      indicator = trump = null;
      seventh = false;
      stake = 1;
      soloist = leader = actor;
      phase = Phase.playing;
    } else if (actor == leader) {
      phase = Phase.playing;
    } else {
      actor = nextSeat(actor);
    }
  }

  /// The soloist's partner, who puts their cards down, or -1.
  int get sittingOut => soloist < 0 ? -1 : (soloist + 2) % 4;

  int _following(int seat) {
    final next = nextSeat(seat);
    return next == sittingOut ? nextSeat(next) : next;
  }

  /// All cards a seat owns, including its face-down seventh card.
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
      soloist < 0 &&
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
    if (indicator case final card?) {
      shownIndicator = card;
      hands[bidder]
        ..add(card)
        ..sort(PlayingCard.compare);
      // It may belong to a suit the bidder seemed to be out of.
      voids[bidder] &= ~(1 << trump!.index);
      indicator = null;
    }
  }

  List<PlayingCard> get legalCards {
    final leading = phase == Phase.single && actor == leader;
    if (phase != Phase.playing && !leading) return const [];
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
    if (leadingSecretTrump) {
      return [
        for (final c in hand)
          if (c.suit != trump) c,
      ];
    }
    return List.of(hand);
  }

  /// Whether [Rules.trumpWaits] keeps the bidder from leading trump now.
  bool get leadingSecretTrump =>
      rules.trumpWaits &&
      actor == bidder &&
      soloist < 0 &&
      trick.isEmpty &&
      !trumpOpen &&
      _has(actor, trump!) &&
      hands[actor].any((c) => c.suit != trump);

  void play(PlayingCard card) {
    _require(legalCards.contains(card), 'Illegal card');
    if (phase == Phase.single) answerSingle(false);
    // A pair is worth showing in any case, so forgetting it costs nothing.
    if (isPairCard(card) && canShowPair) showPair();
    final led = ledSuit;
    if (led != null && card.suit != led) voids[actor] |= 1 << led.index;
    if (mustTrump && card.suit != trump) voids[actor] |= 1 << trump!.index;
    hands[actor].remove(card);
    trick.add(Play(actor, card, trumpOpen));
    playedMask |= card.bit;
    mustTrump = false;
    if (trick.length < (soloist < 0 ? 4 : 3)) {
      actor = _following(actor);
    } else {
      _finishTrick();
    }
    // When the seventh card is the bidder's last card, it opens by itself.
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
    leader = actor = winner;
    if (soloist >= 0) {
      // One lost trick settles it.
      if (winner != soloist || tricksDone == 8) _finishSingle();
      return;
    }
    if (tricksDone == 8 && rules.lastTrickPoint) points[teamOf(winner)]++;
    if (tricksDone == 8) _finishHand();
  }

  // ------------------------------------------------------------------- pair

  /// Whether [card] is the King or Queen of trump.
  bool isPairCard(PlayingCard card) =>
      card.suit == trump &&
      (card.strength == PlayingCard.king || card.strength == PlayingCard.queen);

  /// Whether [seat] still holds both King and Queen of trump.
  bool holdsPair(int seat) => hands[seat].where(isPairCard).length == 2;

  /// What the bidders would need if [team] showed the pair now.
  int goalWithPair(int team) => team == teamOf(bidder)
      ? max(minBid, goal - pairShift)
      : min(maxBid, goal + pairShift);

  /// Whether the player to act may put King and Queen of trump on the table.
  /// Trump must be open, their side must have won a round since, and it must
  /// still change what the bidders need.
  bool get canShowPair =>
      phase == Phase.playing &&
      rules.pair &&
      soloist < 0 &&
      trumpOpen &&
      pairSeat < 0 &&
      holdsPair(actor) &&
      goalWithPair(teamOf(actor)) != goal &&
      tricks.any(
        (t) => t.last.trumpActive && teamOf(winning(t).seat) == teamOf(actor),
      );

  void showPair() {
    _require(canShowPair, 'There is no pair to show');
    goal = goalWithPair(teamOf(actor));
    pairSeat = actor;
  }

  void _finishHand() {
    if (!trumpOpen) return _void(VoidReason.neverOpened);
    final taken = points[teamOf(bidder)];
    final win = canSweep ? stake * 2 : stake;
    final loss = rules.halfPenalty && taken * 2 < bid ? stake * 2 : stake;
    _record(bidder, bid, goal, taken, taken >= goal ? win : -loss);
  }

  /// Whether the bidders have taken every trick so far, and win double if
  /// they go on like that.
  bool get canSweep =>
      rules.sweep &&
      bidder >= 0 &&
      soloist < 0 &&
      tricks.every((t) => teamOf(winning(t).seat) == teamOf(bidder));

  // ---------------------------------------------------------------- closing

  /// What the player to act gets by closing the round now, or null while the
  /// rest of the cards could still change the result.
  ///
  /// It depends only on what that player can see, so being able to close says
  /// nothing about hidden cards, and guests work it out like the host does.
  Closing? get closing {
    // The last card of each player is played faster than it is given up.
    if (phase != Phase.playing || soloist >= 0) return null;
    if (!trumpOpen || tricksDone > 6) return null;
    final team = teamOf(bidder), bidding = teamOf(actor) == team;
    final open = maxBid - points[0] - points[1];
    final rest = _takesTheRest;
    final least = points[team] + (rest && bidding ? open : 0);
    final most = points[team] + (rest && !bidding ? 0 : open);
    Closing end(int delta, {bool waives = false}) =>
        Closing(points: least, delta: delta, waives: waives, rest: rest);

    final raised = pairPossible(1 - team, actor)
        ? goalWithPair(1 - team)
        : goal;
    if (least >= raised) {
      if (!canSweep || rest && !bidding) return end(stake);
      if (rest) return end(stake * 2);
      // Only the bidders may give up their own chance of every trick.
      return bidding ? end(stake, waives: true) : null;
    }
    final lowered = pairPossible(team, actor) ? goalWithPair(team) : goal;
    if (most < lowered) {
      if (!rules.halfPenalty || least * 2 >= bid) return end(-stake);
      if (most * 2 < bid) return end(-stake * 2);
      // Here it is the defenders who could still get more.
      return bidding ? null : end(-stake, waives: true);
    }
    return null;
  }

  /// Whether the player to act leads and wins every trick from here on,
  /// whoever holds the cards they cannot see.
  bool get _takesTheRest {
    if (trick.isNotEmpty) return false;
    final mine = hands[actor];
    final unseen = [
      for (final c in PlayingCard.deck)
        if (playedMask & c.bit == 0 && !mine.contains(c)) c,
    ];
    final trumpsOut = unseen.any((c) => c.suit == trump);
    return mine.every(
      (card) =>
          (card.suit == trump || !trumpsOut) &&
          !unseen.any((c) => c.suit == card.suit && c.strength > card.strength),
    );
  }

  /// Whether, for all that [viewer] knows, [team] could still show the pair
  /// and change what the bidders need.
  bool pairPossible(int team, int viewer) {
    if (!rules.pair || pairSeat >= 0 || goalWithPair(team) == goal) {
      return false;
    }
    if (!trumpOpen) return true;
    final pair = [
      PlayingCard.of(trump!, PlayingCard.king),
      PlayingCard.of(trump!, PlayingCard.queen),
    ];
    if (pair.any((c) => playedMask & c.bit != 0)) return false;
    final mine = hands[viewer].where(isPairCard).length;
    if (mine > 0) return mine == 2 && teamOf(viewer) == team;
    final bidderHasOne =
        shownIndicator != null && pair.contains(shownIndicator);
    return [0, 1, 2, 3].any(
      (seat) =>
          seat != viewer &&
          teamOf(seat) == team &&
          hands[seat].length > 1 &&
          voids[seat] & (1 << trump!.index) == 0 &&
          (!bidderHasOne || seat == bidder),
    );
  }

  /// Ends the hand here with the result that is already certain.
  void closeRound() {
    final result = closing;
    _require(result != null, 'The round can still go either way');
    // Cards of an unfinished trick count as not played.
    for (final p in trick) {
      hands[p.seat]
        ..add(p.card)
        ..sort(PlayingCard.compare);
      playedMask &= ~p.card.bit;
    }
    trick = [];
    mustTrump = false;
    points[teamOf(bidder)] = result!.points;
    _record(bidder, bid, goal, result.points, result.delta, closed: true);
  }

  void _finishSingle() {
    final won = tricks.where((t) => winning(t).seat == soloist).length;
    final delta = won == 8 ? singlePoints : -singlePoints;
    _record(soloist, 8, 8, won, delta);
  }

  void _record(
    int seat,
    int bid,
    int goal,
    int taken,
    int delta, {
    bool closed = false,
  }) {
    final team = teamOf(seat);
    scores[team] = (scores[team] + delta).clamp(-target, target);
    history.add(
      HandResult(
        hand: handNo,
        bidder: seat,
        bid: bid,
        goal: goal,
        points: taken,
        delta: delta,
        scores: List.of(scores),
        single: soloist >= 0,
        closed: closed,
        stake: stake,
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
    ..voidSeat = voidSeat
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
    ..seventh = seventh
    ..indicator = indicator
    ..shownIndicator = shownIndicator
    ..stake = stake
    ..pairSeat = pairSeat
    ..soloist = soloist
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

  /// The match as [seat] may see it, turned round so that this player is
  /// seat 0. Cards and trumps they cannot know are blanked out, so nothing
  /// secret is in it.
  Game view(int seat) {
    int turn(int s) => s < 0 ? s : (s - seat) & 3;
    List<T> bySeat<T>(List<T> l) => [
      for (var i = 0; i < 4; i++) l[(seat + i) % 4],
    ];
    List<T> byTeam<T>(List<T> l) => [l[teamOf(seat)], l[1 - teamOf(seat)]];
    List<Play> plays(List<Play> l) => [
      for (final p in l) Play(turn(p.seat), p.card, p.trumpActive),
    ];
    List<PlayingCard> cover(List<PlayingCard> l) =>
        List.filled(l.length, PlayingCard.hidden, growable: true);

    final over = actor < 0;
    final knowsTrump = over || trumpOpen || seat == bidder;
    return copy(Random())
      ..dealer = turn(dealer)
      ..actor = turn(actor)
      ..holder = turn(holder)
      ..challenger = turn(challenger)
      ..bidder = turn(bidder)
      ..pairSeat = turn(pairSeat)
      ..soloist = turn(soloist)
      ..leader = turn(leader)
      ..lastWinner = turn(lastWinner)
      ..voidSeat = turn(voidSeat)
      ..scores = byTeam(scores)
      ..points = byTeam(points)
      ..calls = bySeat(calls)
      ..voids = bySeat(voids)
      ..hands = bySeat([
        for (var s = 0; s < 4; s++)
          s == seat || over ? List.of(hands[s]) : cover(hands[s]),
      ])
      ..stock = cover(stock)
      ..trump = knowsTrump ? trump : null
      ..indicator = indicator == null || knowsTrump
          ? indicator
          : PlayingCard.hidden
      ..trick = plays(trick)
      ..lastTrick = plays(lastTrick)
      ..tricks = [for (final t in tricks) plays(t)]
      ..history = [for (final h in history) h.turned(turn, byTeam(h.scores))];
  }

  Map<String, dynamic> toJson() => {
    'v': 1,
    'target': target,
    'rules': rules.toJson(),
    'scores': scores,
    'dealer': dealer,
    'handNo': handNo,
    'phase': phase.name,
    'voidReason': voidReason?.name,
    'voidSeat': voidSeat,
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
    'seventh': seventh,
    'indicator': indicator?.id,
    'shownIndicator': shownIndicator?.id,
    'stake': stake,
    'pairSeat': pairSeat,
    'soloist': soloist,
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
    final g =
        Game._(
            j['target'] as int,
            // Matches saved by version 1.0 have no rules or trick list.
            j['rules'] == null
                ? Rules.fromJson(const [true, true, false, false])
                : Rules.fromJson(j['rules'] as List),
            Random(),
          )
          ..scores = ints('scores')
          ..dealer = j['dealer'] as int
          ..handNo = j['handNo'] as int
          ..phase = Phase.values.byName(j['phase'] as String)
          ..voidReason = j['voidReason'] == null
              ? null
              : VoidReason.values.byName(j['voidReason'] as String)
          ..voidSeat = j['voidSeat'] as int? ?? -1
          ..history = [
            for (final h in j['history'] as List)
              HandResult.fromJson(h as List),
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
          ..seventh = j['seventh'] as bool? ?? j['indicator'] != null
          ..indicator = card('indicator')
          ..shownIndicator = card('shownIndicator')
          ..stake = j['stake'] as int
          ..pairSeat = j['pairSeat'] as int
          ..soloist = j['soloist'] as int? ?? -1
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
    // Until version 1.2 the bidder hid a card of their own. Before the second
    // deal it goes back to their hand, and later on it counts as the seventh.
    if (j['seventh'] == null && g.stock.isNotEmpty && g.indicator != null) {
      g.hands[g.bidder]
        ..add(g.indicator!)
        ..sort(PlayingCard.compare);
      g
        ..indicator = null
        ..seventh = false;
    }
    return g;
  }
}
