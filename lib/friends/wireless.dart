import 'package:flutter/services.dart';

/// Whether Bluetooth can be used, and if not, why.
enum WirelessState {
  ready,
  unsupported,
  denied,
  off,

  /// Before Android 12, new phones are only found with location allowed and
  /// switched on. Phones that are already paired are found regardless.
  locationDenied,
  locationOff,
}

sealed class WirelessEvent {
  const WirelessEvent();
}

/// A phone nearby, which may or may not have the game open.
class PhoneFound extends WirelessEvent {
  const PhoneFound(this.address, this.name, {this.paired = false});
  final String address, name;
  final bool paired;
}

class SearchEnded extends WirelessEvent {
  const SearchEnded();
}

/// Bluetooth has just been switched on, perhaps in the phone's settings.
class SwitchedOn extends WirelessEvent {
  const SwitchedOn();
}

class LinkMessage extends WirelessEvent {
  const LinkMessage(this.link, this.text);
  final int link;
  final String text;
}

class LinkClosed extends WirelessEvent {
  const LinkClosed(this.link);
  final int link;
}

/// Passes messages between phones. Tests use one that needs no phone.
abstract class Wireless {
  Stream<WirelessEvent> get events;

  /// Asks for permission and switches Bluetooth on. A host may leave the
  /// switching on to [show].
  Future<WirelessState> prepare({required bool search});

  /// What this phone is called in the list of others.
  Future<String> name();

  /// Lets others find this phone. Returns for how many seconds: 0 if the
  /// player said no, and less than 0 if Bluetooth is off as well.
  Future<int> show();

  Future<bool> listen();
  Future<void> stopListening();
  Future<bool> search();
  Future<void> stopSearch();

  /// Connects to a phone and returns the link, or null if it has no table.
  Future<int?> connect(String address);
  void send(int link, String text);

  /// Hangs up after everything that was sent.
  void close(int link);
  void keepAwake({required bool on});
  void openSettings({required bool location});
}

class BluetoothWireless implements Wireless {
  static const _calls = MethodChannel('twentynine/bluetooth');
  static const _events = EventChannel('twentynine/bluetooth/events');

  @override
  late final Stream<WirelessEvent> events = _events
      .receiveBroadcastStream()
      .map((e) => _decode(e as List))
      .asBroadcastStream();

  static WirelessEvent _decode(List<dynamic> e) => switch (e[0]) {
    'found' => PhoneFound(e[1] as String, e[2] as String, paired: e[3] as bool),
    'message' => LinkMessage(e[1] as int, e[2] as String),
    'closed' => LinkClosed(e[1] as int),
    'on' => const SwitchedOn(),
    _ => const SearchEnded(),
  };

  /// Calls the phone. If the permission was taken away in the meantime, the
  /// answer is [otherwise].
  Future<T> _call<T>(String method, T otherwise, [Object? argument]) async {
    try {
      return await _calls.invokeMethod<T>(method, argument) ?? otherwise;
    } on PlatformException {
      return otherwise;
    }
  }

  @override
  Future<WirelessState> prepare({required bool search}) async => WirelessState
      .values
      .byName(await _call('prepare', 'denied', {'search': search}));

  @override
  Future<String> name() => _call('name', 'this phone');
  @override
  Future<int> show() => _call('show', 0);
  @override
  Future<bool> listen() => _call('listen', false);
  @override
  Future<void> stopListening() => _call<void>('stopListening', null);
  @override
  Future<bool> search() => _call('search', false);
  @override
  Future<void> stopSearch() => _call<void>('stopSearch', null);
  @override
  Future<int?> connect(String address) => _call<int?>('connect', null, address);
  @override
  void send(int link, String text) =>
      _call<void>('send', null, {'link': link, 'text': text});
  @override
  void close(int link) => _call<void>('close', null, link);
  @override
  void keepAwake({required bool on}) => _call<void>('keepAwake', null, on);
  @override
  void openSettings({required bool location}) =>
      _call<void>('settings', null, location ? 'location' : 'app');
}
