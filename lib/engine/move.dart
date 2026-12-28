import 'cards.dart';
import 'game.dart';

/// Everything a player can decide.
enum Act {
  bid,
  match,
  pass,
  trump,
  seventh,
  double_,
  redouble,
  single,
  open,
  pair,
  play,
  close,
}

/// One decision, in a form that can be sent to another phone.
class Move {
  const Move._(this.act, [this.value = 0]);

  const Move.bid(int amount) : this._(Act.bid, amount);
  const Move.match() : this._(Act.match);
  const Move.pass() : this._(Act.pass);
  Move.trump(Suit suit) : this._(Act.trump, suit.index);
  const Move.seventh() : this._(Act.seventh);
  const Move.double_({required bool yes}) : this._(Act.double_, yes ? 1 : 0);
  const Move.redouble({required bool yes}) : this._(Act.redouble, yes ? 1 : 0);
  const Move.single({required bool yes}) : this._(Act.single, yes ? 1 : 0);
  const Move.open() : this._(Act.open);
  const Move.pair() : this._(Act.pair);
  const Move.play(PlayingCard card) : this._(Act.play, card as int);
  const Move.close() : this._(Act.close);

  final Act act;

  /// The amount, suit, card or answer, depending on [act].
  final int value;

  bool get yes => value == 1;
  Suit get suit => Suit.values[value];
  PlayingCard get card => PlayingCard(value);

  /// Makes this move for whoever must act in [g]. Throws [IllegalMove],
  /// leaving [g] unchanged, if the rules do not allow it.
  void apply(Game g) => switch (act) {
    Act.bid => g.placeBid(value),
    Act.match => g.matchBid(),
    Act.pass => g.pass(),
    Act.trump => g.chooseTrump(suit),
    Act.seventh => g.chooseSeventh(),
    Act.double_ => g.answerDouble(yes),
    Act.redouble => g.answerRedouble(yes),
    Act.single => g.answerSingle(yes),
    Act.open => g.revealTrump(),
    Act.pair => g.showPair(),
    Act.play => g.play(card),
    Act.close => g.closeRound(),
  };

  List<int> toJson() => [act.index, value];

  /// Reads a move sent by another phone, which may be anything at all.
  static Move fromJson(Object? json) {
    if (json case [final int act, final int value]
        when act >= 0 && act < Act.values.length) {
      final kind = Act.values[act];
      final top = switch (kind) {
        Act.bid => 29,
        Act.trump => 3,
        Act.play => 31,
        _ => 1,
      };
      if (value >= 0 && value <= top) return Move._(kind, value);
    }
    throw const FormatException('Not a move');
  }

  @override
  bool operator ==(Object other) =>
      other is Move && other.act == act && other.value == value;
  @override
  int get hashCode => Object.hash(act, value);
  @override
  String toString() => 'Move(${act.name}, $value)';
}
