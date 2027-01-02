import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'engine/ai.dart';
import 'engine/game.dart';

enum Speed {
  relaxed('Relaxed', 1.6),
  normal('Normal', 1),
  fast('Fast', 0.5);

  const Speed(this.label, this.factor);
  final String label;
  final double factor;
}

enum TableTheme {
  night('Night'),
  baize('Green'),
  royal('Royal'),
  charcoal('Charcoal'),
  walnut('Walnut'),
  lagoon('Lagoon');

  const TableTheme(this.label);
  final String label;
}

enum CardStyle {
  classic('Classic'),
  royal('Royal'),
  vintage('Vintage'),
  midnight('Midnight'),
  solid('Bold'),
  large('Large print');

  const CardStyle(this.label);
  final String label;
}

enum BackStyle {
  lattice('Lattice'),
  mandala('Rangoli'),
  peacock('Peacock'),
  jali('Jali'),
  sunburst('Sunburst'),
  twentyNine('29');

  const BackStyle(this.label);
  final String label;
}

enum BackColour {
  match('Match table'),
  red('Red', 0xFFA32638),
  blue('Blue', 0xFF24478F),
  green('Green', 0xFF1C6B47),
  purple('Purple', 0xFF5B2E80),
  black('Black', 0xFF25272C);

  const BackColour(this.label, [this.value]);
  final String label;

  /// Null means the colour that goes with the table.
  final int? value;
}

/// Table, deck and card back that go well together, set with one tap.
enum LookPreset {
  club('Club', TableTheme.baize, CardStyle.classic, BackStyle.lattice),
  palace('Palace', TableTheme.royal, CardStyle.royal, BackStyle.mandala),
  midnight(
    'Midnight',
    TableTheme.charcoal,
    CardStyle.midnight,
    BackStyle.sunburst,
  ),
  heirloom('Heirloom', TableTheme.walnut, CardStyle.vintage, BackStyle.jali),
  monsoon('Monsoon', TableTheme.lagoon, CardStyle.solid, BackStyle.peacock),
  easyRead(
    'Easy read',
    TableTheme.night,
    CardStyle.large,
    BackStyle.twentyNine,
  );

  const LookPreset(this.label, this.table, this.cards, this.back);
  final String label;
  final TableTheme table;
  final CardStyle cards;
  final BackStyle back;
}

enum MusicTrack {
  off('Off', ''),
  lounge('Lounge', 'music_jazz'),
  calm('Calm', 'music_calm'),
  bossa('Bossa', 'music_bossa');

  const MusicTrack(this.label, this.file);
  final String label, file;
}

enum Rotation {
  landscape('Sideways'),
  portrait('Upright'),
  auto('Auto');

  const Rotation(this.label);
  final String label;
}

/// Everything kept on the device: settings, the unfinished match and totals.
/// Listeners are told when a setting changes.
class Store extends ChangeNotifier {
  Store(this._prefs);
  final SharedPreferences _prefs;

  static Future<Store> open() async {
    final prefs = await SharedPreferences.getInstance();
    // Version 1.5 changed what is usual for these three. Changing any house
    // rule used to store them all, so an old value need not be a choice.
    if ((prefs.getInt('rulesVersion') ?? 0) < 1) {
      for (final key in ['ruleLastTrick', 'ruleHalf', 'ruleMinPoints']) {
        await prefs.remove(key);
      }
      await prefs.setInt('rulesVersion', 1);
    }
    return Store(prefs);
  }

  T _enum<T extends Enum>(String key, List<T> values, T fallback) =>
      values.asNameMap()[_prefs.getString(key)] ?? fallback;

  void _setEnum(String key, Enum v) {
    _prefs.setString(key, v.name);
    notifyListeners();
  }

  bool _flag(String key, {required bool fallback}) =>
      _prefs.getBool(key) ?? fallback;

  void _setFlag(String key, bool v) {
    _prefs.setBool(key, v);
    notifyListeners();
  }

  Difficulty get difficulty =>
      _enum('difficulty', Difficulty.values, Difficulty.medium);
  set difficulty(Difficulty v) => _setEnum('difficulty', v);

  RiskStyle get partner =>
      _enum('partner', RiskStyle.values, RiskStyle.balanced);
  set partner(RiskStyle v) => _setEnum('partner', v);

  Speed get speed => _enum('speed', Speed.values, Speed.normal);
  set speed(Speed v) => _setEnum('speed', v);

  TableTheme get theme => _enum('theme', TableTheme.values, TableTheme.night);
  set theme(TableTheme v) => _setEnum('theme', v);

  CardStyle get cards => _enum('cards', CardStyle.values, CardStyle.classic);
  set cards(CardStyle v) => _setEnum('cards', v);

  BackStyle get backStyle =>
      _enum('backStyle', BackStyle.values, BackStyle.lattice);
  set backStyle(BackStyle v) => _setEnum('backStyle', v);

  BackColour get backColour =>
      _enum('backColour', BackColour.values, BackColour.match);
  set backColour(BackColour v) => _setEnum('backColour', v);

  /// The ready-made look in use, or null for the player's own mix.
  LookPreset? get preset {
    for (final p in LookPreset.values) {
      if (p.table == theme &&
          p.cards == cards &&
          p.back == backStyle &&
          backColour == BackColour.match) {
        return p;
      }
    }
    return null;
  }

  void usePreset(LookPreset p) {
    _prefs
      ..setString('theme', p.table.name)
      ..setString('cards', p.cards.name)
      ..setString('backStyle', p.back.name)
      ..setString('backColour', BackColour.match.name);
    notifyListeners();
  }

  /// One switch for all sound, next to the separate volumes.
  bool get muted => _flag('muted', fallback: false);
  set muted(bool v) => _setFlag('muted', v);

  double get effectsVolume => _prefs.getDouble('effectsVolume') ?? 0.8;
  set effectsVolume(double v) {
    _prefs.setDouble('effectsVolume', v);
    notifyListeners();
  }

  MusicTrack get music => _enum('music', MusicTrack.values, MusicTrack.lounge);
  set music(MusicTrack v) => _setEnum('music', v);

  double get musicVolume => _prefs.getDouble('musicVolume') ?? 0.4;
  set musicVolume(double v) {
    _prefs.setDouble('musicVolume', v);
    notifyListeners();
  }

  Rotation get rotation =>
      _enum('rotation', Rotation.values, Rotation.landscape);
  set rotation(Rotation v) => _setEnum('rotation', v);

  bool get haptics => _flag('haptics', fallback: true);
  set haptics(bool v) => _setFlag('haptics', v);

  bool get hints => _flag('hints', fallback: true);
  set hints(bool v) => _setFlag('hints', v);

  bool get tapTwice => _flag('tapTwice', fallback: false);
  set tapTwice(bool v) => _setFlag('tapTwice', v);

  bool get fourColours => _flag('fourColours', fallback: false);
  set fourColours(bool v) => _setFlag('fourColours', v);

  Rules get rules {
    final r = _rules;
    // The rule book may have been chosen before these rules existed.
    final book = r.copyWith(
      lastOpens: _prefs.containsKey('ruleLastOpens') ? null : false,
      pairWaits: _prefs.containsKey('rulePairWaits') ? null : true,
    );
    return book == RulePreset.ruleBook.rules ? book : r;
  }

  Rules get _rules => Rules(
    lastOpens: _flag('ruleLastOpens', fallback: true),
    pairWaits: _flag('rulePairWaits', fallback: false),
    pair: _flag('rulePair', fallback: true),
    doubling: _flag('ruleDoubling', fallback: true),
    dealerMustBid: _flag('ruleDealer', fallback: false),
    lastTrickPoint: _flag('ruleLastTrick', fallback: true),
    seventh: _flag('ruleSeventh', fallback: true),
    single: _flag('ruleSingle', fallback: true),
    highBids: _flag('ruleHighBids', fallback: false),
    halfPenalty: _flag('ruleHalf', fallback: true),
    minPoints: _minPoints,
    trumpWaits: _flag('ruleTrumpWaits', fallback: false),
    sweep: _flag('ruleSweep', fallback: true),
    minBid: _prefs.getInt('ruleMinBid') ?? 16,
    oneTurn: _flag('ruleOneTurn', fallback: false),
    sameDealer: _flag('ruleSameDealer', fallback: false),
    fourJacks: _flag('ruleFourJacks', fallback: true),
    needTrumps: _flag('ruleNeedTrumps', fallback: true),
    clockwise: _flag('ruleClockwise', fallback: false),
    seventhPoint: _enum(
      'ruleSeventhPoint',
      SeventhPoint.values,
      Rules.seventhBefore(_minPoints),
    ),
    openerTrumps: _flag('ruleOpenerTrumps', fallback: true),
    singlePoints: _prefs.getInt('ruleSinglePoints') ?? 3,
    halfOfGoal: _flag('ruleHalfOfGoal', fallback: false),
    oneMore: _flag('ruleOneMore', fallback: false),
  );
  MinPoints get _minPoints =>
      _enum('ruleMinPoints', MinPoints.values, const Rules().minPoints);
  set rules(Rules r) {
    // Kept aside, so that trying out a preset does not lose them. They may
    // also come from version 1.5, which knew no presets.
    for (final own in [rules, r]) {
      if (own.preset == null) {
        _prefs.setString('rulesMine', jsonEncode(own.toJson()));
      }
    }
    _prefs
      ..setBool('rulePair', r.pair)
      ..setBool('rulePairWaits', r.pairWaits)
      ..setBool('ruleDoubling', r.doubling)
      ..setBool('ruleDealer', r.dealerMustBid)
      ..setBool('ruleLastTrick', r.lastTrickPoint)
      ..setBool('ruleSeventh', r.seventh)
      ..setBool('ruleLastOpens', r.lastOpens)
      ..setBool('ruleSingle', r.single)
      ..setBool('ruleHighBids', r.highBids)
      ..setBool('ruleHalf', r.halfPenalty)
      ..setString('ruleMinPoints', r.minPoints.name)
      ..setBool('ruleTrumpWaits', r.trumpWaits)
      ..setBool('ruleSweep', r.sweep)
      ..setInt('ruleMinBid', r.minBid)
      ..setBool('ruleOneTurn', r.oneTurn)
      ..setBool('ruleSameDealer', r.sameDealer)
      ..setBool('ruleFourJacks', r.fourJacks)
      ..setBool('ruleNeedTrumps', r.needTrumps)
      ..setBool('ruleClockwise', r.clockwise)
      ..setString('ruleSeventhPoint', r.seventhPoint.name)
      ..setBool('ruleOpenerTrumps', r.openerTrumps)
      ..setInt('ruleSinglePoints', r.singlePoints)
      ..setBool('ruleHalfOfGoal', r.halfOfGoal)
      ..setBool('ruleOneMore', r.oneMore);
    notifyListeners();
  }

  /// The player's own mix of rules, if they ever made one.
  Rules? get myRules {
    if (rules.preset == null) return rules;
    try {
      final text = _prefs.getString('rulesMine');
      return text == null ? null : Rules.fromJson(jsonDecode(text) as List);
    } catch (_) {
      return null;
    }
  }

  int get target => _prefs.getInt('target') ?? 6;
  set target(int v) {
    _prefs.setInt('target', v);
    notifyListeners();
  }

  int get played => _prefs.getInt('played') ?? 0;
  int get won => _prefs.getInt('won') ?? 0;

  /// Matches won in a row, up to now.
  int get streak => _prefs.getInt('streak') ?? 0;

  void recordMatch({required bool won}) {
    _prefs
      ..setInt('played', played + 1)
      ..setInt('streak', won ? streak + 1 : 0);
    if (won) _prefs.setInt('won', this.won + 1);
  }

  /// What friends see at a table over Bluetooth.
  String get playerName => _prefs.getString('playerName') ?? '';
  set playerName(String v) {
    _prefs.setString('playerName', v);
    notifyListeners();
  }

  /// A random number that lets a friend's phone give you your seat back after
  /// a lost connection. It says nothing about you or your phone.
  String get playerId {
    if (_prefs.getString('playerId') case final id?) return id;
    final random = Random.secure();
    final id = [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    _prefs.setString('playerId', id);
    return id;
  }

  /// Tables this phone has joined, the last one first. A phone can only be
  /// found for a few minutes, but can be called again at any time.
  List<KnownTable> get knownTables {
    try {
      return [
        for (final t in jsonDecode(_prefs.getString('tables') ?? '[]') as List)
          KnownTable.fromJson(t as List),
      ];
    } catch (_) {
      return const [];
    }
  }

  void rememberTable(KnownTable table) => _prefs.setString(
    'tables',
    jsonEncode([
      table.toJson(),
      for (final t
          in knownTables.where((t) => t.address != table.address).take(5))
        t.toJson(),
    ]),
  );

  void save(Game g) => _prefs.setString('match', jsonEncode(g.toJson()));
  void clearMatch() => _prefs.remove('match');

  /// The unfinished match, or null.
  Game? loadMatch() => _load('match', Game.fromJson);

  /// The unfinished match of a table with friends, kept by its host.
  void saveTable(SavedTable t) =>
      _prefs.setString('table', jsonEncode(t.toJson()));
  void clearTable() => _prefs.remove('table');
  SavedTable? loadTable() => _load('table', SavedTable.fromJson);

  /// Reads something saved. If it is damaged it is dropped, not fatal.
  T? _load<T>(String key, T Function(Map<String, dynamic>) read) {
    final text = _prefs.getString(key);
    if (text == null) return null;
    try {
      return read(jsonDecode(text) as Map<String, dynamic>);
    } catch (_) {
      _prefs.remove(key);
      return null;
    }
  }
}

/// A match with friends and who sat where.
class SavedTable {
  const SavedTable(this.game, this.friends);
  final Game game;

  /// Seat number of each friend, by [Store.playerId].
  final Map<String, int> friends;

  Map<String, dynamic> toJson() => {'game': game.toJson(), 'friends': friends};
  static SavedTable fromJson(Map<String, dynamic> j) => SavedTable(
    Game.fromJson(j['game'] as Map<String, dynamic>),
    (j['friends'] as Map).cast<String, int>(),
  );
}

/// A friend's phone that this one has played with.
class KnownTable {
  const KnownTable(this.address, this.phone, this.host);
  final String address, phone;

  /// What the friend called themself.
  final String host;

  List<String> toJson() => [address, phone, host];
  static KnownTable fromJson(List<dynamic> j) =>
      KnownTable(j[0] as String, j[1] as String, j[2] as String);
}
