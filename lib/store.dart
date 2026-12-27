import 'dart:convert';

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

  static Future<Store> open() async =>
      Store(await SharedPreferences.getInstance());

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

  Rules get rules => Rules(
    pair: _flag('rulePair', fallback: true),
    doubling: _flag('ruleDoubling', fallback: true),
    dealerMustBid: _flag('ruleDealer', fallback: false),
    lastTrickPoint: _flag('ruleLastTrick', fallback: false),
    seventh: _flag('ruleSeventh', fallback: true),
    single: _flag('ruleSingle', fallback: true),
    highBids: _flag('ruleHighBids', fallback: false),
    halfPenalty: _flag('ruleHalf', fallback: false),
  );
  set rules(Rules r) {
    _prefs
      ..setBool('rulePair', r.pair)
      ..setBool('ruleDoubling', r.doubling)
      ..setBool('ruleDealer', r.dealerMustBid)
      ..setBool('ruleLastTrick', r.lastTrickPoint)
      ..setBool('ruleSeventh', r.seventh)
      ..setBool('ruleSingle', r.single)
      ..setBool('ruleHighBids', r.highBids)
      ..setBool('ruleHalf', r.halfPenalty);
    notifyListeners();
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

  void save(Game g) => _prefs.setString('match', jsonEncode(g.toJson()));
  void clearMatch() => _prefs.remove('match');

  /// The unfinished match, or null. A damaged save is dropped, not fatal.
  Game? loadMatch() {
    final text = _prefs.getString('match');
    if (text == null) return null;
    try {
      return Game.fromJson(jsonDecode(text) as Map<String, dynamic>);
    } catch (_) {
      clearMatch();
      return null;
    }
  }
}
