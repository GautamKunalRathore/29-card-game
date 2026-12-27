import 'dart:async';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'audio.dart';
import 'engine/ai.dart';
import 'engine/cards.dart';
import 'engine/game.dart';
import 'store.dart';

/// Lets a computer player act and returns the updated game.
typedef Think = Future<Game> Function(
  Game game,
  Difficulty level,
  RiskStyle style,
);

Game _act(Game game, Difficulty level, RiskStyle style) {
  // Work on a copy so the caller's state only changes when it is adopted.
  final next = game.copy(Random())..history = List.of(game.history);
  Ai(level, null, style).act(next);
  return next;
}

/// Thinks off the UI thread so animations stay smooth.
Future<Game> thinkInBackground(Game game, Difficulty level, RiskStyle style) =>
    Isolate.run(() => _act(game, level, style));

Future<Game> thinkInline(Game game, Difficulty level, RiskStyle style) async =>
    _act(game, level, style);

/// Advice for your current decision.
class Hint {
  const Hint(this.text, [this.card]);
  final String text;
  final PlayingCard? card;
}

/// Paces a match: runs the computer players, pauses on finished tricks,
/// and saves after every action.
class GameController extends ChangeNotifier {
  GameController(
    this.game,
    this.store, {
    this.think = thinkInBackground,
    this.audio = const GameAudio(),
  }) {
    // A match picked up half-way has already been dealt.
    final fresh =
        game.phase == Phase.bidding && game.calls.every((c) => c == 0);
    fresh ? _begin() : _run();
  }

  static const you = 0, partner = 2;

  Game game;
  final Store store;
  final Think think;
  final GameAudio audio;

  /// The finished trick, kept on the table for a moment.
  List<Play>? resting;

  /// True while the finished trick slides to its winner.
  bool gathering = false;

  /// Short announcement such as "Trump is Hearts".
  String? notice;

  Hint? hint;
  bool hintLoading = false;

  int _moves = 0;
  bool _running = false;
  bool _shuffling = false;
  bool _disposed = false;
  Timer? _noticeTimer;

  bool get shuffling => _shuffling;
  bool get yourTurn => game.actor == you && resting == null && !_shuffling;
  bool get handFinished => game.actor < 0 && resting == null;

  Future<void> _pause(int ms) => Future<void>.delayed(
    Duration(milliseconds: (ms * store.speed.factor).round()),
  );

  /// Applies one of your moves, then lets the others play.
  void act(void Function(Game g) move) {
    if (!yourTurn || _running) return;
    final before = _Snapshot(game);
    move(game);
    if (store.haptics) HapticFeedback.selectionClick();
    _changed(before);
    _run();
  }

  void nextHand() {
    if (!handFinished || game.phase == Phase.matchOver) return;
    game.nextHand();
    _begin();
  }

  /// Another match straight away, with the settings as they are now.
  void playAgain() {
    if (!handFinished || game.phase != Phase.matchOver) return;
    game = Game(target: store.target, rules: store.rules);
    _begin();
  }

  /// Starts a newly dealt hand.
  void _begin() {
    notice = null;
    _shuffling = true;
    audio.play(Sfx.shuffle);
    store.save(game);
    notifyListeners();
    _run();
  }

  /// Asks the strongest computer player what it would do in your seat. It sees
  /// only what you can see.
  Future<void> askHint() async {
    if (!yourTurn || _running || hintLoading) return;
    final asked = _moves;
    hintLoading = true;
    notifyListeners();
    final next = await think(game, Difficulty.hard, RiskStyle.balanced);
    if (_disposed) return;
    hintLoading = false;
    if (asked == _moves) hint = _explain(game, next);
    notifyListeners();
  }

  static Hint _explain(Game now, Game next) {
    switch (now.phase) {
      case Phase.bidding:
        final call = next.calls[you];
        if (call < 0) return const Hint('Hint: pass');
        return Hint(now.canMatch ? 'Hint: match $call' : 'Hint: bid $call');
      case Phase.chooseTrump:
        final card = next.indicator!;
        return Hint('Hint: make ${card.suit.label} trump', card);
      case Phase.doubling:
        return Hint(next.stake > now.stake ? 'Hint: double' : 'Hint: say no');
      case Phase.redoubling:
        return Hint(next.stake > now.stake ? 'Hint: redouble' : 'Hint: say no');
      default:
        final played = next.playedMask ^ now.playedMask;
        if (played == 0) return const Hint('Hint: open trump');
        final card = PlayingCard(played.bitLength - 1);
        if (now.trick.isEmpty) {
          return Hint('Hint: lead the ${card.spoken}', card);
        }
        final best = now.winning([
          ...now.trick,
          Play(you, card, now.trumpOpen),
        ]).seat;
        final why = best == you
            ? ', it beats the cards so far'
            : best == partner && card.points > 0
            ? ', Partner is winning'
            : '';
        return Hint('Hint: the ${card.spoken}$why', card);
    }
  }

  Future<void> _run() async {
    if (_running) return;
    _running = true;
    if (_shuffling) {
      await _pause(900);
      _shuffling = false;
      if (_disposed) return;
      notifyListeners();
    }
    while (!_disposed) {
      if (resting != null) {
        await _pause(1100);
        if (_disposed) return;
        gathering = true;
        audio.play(Sfx.gather);
        notifyListeners();
        await _pause(320);
        if (_disposed) return;
        resting = null;
        gathering = false;
        if (game.actor < 0) _handSound();
        notifyListeners();
        continue;
      }
      if (game.actor < 0) break;
      if (game.actor == you && !_onlyOneCard) break;
      await _pause(game.phase == Phase.playing ? 520 : 750);
      if (_disposed) return;
      final before = _Snapshot(game);
      if (game.actor == you) {
        game.play(game.legalCards.single);
      } else {
        // Difficulty is about your opponents: Partner always plays their best.
        final ally = game.actor == partner;
        final next = await think(
          game,
          ally ? Difficulty.hard : store.difficulty,
          ally ? store.partner : RiskStyle.balanced,
        );
        if (_disposed) return;
        game = next;
      }
      _changed(before);
    }
    _running = false;
    if (_disposed) return;
    if (yourTurn && store.haptics) HapticFeedback.lightImpact();
    notifyListeners();
  }

  /// Your very last card plays itself, unless opening trump is a choice.
  bool get _onlyOneCard =>
      game.phase == Phase.playing &&
      game.tricksDone == 7 &&
      game.hands[you].length == 1 &&
      !game.canReveal;

  void _handSound() {
    if (game.winner == teamOf(you)) return audio.play(Sfx.matchWon);
    final last = game.history.last;
    final good = (teamOf(last.bidder) == teamOf(you)) == last.made;
    audio.play(good ? Sfx.handWon : Sfx.handLost);
  }

  void _changed(_Snapshot before) {
    _moves++;
    hint = null;
    if (game.playedMask != before.played || before.phase == Phase.chooseTrump) {
      audio.play(Sfx.card);
    }
    if (game.phase == Phase.playing && before.phase != Phase.playing) {
      audio.play(Sfx.deal);
    }
    if (game.trumpOpen && !before.trumpOpen) audio.play(Sfx.trump);
    if (game.tricksDone > before.tricks) resting = game.lastTrick;
    if (game.pairSeat >= 0 && before.pairSeat < 0) {
      _announce(
        '${seatName(game.pairSeat)} ${game.pairSeat == you ? 'have' : 'has'} '
        'the pair! Target is now ${game.goal}',
      );
    } else if (game.trumpOpen && !before.trumpOpen) {
      _announce('Trump is ${game.trump!.label}');
    } else if (game.stake > before.stake) {
      _announce(game.stake == 2 ? 'Doubled!' : 'Redoubled!');
    }
    if (game.phase == Phase.matchOver) {
      store
        ..recordMatch(won: game.winner == teamOf(you))
        ..clearMatch();
    } else {
      store.save(game);
    }
    notifyListeners();
  }

  void _announce(String text) {
    notice = text;
    _noticeTimer?.cancel();
    _noticeTimer = Timer(const Duration(milliseconds: 2600), () {
      notice = null;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _noticeTimer?.cancel();
    super.dispose();
  }
}

class _Snapshot {
  _Snapshot(Game g)
    : phase = g.phase,
      played = g.playedMask,
      tricks = g.tricksDone,
      trumpOpen = g.trumpOpen,
      pairSeat = g.pairSeat,
      stake = g.stake;
  final Phase phase;
  final int played, tricks, pairSeat, stake;
  final bool trumpOpen;
}

String seatName(int seat) => const ['You', 'Right', 'Partner', 'Left'][seat];

/// Cards in the order shown in your hand.
List<PlayingCard> sortedHand(Game g) =>
    List.of(g.hands[GameController.you])..sort(PlayingCard.compare);
