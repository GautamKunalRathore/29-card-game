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
  charcoal('Charcoal');

  const TableTheme(this.label);
  final String label;
}

enum CardStyle {
  classic('Classic'),
  large('Large print');

  const CardStyle(this.label);
  final String label;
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
  );
  set rules(Rules r) {
    _prefs
      ..setBool('rulePair', r.pair)
      ..setBool('ruleDoubling', r.doubling)
      ..setBool('ruleDealer', r.dealerMustBid)
      ..setBool('ruleLastTrick', r.lastTrickPoint);
    notifyListeners();
  }

  int get target => _prefs.getInt('target') ?? 6;
  set target(int v) {
    _prefs.setInt('target', v);
    notifyListeners();
  }

  int get played => _prefs.getInt('played') ?? 0;
  int get won => _prefs.getInt('won') ?? 0;

  void recordMatch({required bool won}) {
    _prefs.setInt('played', played + 1);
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
