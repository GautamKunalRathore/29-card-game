import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../audio.dart';
import '../controller.dart';
import '../engine/game.dart';
import '../engine/move.dart';
import '../store.dart';
import 'protocol.dart';
import 'wireless.dart';

/// Your seat at a table that runs on a friend's phone.
class GuestTable extends ChangeNotifier {
  GuestTable(
    this.radio,
    this.store, {
    required this.address,
    required this.phone,
    this.think = thinkInBackground,
    this.audio = const GameAudio(),
  }) {
    _events = radio.events.listen(_on);
    _beat = Timer.periodic(heartbeat, (_) => _listenForSilence());
    _connect();
  }

  final Wireless radio;
  final Store store;
  final Think think;
  final GameAudio audio;

  /// The host's phone.
  final String address, phone;

  late final StreamSubscription<WirelessEvent> _events;
  late final Timer _beat;

  /// Keep trying to get back for about two minutes.
  static const _attempts = 40, _pause = Duration(seconds: 3);

  int? _link;
  int _silent = 0, _failed = 0;
  bool _disposed = false;

  /// Names round the table starting with you, and who is a person. Empty
  /// until the host has let you in.
  List<String> names = const [];
  List<bool> people = const [];
  bool resume = false;
  Rules rules = const Rules();

  /// The match, once it has begun.
  GuestController? controller;

  /// Set when it is over with this table.
  Goodbye? ended;

  /// What the host is called.
  late String host = phone;

  Future<void> _connect() async {
    final link = await radio.connect(address);
    if (_disposed || ended != null) {
      if (link != null) radio.close(link);
      return;
    }
    if (link == null) {
      // Out of reach for a moment, or was there never a table?
      if (names.isEmpty || ++_failed >= _attempts) {
        return _end(Goodbye.unreachable);
      }
      _retry = Timer(_pause, _connect);
      return;
    }
    _link = link;
    _silent = _failed = 0;
    radio.send(
      link,
      encode('hello', {
        'v': protocolVersion,
        'id': store.playerId,
        'name': cleanName(store.playerName),
      }),
    );
  }

  Timer? _retry;

  void _on(WirelessEvent event) {
    if (ended != null) return;
    switch (event) {
      case LinkMessage(:final link, :final text) when link == _link:
        _silent = 0;
        final message = decode(text);
        try {
          _read(message!);
        } catch (_) {
          // Whatever this phone says, it is not our game.
          radio.close(link);
          _end(Goodbye.version);
        }
      case LinkClosed(:final link) when link == _link:
        _lost();
      default:
    }
  }

  void _read(Map<String, dynamic> m) {
    switch (m['t']) {
      case 'lobby':
        host = m['host'] as String;
        names = (m['names'] as List).cast<String>().toList();
        people = (m['people'] as List).cast<bool>().toList();
        resume = m['resume'] as bool;
        rules = Rules.fromJson(m['rules'] as List);
        if (names.length != 4 || people.length != 4) {
          throw const FormatException('Four seats expected');
        }
        notifyListeners();
      case 'view':
        final game = Game.fromJson(m['g'] as Map<String, dynamic>);
        names = (m['names'] as List).cast<String>().toList();
        if (names.length != 4) {
          throw const FormatException('Four seats expected');
        }
        host = m['host'] as String;
        final fresh = controller == null;
        final c = controller ??= GuestController(
          game,
          store,
          think: think,
          audio: audio,
          send: _send,
        );
        c.adopt(game, m, first: fresh);
        if (fresh) notifyListeners();
      case 'bye':
        final why = Goodbye.values.asNameMap()[m['why']] ?? Goodbye.closed;
        _end(why);
    }
  }

  void _send(Move move, int turn) {
    if (_link case final link?) {
      radio.send(link, encode('move', {'m': move.toJson(), 'n': turn}));
    }
  }

  void _lost() {
    _link = null;
    controller?.reconnecting('Lost the connection to $host. Trying again');
    notifyListeners();
    _retry = Timer(_pause, _connect);
  }

  void _listenForSilence() {
    if (_link case final link?) {
      if (++_silent > maxSilence) {
        radio.close(link);
        return _lost();
      }
      radio.send(link, encode('ping'));
    }
  }

  void _end(Goodbye why) {
    if (ended != null) return;
    ended = why;
    if (_link case final link?) radio.close(link);
    _link = null;
    notifyListeners();
  }

  bool get connected => _link != null;

  @visibleForTesting
  int? get debugLink => _link;

  @override
  void dispose() {
    _disposed = true;
    _beat.cancel();
    _retry?.cancel();
    _events.cancel();
    if (_link case final link?) {
      radio
        ..send(link, encode('bye'))
        ..close(link);
    }
    radio.keepAwake(on: false);
    controller?.dispose();
    super.dispose();
  }
}

/// Shows a match that runs on the host's phone and sends your moves there.
class GuestController extends TableController {
  GuestController(
    super.game,
    super.store, {
    required this.send,
    super.think,
    super.audio,
  });

  final void Function(Move move, int turn) send;
  int _turn = -1, _answered = -1;
  String _host = '';
  bool _cutOff = false;

  @override
  int get turn => _turn;
  @override
  bool get withFriends => true;
  @override
  String? get waitingToDeal => _host;

  /// A move that is on its way cannot be made twice.
  @override
  bool get yourTurn => super.yourTurn && _answered != _turn && !_cutOff;

  @override
  void act(Move move) {
    if (!yourTurn) return;
    _answered = _turn;
    hint = null;
    send(move, _turn);
    if (store.haptics) HapticFeedback.selectionClick();
    notifyListeners();
  }

  /// Only the host deals.
  @override
  void nextHand() {}
  @override
  void playAgain() {}

  void reconnecting(String text) {
    _cutOff = true;
    problem = text;
    notifyListeners();
  }

  /// Takes over the table as the host sees it now.
  void adopt(Game next, Map<String, dynamic> m, {required bool first}) {
    final before = Snapshot(game);
    final wasShuffling = shuffling, wasGathering = gathering;
    final wasOver = handFinished, wasYours = yourTurn;
    game = next;
    seats = Seats((m['names'] as List).cast<String>());
    _turn = m['n'] as int;
    _answered = -1;
    _host = m['host'] as String;
    shuffling = m['shuffle'] as bool;
    resting = m['rest'] as bool ? game.lastTrick : null;
    gathering = m['gather'] as bool;
    showingPair = m['pair'] as bool;
    showingTrump = m['trump'] as bool;
    problem = m['problem'] as String?;
    _cutOff = false;
    if (first) {
      if (shuffling) audio.play(Sfx.shuffle);
    } else {
      react(before);
      if (shuffling && !wasShuffling) {
        notice = null;
        audio.play(Sfx.shuffle);
      }
      if (gathering && !wasGathering) audio.play(Sfx.gather);
      if (handFinished && !wasOver) handSound();
    }
    if (yourTurn && !wasYours && store.haptics) HapticFeedback.lightImpact();
    notifyListeners();
  }
}
