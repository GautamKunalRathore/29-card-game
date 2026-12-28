/// Suits in the order they are sorted in a hand (black/red alternating).
enum Suit {
  spades('Spades'),
  hearts('Hearts'),
  clubs('Clubs'),
  diamonds('Diamonds');

  const Suit(this.label);
  final String label;
  bool get isRed => this == hearts || this == diamonds;
}

/// One of the 32 cards in a 29 deck, packed as `suit * 8 + strength`.
///
/// Strength runs 7, 8, Q, K, 10, A, 9, J from weakest to strongest.
extension type const PlayingCard(int id) {
  PlayingCard.of(Suit suit, int strength) : id = suit.index * 8 + strength;

  /// Parses codes such as `JS`, `10D`, `7H`.
  factory PlayingCard.parse(String code) {
    final suit = 'SHCD'.indexOf(code[code.length - 1]);
    final strength = _ranks.indexOf(code.substring(0, code.length - 1));
    if (suit < 0 || strength < 0) throw ArgumentError('Bad card: $code');
    return PlayingCard(suit * 8 + strength);
  }

  static const _ranks = ['7', '8', 'Q', 'K', '10', 'A', '9', 'J'];
  static const _points = [0, 0, 0, 0, 1, 1, 2, 3];
  static const queen = 2, king = 3, jack = 7;

  /// Stands for a card that somebody may not see.
  static const hidden = PlayingCard(-1);

  static List<PlayingCard> get deck => [
    for (var i = 0; i < 32; i++) PlayingCard(i),
  ];

  Suit get suit => Suit.values[id >> 3];
  int get strength => id & 7;
  int get points => _points[id & 7];
  String get rank => _ranks[id & 7];
  int get bit => 1 << id;
  String get code => '$rank${'SHCD'[id >> 3]}';
  String get spoken {
    final name = switch (rank) {
      'J' => 'Jack',
      'Q' => 'Queen',
      'K' => 'King',
      'A' => 'Ace',
      _ => rank,
    };
    return '$name of ${suit.label}';
  }

  /// Hand order: by suit, strongest first.
  static int compare(PlayingCard a, PlayingCard b) {
    final s = (a.id >> 3) - (b.id >> 3);
    return s != 0 ? s : b.strength - a.strength;
  }
}
