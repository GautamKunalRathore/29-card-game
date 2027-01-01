import 'dart:async';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'audio.dart';
import 'engine/ai.dart';
import 'engine/cards.dart';
import 'engine/game.dart';
import 'engine/move.dart';
import 'store.dart';

/// Lets a computer player decide.
typedef Think = Future<Move> Function(
  Game game,
  Difficulty level,
  RiskStyle style,
);

/// Thinks off the UI thread so animations stay smooth.
Future<Move> thinkInBackground(Game game, Difficulty level, RiskStyle style) =>
    Isolate.run(() => Ai(level, null, style).decide(game));

Future<Move> thinkInline(Game game, Difficulty level, RiskStyle style) async =>
    Ai(level, null, style).decide(game);

/// What the four players are called, starting with you and then in the order
/// they play.
class Seats {
  const Seats([this.names = const ['You', 'Right', 'Partner', 'Left']]);

  /// A table where you play with the computer, named after where they sit.
  Seats.around(Rules rules)
    : this(
        rules.clockwise
            ? const ['You', 'Left', 'Partner', 'Right']
            : const ['You', 'Right', 'Partner', 'Left'],
      );
  final List<String> names;

  String name(int seat) => names[seat];

  /// "You bid", but "Left bids".
  String does(int seat, String verb, [String? others]) => seat == 0
      ? '${names[0]} $verb'
      : '${names[seat]} ${others ?? '${verb}s'}';
}

/// Advice for your current decision.
class Hint {
  const Hint(this.text, {this.card, this.suit});
  final String text;
  final PlayingCard? card;
  final Suit? suit;
}

/// What the table screen shows and what you can do there. You are always
/// seat 0 of [game].
abstract class TableController extends ChangeNotifier {
  TableController(
    this.game,
    this.store, {
    this.think = thinkInBackground,
    this.audio = const GameAudio(),
    this.seats = const Seats(),
  });

  static const you = 0, partner = 2;

  Game game;
  final Store store;
  final Think think;
  final GameAudio audio;
  Seats seats;

  /// The finished trick, kept on the table for a moment.
  List<Play>? resting;

  /// True while the finished trick slides to its winner.
  bool gathering = false;

  /// True while the cards are shuffled.
  bool shuffling = false;

  /// True while King and Queen of trump lie on the table to be seen.
  bool showingPair = false;

  /// True for a moment after trump was shown, so that nobody misses it.
  bool showingTrump = false;

  /// Who showed trump, or -1 if it came out by itself.
  int trumpShownBy = -1;

  /// Short announcement such as "Trump is Hearts".
  String? notice;

  /// Something that stays on screen until it is over, such as a lost link.
  String? problem;

  Hint? hint;
  bool hintLoading = false;

  /// What to show beside the cards, the most important first.
  String? get message => problem ?? notice ?? hint?.text;

  @protected
  bool disposed = false;
  Timer? _noticeTimer;

  /// Counts every change of [game], so that late answers can be told apart.
  int get turn;

  /// Whether a match goes on without you once you leave the table.
  bool get withFriends => false;

  /// Who deals the next hand if it is not you, otherwise null.
  String? get waitingToDeal => null;

  /// Whether a friend has been thinking for so long that you may let the
  /// computer make this one move for them.
  bool get waitingLong => false;
  void playForFriend() {}

  bool get _quietTable =>
      resting == null && !shuffling && !showingPair && !showingTrump;
  bool get yourTurn => game.actor == you && _quietTable;
  bool get handFinished => game.actor < 0 && _quietTable;

  /// Whether you hold King and Queen of a trump you know, and showing them
  /// would still help.
  bool get pairInWaiting =>
      game.rules.pair &&
      game.soloist < 0 &&
      (game.trumpOpen || game.trumpChosen && game.bidder == you) &&
      game.trump != null &&
      game.pairSeat < 0 &&
      game.holdsPair(you) &&
      game.goalWithPair(teamOf(you)) != game.goal;

  /// Whether to offer you a single hand.
  bool get maySingle =>
      game.phase == Phase.single && game.actor == you && game.worthSingle(you);

  /// Whether you may show trump right now.
  bool get mayShowTrump => yourTurn && game.canReveal;

  /// A tap on trump shows it to everybody if you may do that. Otherwise it
  /// tells you what there is to know about it.
  void tapTrump() {
    if (mayShowTrump) return act(const Move.open());
    announce(
      game.soloist >= 0
          ? 'A single hand has no trump'
          : game.trumpOpen
          ? 'Trump is ${game.trump!.label}'
          : game.bidder == you
          ? 'Only you know it until somebody shows it'
          : "You can show it when you can't follow suit",
    );
  }

  /// A tap on one of your cards that you may not play now tells you why.
  void tapBlocked() {
    final legal = yourTurn ? game.legalCards : const <PlayingCard>[];
    if (legal.isEmpty) return;
    final led = game.ledSuit;
    announce(
      led != null && legal.first.suit == led
          ? 'Follow suit: you have ${led.label}'
          : game.mustTrump
          ? 'You showed trump, so play one'
          : "You can't lead trump until it is shown",
    );
  }

  /// Makes one of your moves.
  void act(Move move);
  void nextHand();

  /// Another match straight away, with the settings as they are now.
  void playAgain();

  /// Asks the strongest computer player what it would do in your seat. It sees
  /// only what you can see.
  Future<void> askHint() async {
    if (!yourTurn || hintLoading) return;
    if (game.closing case final end? when !end.waives) {
      hint = const Hint('Hint: the result is certain. Close the round');
      return notifyListeners();
    }
    final asked = turn;
    hintLoading = true;
    notifyListeners();
    var now = game;
    var move = await think(now, Difficulty.hard, RiskStyle.balanced);
    if (now.phase == Phase.single && now.leader == you && !move.yes) {
      // Not worth playing single, so what to lead?
      now = now.copy(Random())..answerSingle(false);
      move = await think(now, Difficulty.hard, RiskStyle.balanced);
    }
    if (disposed) return;
    hintLoading = false;
    if (asked == turn) hint = _explain(now, move);
    notifyListeners();
  }

  Hint _explain(Game now, Move move) {
    String answer(String yes) => move.yes ? 'Hint: $yes' : 'Hint: say no';
    switch (move.act) {
      case Act.bid:
        return Hint('Hint: bid ${move.value}');
      case Act.match:
        return Hint('Hint: match ${now.bid}');
      case Act.pass:
        return const Hint('Hint: pass');
      case Act.trump:
        final suit = move.suit;
        return Hint('Hint: make ${suit.label} trump', suit: suit);
      case Act.seventh:
        return const Hint('Hint: take the 7th card');
      case Act.double_:
        return Hint(answer('double'));
      case Act.redouble:
        return Hint(answer('redouble'));
      case Act.single:
        return Hint(answer('play single'));
      case Act.open:
        final pot = now.pot;
        final ours = teamOf(now.winning(now.trick).seat) == teamOf(you);
        return Hint(
          pot == 0 || ours
              ? 'Hint: show trump'
              : 'Hint: show trump, there ${pot == 1 ? 'is 1 point' : 'are $pot points'} to win',
        );
      case Act.pair:
        return const Hint('Hint: show your pair');
      case Act.close:
        return const Hint('Hint: close the round');
      case Act.play:
        final card = move.card;
        if (now.trick.isEmpty) {
          return Hint('Hint: lead the ${card.spoken}', card: card);
        }
        final best = now.winning([
          ...now.trick,
          Play(you, card, now.trumpOpen),
        ]).seat;
        final why = best == you
            ? ', it beats the cards so far'
            : now.soloist >= 0
            ? ''
            : best == partner && card.points > 0
            ? ', ${seats.name(partner)} is winning'
            : '';
        return Hint('Hint: the ${card.spoken}$why', card: card);
    }
  }

  /// Sounds and announcements for whatever has changed since [before].
  @protected
  void react(Snapshot before) {
    hint = null;
    // You have read it, or it does not matter any more.
    if (before.actor == you) notice = null;
    if (game.playedMask & ~before.played != 0 ||
        before.phase == Phase.chooseTrump && game.trumpChosen) {
      audio.play(Sfx.card);
    }
    if (game.stock.length < before.stock && game.phase != Phase.voided) {
      audio.play(Sfx.deal);
    }
    final opened = game.trumpOpen && !before.trumpOpen;
    if (opened || game.pairSeat >= 0 && before.pairSeat < 0) {
      audio.play(Sfx.trump);
    }
    if (game.history.length > before.hands && game.history.last.closed) {
      // Whatever was announced before is of no interest any more.
      notice = null;
      if (before.actor != you) {
        announce('${seats.does(before.actor, 'close')} the round');
      }
    } else if (game.soloist >= 0 && before.soloist < 0) {
      announce('${seats.does(game.soloist, 'play')} single!');
    } else if (opened) {
      // This is shown on the table, see [showingTrump].
      notice = null;
      trumpShownBy = game.playedMask == before.played ? before.actor : -1;
    } else if (before.phase == Phase.chooseTrump &&
        game.trumpChosen &&
        game.seventh) {
      announce(
        game.bidder == you
            ? 'Your 7th card will be trump'
            : "Trump will be ${seats.name(game.bidder)}'s 7th card",
      );
    } else if (game.stake > before.stake) {
      announce(switch (before.phase) {
        Phase.doubling => 'Doubled!',
        Phase.redoubling => 'Redoubled!',
        _ => 'A bid of ${game.bid} counts double',
      });
    }
  }

  /// The end of a hand, once its last cards have left the table.
  @protected
  void handSound() {
    if (game.phase == Phase.voided) return;
    if (game.winner == teamOf(you)) return audio.play(Sfx.matchWon);
    final last = game.history.last;
    final good = (teamOf(last.bidder) == teamOf(you)) == last.made;
    audio.play(good ? Sfx.handWon : Sfx.handLost);
  }

  void announce(String text) {
    if (disposed) return;
    notice = text;
    _noticeTimer?.cancel();
    _noticeTimer = Timer(const Duration(milliseconds: 2600), () {
      notice = null;
      notifyListeners();
    });
    notifyListeners();
  }

  void setProblem(String? text) {
    if (problem == text) return;
    problem = text;
    notifyListeners();
  }

  @override
  void dispose() {
    disposed = true;
    _noticeTimer?.cancel();
    super.dispose();
  }
}

/// Runs a match on this phone: lets the computer players act, waits for you
/// and for friends on other phones, pauses on finished tricks, and saves after
/// every action.
class GameController extends TableController {
  GameController(
    super.game,
    super.store, {
    super.think,
    super.audio,
    Seats? seats,
    this.friends = const {},
    this.keep,
  }) : super(seats: seats ?? Seats.around(game.rules)) {
    // A match picked up half-way has already been dealt.
    final fresh =
        game.bidder < 0 &&
        game.calls.every((c) => c == 0) &&
        (game.phase == Phase.bidding || game.misdeal);
    if (fresh) _shuffle();
    _run();
  }

  static const you = TableController.you, partner = TableController.partner;

  /// Seats played from other phones. Null in a match of your own.
  Set<int> friends;

  /// Saves the match somewhere else than the usual place.
  final void Function(Game game)? keep;

  int _moves = 0;
  bool _running = false;

  /// A friend's seat in which the computer makes the next move.
  int _standIn = -1;

  /// The [turn] at which a friend has been thinking for a long time.
  int _slowTurn = -1;

  @override
  int get turn => _moves;

  @override
  bool get withFriends => keep != null;

  Future<void> _pause(int ms) => Future<void>.delayed(
    Duration(milliseconds: (ms * store.speed.factor).round()),
  );

  @override
  void act(Move move) {
    if (!yourTurn || _running) return;
    _apply(move);
    if (store.haptics) HapticFeedback.selectionClick();
    _run();
  }

  /// A move that arrived from another phone, made when this match was at
  /// [turn]. False if it does not fit, whatever the reason.
  bool remoteMove(int seat, Move move, int turn) {
    if (_running ||
        turn != _moves ||
        game.actor != seat ||
        !friends.contains(seat)) {
      return false;
    }
    try {
      _apply(move);
    } on IllegalMove {
      return false;
    }
    _run();
    return true;
  }

  /// Hands a seat to a friend, or back to the computer.
  void seatFriend(int seat, {required bool here}) {
    friends = here ? {...friends, seat} : ({...friends}..remove(seat));
    notifyListeners();
    _run();
  }

  /// Offers to make this move for a friend who is taking very long.
  void friendIsSlow() {
    _slowTurn = _moves;
    notifyListeners();
  }

  @override
  bool get waitingLong =>
      _slowTurn == _moves && friends.contains(game.actor) && _quietTable;

  @override
  void playForFriend() {
    if (_running || !friends.contains(game.actor)) return;
    _standIn = game.actor;
    _run();
  }

  @override
  void nextHand() {
    if (_running || !handFinished || game.phase == Phase.matchOver) return;
    game.nextHand();
    _shuffle();
    _run();
  }

  @override
  void playAgain() {
    if (_running || !handFinished || game.phase != Phase.matchOver) return;
    game = Game(target: store.target, rules: store.rules);
    if (!withFriends) seats = Seats.around(game.rules);
    _shuffle();
    _run();
  }

  /// Starts a newly dealt hand.
  void _shuffle() {
    _moves++;
    notice = null;
    hint = null;
    shuffling = true;
    audio.play(Sfx.shuffle);
    _save();
    notifyListeners();
  }

  void _save() {
    if (keep case final keep?) return keep(game);
    if (game.phase == Phase.matchOver) {
      store
        ..recordMatch(won: game.winner == teamOf(you))
        ..clearMatch();
    } else {
      store.save(game);
    }
  }

  Future<void> _run() async {
    if (_running) return;
    _running = true;
    while (!disposed) {
      if (shuffling) {
        await _pause(900);
        shuffling = false;
      } else if (resting != null) {
        await _pause(1500);
        if (disposed) return;
        gathering = true;
        audio.play(Sfx.gather);
        notifyListeners();
        await _pause(320);
        if (disposed) return;
        resting = null;
        gathering = false;
        if (game.actor < 0) handSound();
      } else if (showingPair) {
        await _pause(2200);
        showingPair = false;
      } else if (showingTrump) {
        await _pause(2000);
        showingTrump = false;
      } else if (game.actor < 0) {
        if (!game.misdeal) break;
        // Time to see whose cards were no good.
        await _pause(2800);
        if (disposed) return;
        game.nextHand();
        _shuffle();
      } else if (_personDecides) {
        break;
      } else {
        await _step();
      }
      if (disposed) return;
      notifyListeners();
    }
    _running = false;
    if (disposed) return;
    if (yourTurn && store.haptics) HapticFeedback.lightImpact();
    notifyListeners();
  }

  /// Whether [seat] is played by a person.
  bool _person(int seat) =>
      seat != _standIn && (seat == you || friends.contains(seat));

  /// Whether the next move is up to a person, and there is a choice.
  bool get _personDecides {
    final seat = game.actor;
    if (!_person(seat)) return false;
    return game.phase == Phase.single
        ? game.leader == seat || game.worthSingle(seat)
        : !_onlyOneCard;
  }

  /// Makes the next move for the computer, or one that is no choice at all.
  Future<void> _step() async {
    final seat = game.actor;
    final person = _person(seat);
    // Questions about single are answered at once. It is mostly a no.
    if (game.phase != Phase.single) {
      await _pause(game.phase == Phase.playing ? 520 : 750);
      if (disposed) return;
    }
    final Move move;
    if (person) {
      move = game.phase == Phase.single
          ? const Move.single(yes: false)
          : Move.play(game.legalCards.single);
    } else if (seat == partner && !withFriends) {
      // Difficulty is about your opponents: Partner always plays their best.
      move = await think(game, Difficulty.hard, store.partner);
    } else {
      move = await think(game, store.difficulty, RiskStyle.balanced);
    }
    if (disposed) return;
    _standIn = -1;
    _apply(move);
  }

  /// A very last card plays itself, unless opening trump is a choice.
  bool get _onlyOneCard =>
      game.phase == Phase.playing &&
      game.tricksDone == 7 &&
      game.hands[game.actor].length == 1 &&
      !game.canReveal;

  void _apply(Move move) {
    final before = Snapshot(game);
    move.apply(game);
    _moves++;
    if (game.tricksDone > before.tricks) resting = game.lastTrick;
    if (game.pairSeat >= 0 && before.pairSeat < 0) showingPair = true;
    if (game.trumpOpen && !before.trumpOpen && game.actor >= 0) {
      showingTrump = true;
    }
    react(before);
    // Otherwise the last cards have to leave the table first.
    if (move.act == Act.close) handSound();
    _save();
    notifyListeners();
  }
}

/// The parts of a [Game] needed to tell what has changed.
class Snapshot {
  Snapshot(Game g)
    : phase = g.phase,
      actor = g.actor,
      stock = g.stock.length,
      soloist = g.soloist,
      played = g.playedMask,
      tricks = g.tricksDone,
      trumpOpen = g.trumpOpen,
      pairSeat = g.pairSeat,
      stake = g.stake,
      hands = g.history.length;
  final Phase phase;
  final int actor, stock, soloist, played, tricks, pairSeat, stake, hands;
  final bool trumpOpen;
}

/// Cards in the order shown in your hand.
List<PlayingCard> sortedHand(Game g) =>
    List.of(g.hands[TableController.you])..sort(PlayingCard.compare);
