import 'dart:async';

import 'package:twentynine/friends/wireless.dart';

/// A room full of phones without any Bluetooth. Messages take a moment.
class FakeRoom {
  final phones = <String, FakeWireless>{};
  int _last = 0;

  FakeWireless phone(String name) => phones[name] = FakeWireless(this, name);
}

class FakeWireless implements Wireless {
  FakeWireless(this.room, this.phoneName);
  final FakeRoom room;
  final String phoneName;

  final _events = StreamController<WirelessEvent>.broadcast(sync: true);

  /// Link number to the phone at the other end and its number there.
  final _links = <int, (FakeWireless, int)>{};
  bool listening = false, awake = false;

  /// Switch off to be out of everyone's reach.
  bool inReach = true;

  /// Everything this phone has received.
  final heard = <String>[];
  WirelessState state = WirelessState.ready;
  int visibleFor = 300;

  /// How often this phone was made visible, and whether searches find it.
  int shown = 0;
  bool hidden = false;

  static const _delay = Duration(milliseconds: 20);

  int get links => _links.length;

  /// The connection breaks without a word.
  void breakLinks() {
    for (final MapEntry(key: mine, value: (other, theirs)) in Map.of(
      _links,
    ).entries) {
      _hangUp(mine);
      other._hangUp(theirs);
    }
  }

  /// Somebody switches Bluetooth on in the phone's settings.
  void switchOn() {
    state = WirelessState.ready;
    _events.add(const SwitchedOn());
  }

  /// Nothing gets through any more, but nobody is told.
  void goSilent() => _links.updateAll((_, _) => (FakeWireless(room, '?'), 0));

  void _hangUp(int link) {
    if (_links.remove(link) == null) return;
    Timer(_delay, () => _events.add(LinkClosed(link)));
  }

  @override
  Stream<WirelessEvent> get events => _events.stream;
  @override
  Future<WirelessState> prepare({required bool search}) async => state;
  @override
  Future<String> name() async => phoneName;
  @override
  Future<int> show() async {
    shown++;
    return visibleFor;
  }

  @override
  Future<bool> listen() async => listening = true;
  @override
  Future<void> stopListening() async => listening = false;
  @override
  Future<bool> search() async {
    Timer(_delay, () {
      for (final p in room.phones.values) {
        if (p != this && !p.hidden) {
          _events.add(PhoneFound(p.phoneName, p.phoneName));
        }
      }
      _events.add(const SearchEnded());
    });
    return true;
  }

  @override
  Future<void> stopSearch() async {}
  @override
  Future<int?> connect(String address) async {
    await Future<void>.delayed(_delay);
    final other = room.phones[address];
    if (other == null || !other.listening || !other.inReach || !inReach) {
      return null;
    }
    final mine = ++room._last, theirs = ++room._last;
    _links[mine] = (other, theirs);
    other._links[theirs] = (this, mine);
    return mine;
  }

  @override
  void send(int link, String text) {
    final end = _links[link];
    if (end == null) return;
    final (other, number) = end;
    Timer(_delay, () {
      if (!other._links.containsKey(number)) return;
      other.heard.add(text);
      other._events.add(LinkMessage(number, text));
    });
  }

  @override
  void close(int link) {
    final end = _links[link];
    if (end == null) return;
    // What was sent before still arrives.
    Timer(_delay * 2, () {
      _hangUp(link);
      end.$1._hangUp(end.$2);
    });
  }

  @override
  void keepAwake({required bool on}) => awake = on;
  @override
  void openSettings({required bool location}) {}
}
