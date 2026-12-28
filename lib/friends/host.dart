import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../audio.dart';
import '../controller.dart';
import '../engine/game.dart';
import '../engine/move.dart';
import '../store.dart';
import 'protocol.dart';
import 'wireless.dart';

/// Somebody at your table, playing on their own phone.
class Friend {
  Friend(this.id, this.name);
  final String id;
  String name;

  /// Null while they are out of reach.
  int? link;

  /// Heartbeats since the last word from them.
  int silent = 0;
  Timer? _patience;
  String? _sent;
}

/// A table on this phone that friends join from theirs. This phone deals the
/// cards and runs the match. It sends each friend only what they may see, so
/// nobody's phone ever holds another player's cards.
class HostTable extends ChangeNotifier {
  HostTable(
    this.radio,
    this.store, {
    this.think = thinkInBackground,
    this.audio = const GameAudio(),
  }) {
    _events = radio.events.listen(_on);
    _beat = Timer.periodic(heartbeat, (_) => _listenForSilence());
    saved = store.loadTable();
    resume = saved != null;
    store.addListener(_rulesChanged);
  }

  final Wireless radio;
  final Store store;
  final Think think;
  final GameAudio audio;
  late final StreamSubscription<WirelessEvent> _events;
  late final Timer _beat;

  /// How long to wait for somebody whose connection broke.
  static const patience = Duration(seconds: 15);

  /// Heartbeats without a move after which you may let the computer play.
  static const _slow = 7;

  /// Seats in the order they are given out: Partner first.
  static const _order = [2, 1, 3];

  /// Friends by seat. Everyone else is a computer player, except you.
  final friends = <int, Friend>{};

  /// The match, once it has begun.
  GameController? controller;

  /// The unfinished match of last time, and whether to go on with it.
  SavedTable? saved;
  late bool resume;

  /// Where somebody sat before they left, by [Friend.id].
  final _seatBefore = <String, int>{};

  int _waitedTurn = -1, _waited = 0;
  bool _closed = false;

  String get _me => cleanName(store.playerName);

  /// The rules of the match that is about to start, or to go on.
  Rules get rules => resume ? saved?.game.rules ?? store.rules : store.rules;

  /// Friends in the lobby see which rules they are going to play by.
  void _rulesChanged() {
    if (controller == null) _tellAll();
  }

  /// What everybody is called, by seat, with your own name for yourself.
  List<String> get names {
    final machines = [
      for (var s = 1; s < 4; s++)
        if (!friends.containsKey(s)) s,
    ];
    return [
      _me,
      for (var s = 1; s < 4; s++)
        friends[s]?.name ??
            (machines.length == 1
                ? 'Computer'
                : 'Computer ${machines.indexOf(s) + 1}'),
    ];
  }

  Seats _seatsFor(int seat) {
    final all = names;
    return Seats(['You', for (var i = 1; i < 4; i++) all[(seat + i) % 4]]);
  }

  // ------------------------------------------------------------- the lobby

  /// Swaps who sits in two seats next to or opposite you.
  void swap(int a, int b) {
    if (controller != null || a == 0 || b == 0 || a == b) return;
    final first = friends.remove(a), second = friends.remove(b);
    if (first != null) friends[b] = first;
    if (second != null) friends[a] = second;
    _tellAll();
  }

  void remove(int seat) {
    final friend = friends.remove(seat);
    if (friend == null) return;
    _sayGoodbye(friend, Goodbye.removed);
    controller?.seatFriend(seat, here: false);
    _tellAll();
  }

  void chooseResume({required bool yes}) {
    resume = yes;
    _tellAll();
  }

  void start() {
    if (controller != null || friends.isEmpty) return;
    final game = resume && saved != null
        ? saved!.game
        : Game(target: store.target, rules: store.rules);
    controller = GameController(
      game,
      store,
      think: think,
      audio: audio,
      seats: _seatsFor(0),
      friends: friends.keys.toSet(),
      keep: _keep,
    )..addListener(_tellAll);
    _tellAll();
  }

  void _keep(Game game) => game.phase == Phase.matchOver
      ? store.clearTable()
      : store.saveTable(
          SavedTable(game, {
            for (final MapEntry(:key, :value) in friends.entries) value.id: key,
          }),
        );

  // -------------------------------------------------------------- messages

  void _on(WirelessEvent event) {
    switch (event) {
      case LinkMessage(:final link, :final text):
        final message = decode(text);
        if (message == null) return radio.close(link);
        if (message['t'] == 'hello') return _welcome(link, message);
        final seat = _seatOf((f) => f.link == link);
        if (seat == null) return radio.close(link);
        friends[seat]!.silent = 0;
        if (message['t'] == 'move') _move(seat, message);
        if (message['t'] == 'bye') _leave(seat);
      case LinkClosed(:final link):
        final seat = _seatOf((f) => f.link == link);
        if (seat != null) _lost(seat);
      case PhoneFound() || SearchEnded() || SwitchedOn():
        break;
    }
  }

  int? _seatOf(bool Function(Friend) test) {
    for (final MapEntry(:key, :value) in friends.entries) {
      if (test(value)) return key;
    }
    return null;
  }

  void _welcome(int link, Map<String, dynamic> hello) {
    void refuse(Goodbye why) {
      radio
        ..send(link, encode('bye', {'why': why.name}))
        ..close(link);
    }

    if (hello['v'] != protocolVersion) return refuse(Goodbye.version);
    final id = hello['id'];
    if (id is! String || id.length < 16 || id.length > 64) {
      return radio.close(link);
    }
    final known = _seatOf((f) => f.id == id);
    final seat = known ?? _freeSeatFor(id);
    if (seat == null) return refuse(Goodbye.full);
    final friend = friends[seat] ??= Friend(id, '');
    // They may be back before this phone noticed that they were gone.
    final old = friend.link;
    if (old != null && old != link) radio.close(old);
    friend
      ..name = _unique(cleanName(hello['name']), seat)
      ..link = link
      ..silent = 0
      .._sent = null
      .._patience?.cancel();
    controller
      ?..seats = _seatsFor(0)
      ..seatFriend(seat, here: true)
      ..announce('${friend.name} ${known == null ? 'joined' : 'is back'}');
    _tellAll();
  }

  int? _freeSeatFor(String id) {
    final free = [
      for (final seat in _order)
        if (!friends.containsKey(seat)) seat,
    ];
    if (free.isEmpty) return null;
    final before = _seatBefore[id] ?? (resume ? saved?.friends[id] : null);
    if (free.contains(before)) return before;
    if (controller == null && _order.contains(before)) {
      // Give the old seat back, and move whoever has taken it since.
      friends[free.first] = friends.remove(before)!;
      return before;
    }
    return free.first;
  }

  String _unique(String name, int seat) {
    final taken = {
      _me,
      for (final MapEntry(:key, :value) in friends.entries)
        if (key != seat) value.name,
    };
    if (!taken.contains(name)) return name;
    for (var n = 2; ; n++) {
      final other = '${name.substring(0, min(name.length, 10))} $n';
      if (!taken.contains(other)) return other;
    }
  }

  void _move(int seat, Map<String, dynamic> message) {
    final Move move;
    try {
      move = Move.fromJson(message['m']);
    } on FormatException {
      return;
    }
    final turn = message['n'];
    if (turn is int && controller?.remoteMove(seat, move, turn) != true) {
      // Their screen is out of step, so show them the table again.
      friends[seat]?._sent = null;
      _tellAll();
    }
  }

  /// They closed the table on their phone.
  void _leave(int seat) {
    final friend = friends.remove(seat)!;
    _seatBefore[friend.id] = seat;
    friend._patience?.cancel();
    if (friend.link case final link?) radio.close(link);
    controller
      ?..seats = _seatsFor(0)
      ..seatFriend(seat, here: false)
      ..announce('${friend.name} left. The computer plays on');
    _tellAll();
  }

  /// The connection broke, so they may well be back in a moment.
  void _lost(int seat) {
    final friend = friends[seat]!..link = null;
    if (controller == null) {
      friends.remove(seat);
      _seatBefore[friend.id] = seat;
    } else {
      friend._patience = Timer(patience, () {
        controller?.seatFriend(seat, here: false);
        _tellAll();
      });
    }
    _tellAll();
  }

  void _listenForSilence() {
    for (final friend in [...friends.values]) {
      if (friend.link case final link?) {
        if (++friend.silent > maxSilence) {
          radio.close(link);
          if (_seatOf((f) => f == friend) case final seat?) _lost(seat);
        } else {
          radio.send(link, encode('ping'));
        }
      }
    }
    final c = controller;
    if (c == null) return;
    final friendsTurn = c.friends.contains(c.game.actor);
    if (!friendsTurn || c.turn != _waitedTurn) {
      _waitedTurn = c.turn;
      _waited = 0;
    } else if (++_waited == _slow) {
      c.friendIsSlow();
    }
  }

  /// Sends everybody the table as they may see it, if it has changed.
  void _tellAll() {
    if (_closed) return;
    final c = controller;
    c?.setProblem(_missing(0));
    for (final MapEntry(key: seat, value: friend) in friends.entries) {
      final link = friend.link;
      if (link == null) continue;
      final names = _seatsFor(seat).names;
      final message = c == null
          ? encode('lobby', {
              'host': _me,
              'names': names,
              'people': [
                for (var i = 0; i < 4; i++)
                  (seat + i) % 4 == 0 || friends.containsKey((seat + i) % 4),
              ],
              'resume': resume,
              'rules': rules.toJson(),
            })
          : encode('view', {
              'n': c.turn,
              'host': _me,
              'g': c.game.view(seat).toJson(),
              'names': names,
              'shuffle': c.shuffling,
              'rest': c.resting != null,
              'gather': c.gathering,
              'pair': c.showingPair,
              'trump': c.showingTrump,
              'problem': _missing(seat),
            });
      if (message == friend._sent) continue;
      friend._sent = message;
      radio.send(link, message);
    }
    notifyListeners();
  }

  /// Who is out of reach, told to [seat].
  String? _missing(int seat) {
    final gone = [
      for (final MapEntry(:key, :value) in friends.entries)
        if (value.link == null && key != seat) value.name,
    ];
    if (gone.isEmpty) return null;
    return 'Lost ${gone.join(' and ')}. Waiting for them to come back';
  }

  void _sayGoodbye(Friend friend, Goodbye why) {
    friend._patience?.cancel();
    if (friend.link case final link?) {
      radio
        ..send(link, encode('bye', {'why': why.name}))
        ..close(link);
    }
  }

  @override
  void dispose() {
    _closed = true;
    store.removeListener(_rulesChanged);
    _beat.cancel();
    _events.cancel();
    for (final friend in friends.values) {
      _sayGoodbye(friend, Goodbye.closed);
    }
    radio
      ..stopListening()
      ..keepAwake(on: false);
    controller?.dispose();
    super.dispose();
  }
}
