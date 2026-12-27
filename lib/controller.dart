import 'dart:async';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'engine/ai.dart';
import 'engine/cards.dart';
import 'engine/game.dart';
import 'store.dart';

/// Lets a computer player act and returns the updated game.
typedef Think = Future<Game> Function(Game game, Difficulty level);

Game _act(Game game, Difficulty level) {
  // Work on a copy so the caller's state only changes when it is adopted.
  final next = game.copy(Random())..history = List.of(game.history);
  Ai(level).act(next);
  return next;
}

/// Thinks off the UI thread so animations stay smooth.
Future<Game> thinkInBackground(Game game, Difficulty level) =>
    Isolate.run(() => _act(game, level));

Future<Game> thinkInline(Game game, Difficulty level) async =>
    _act(game, level);

/// Paces a match: runs the computer players, pauses on finished tricks,
/// and saves after every action.
class GameController extends ChangeNotifier {
  GameController(this.game, this.store, {this.think = thinkInBackground}) {
    _run();
  }

  static const you = 0;

  Game game;
  final Store store;
  final Think think;

  /// The finished trick, kept on the table for a moment.
  List<Play>? resting;

  /// Short announcement such as "Trump is Hearts".
  String? notice;

  bool _running = false;
  bool _disposed = false;
  Timer? _noticeTimer;

  bool get yourTurn => game.actor == you && resting == null;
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
    notice = null;
    store.save(game);
    notifyListeners();
    _run();
  }

  Future<void> _run() async {
    if (_running) return;
    _running = true;
    while (!_disposed) {
      if (resting != null) {
        await _pause(1300);
        if (_disposed) return;
        resting = null;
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
        final next = await think(game, store.difficulty);
        if (_disposed) return;
        game = next;
      }
      _changed(before);
    }
    _running = false;
    if (!_disposed) notifyListeners();
  }

  /// Your very last card plays itself.
  bool get _onlyOneCard =>
      game.phase == Phase.playing &&
      game.tricksDone == 7 &&
      game.hands[you].length == 1;

  void _changed(_Snapshot before) {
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
    : tricks = g.tricksDone,
      trumpOpen = g.trumpOpen,
      pairSeat = g.pairSeat,
      stake = g.stake;
  final int tricks, pairSeat, stake;
  final bool trumpOpen;
}

String seatName(int seat) => const ['You', 'Right', 'Partner', 'Left'][seat];

/// Cards in the order shown in your hand.
List<PlayingCard> sortedHand(Game g) =>
    List.of(g.hands[GameController.you])..sort(PlayingCard.compare);
