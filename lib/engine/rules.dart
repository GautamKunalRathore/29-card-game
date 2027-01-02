/// When a hand without a single point is thrown in.
enum MinPoints {
  off('Off'),
  firstFour('First 4 cards'),
  allEight('All 8 cards');

  const MinPoints(this.label);
  final String label;
}

/// What a bidder who left trump to their seventh card needs in that suit.
enum SeventhPoint {
  off('Nothing'),
  any('1 point'),
  another('1 more point');

  const SeventhPoint(this.label);
  final String label;
}

/// House rules, which differ from table to table and from region to region.
/// The defaults are what this app calls the usual rules.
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
    this.minBid = 16,
    this.oneTurn = false,
    this.sameDealer = false,
    this.fourJacks = true,
    this.needTrumps = true,
    this.clockwise = false,
    this.seventhPoint = SeventhPoint.any,
    this.openerTrumps = true,
    this.singlePoints = 3,
    this.halfOfGoal = false,
    this.oneMore = false,
    this.lastOpens = true,
    this.pairWaits = false,
  });

  /// King and Queen of trump move the target by four.
  final bool pair;
  final bool doubling;

  /// If the first three pass, the dealer plays at [minBid] instead of a
  /// redeal.
  final bool dealerMustBid;

  /// The last trick is worth one more point, making 29.
  final bool lastTrickPoint;

  /// The bidder may let their seventh card decide the trump suit.
  final bool seventh;

  /// Anyone may play alone, without trump, to win every trick.
  final bool single;

  /// Bids of [highBid] or more start at a stake of two.
  final bool highBids;

  /// Taking less than half the bid costs more.
  final bool halfPenalty;

  /// Every player needs at least one point. Otherwise the cards are thrown in.
  final MinPoints minPoints;

  /// The bidder may not lead trump before it is open, unless they hold
  /// nothing else.
  final bool trumpWaits;

  /// Bidders who take every trick win more.
  final bool sweep;

  /// The lowest bid. A pair cannot bring the bid below it either.
  final int minBid;

  /// Everybody bids or passes once, and nobody may match.
  final bool oneTurn;

  /// Whoever dealt cards that were thrown in deals again.
  final bool sameDealer;

  /// The cards are thrown in if one player holds all four Jacks.
  final bool fourJacks;

  /// The cards are thrown in if the defenders have no trumps.
  final bool needTrumps;

  /// Deal, bids and play go to the left. This changes only how the table
  /// looks: seat 1 is always next.
  final bool clockwise;

  /// What a bidder needs whose seventh card became trump.
  final SeventhPoint seventhPoint;

  /// Whoever opens trump has to play one, if they can.
  final bool openerTrumps;

  /// What a single hand wins or costs.
  final int singlePoints;

  /// Half is measured on the bid after a pair, not on the first one.
  final bool halfOfGoal;

  /// [sweep] and [halfPenalty] add one point instead of doubling.
  final bool oneMore;

  /// Trump nobody asked for is opened for the last trick. Otherwise such a
  /// hand is cancelled.
  final bool lastOpens;

  /// A pair is shown once its side has won a round after trump was opened,
  /// instead of together with trump.
  final bool pairWaits;

  static const highBid = 21;

  /// Where [seat] is at the table: 0 is you, 1 right, 2 opposite, 3 left.
  /// Seats are numbered in the order of play.
  int place(int seat) => clockwise ? (4 - seat) % 4 : seat;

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
    int? minBid,
    bool? oneTurn,
    bool? sameDealer,
    bool? fourJacks,
    bool? needTrumps,
    bool? clockwise,
    SeventhPoint? seventhPoint,
    bool? openerTrumps,
    int? singlePoints,
    bool? halfOfGoal,
    bool? oneMore,
    bool? lastOpens,
    bool? pairWaits,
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
    minBid: minBid ?? this.minBid,
    oneTurn: oneTurn ?? this.oneTurn,
    sameDealer: sameDealer ?? this.sameDealer,
    fourJacks: fourJacks ?? this.fourJacks,
    needTrumps: needTrumps ?? this.needTrumps,
    clockwise: clockwise ?? this.clockwise,
    seventhPoint: seventhPoint ?? this.seventhPoint,
    openerTrumps: openerTrumps ?? this.openerTrumps,
    singlePoints: singlePoints ?? this.singlePoints,
    halfOfGoal: halfOfGoal ?? this.halfOfGoal,
    oneMore: oneMore ?? this.oneMore,
    lastOpens: lastOpens ?? this.lastOpens,
    pairWaits: pairWaits ?? this.pairWaits,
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
    minBid,
    oneTurn,
    sameDealer,
    fourJacks,
    needTrumps,
    clockwise,
    seventhPoint.index,
    openerTrumps,
    singlePoints,
    halfOfGoal,
    oneMore,
    lastOpens,
    pairWaits,
  ];

  /// Reads the rules of a saved match. Older versions saved fewer of them,
  /// and such a match goes on the way that version played.
  static Rules fromJson(List<dynamic> j) {
    T at<T>(int i, T before) => i < j.length ? j[i] as T : before;
    final minPoints = MinPoints.values[at(8, MinPoints.firstFour.index)];
    return Rules(
      pair: j[0] as bool,
      doubling: j[1] as bool,
      dealerMustBid: j[2] as bool,
      lastTrickPoint: j[3] as bool,
      seventh: at(4, true),
      single: at(5, true),
      highBids: at(6, false),
      halfPenalty: at(7, false),
      minPoints: minPoints,
      trumpWaits: at(9, false),
      sweep: at(10, false),
      minBid: at(11, 16),
      oneTurn: at(12, false),
      sameDealer: at(13, false),
      fourJacks: at(14, true),
      needTrumps: at(15, true),
      clockwise: at(16, false),
      seventhPoint: SeventhPoint.values[at(17, seventhBefore(minPoints).index)],
      openerTrumps: at(18, true),
      singlePoints: at(19, 3),
      halfOfGoal: at(20, false),
      oneMore: at(21, false),
      // These two only make a match easier to follow, so they apply at once.
      lastOpens: at(22, true),
      pairWaits: at(23, false),
    );
  }

  /// Until version 1.5 one switch stood for both checks.
  static SeventhPoint seventhBefore(MinPoints minPoints) =>
      minPoints == MinPoints.off ? SeventhPoint.off : SeventhPoint.any;

  /// The preset these are, or null if somebody made their own mix.
  RulePreset? get preset {
    for (final p in RulePreset.values) {
      if (p.rules == this) return p;
    }
    return null;
  }

  String get _key => toJson().join(' ');

  @override
  bool operator ==(Object other) => other is Rules && other._key == _key;
  @override
  int get hashCode => _key.hashCode;
}

/// Starting points for house rules, after how players from there describe
/// their game (https://www.pagat.com/jass/29.html). Within a region tables
/// differ too, so every rule can still be changed.
enum RulePreset {
  usual('Usual', Rules(), 'The rules this game starts with.'),
  bangladesh(
    'Bangladesh',
    Rules(minPoints: MinPoints.firstFour, seventhPoint: SeventhPoint.another),
    'Points are checked on the first 4 cards, and a 7th card that makes trump '
        'needs another point card of its suit.',
  ),
  westBengal(
    'West Bengal',
    Rules(singlePoints: 6),
    'A single hand wins or costs 6 points.',
  ),
  uttarPradesh(
    'Uttar Pradesh',
    Rules(highBids: true),
    'Bids of 21 or more start at 2 points.',
  ),
  ruleBook(
    'Rule book',
    Rules(
      minPoints: MinPoints.off,
      seventhPoint: SeventhPoint.off,
      fourJacks: false,
      needTrumps: false,
      clockwise: true,
      minBid: 15,
      dealerMustBid: true,
      openerTrumps: false,
      lastOpens: false,
      pairWaits: true,
      lastTrickPoint: false,
      sweep: false,
      halfPenalty: false,
    ),
    'As card game websites describe it: play goes to the left, bids start at '
        '15, and there are 28 points and no extra ones.',
  );

  const RulePreset(this.label, this.rules, this.blurb);
  final String label, blurb;
  final Rules rules;
}
