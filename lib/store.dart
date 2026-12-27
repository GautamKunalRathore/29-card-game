import 'dart:convert';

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

/// Everything kept on the device: settings, the unfinished match and totals.
class Store {
  Store(this._prefs);
  final SharedPreferences _prefs;

  static Future<Store> open() async =>
      Store(await SharedPreferences.getInstance());

  T _enum<T extends Enum>(String key, List<T> values, T fallback) =>
      values.asNameMap()[_prefs.getString(key)] ?? fallback;

  Difficulty get difficulty =>
      _enum('difficulty', Difficulty.values, Difficulty.medium);
  set difficulty(Difficulty v) => _prefs.setString('difficulty', v.name);

  Speed get speed => _enum('speed', Speed.values, Speed.normal);
  set speed(Speed v) => _prefs.setString('speed', v.name);

  bool get haptics => _prefs.getBool('haptics') ?? true;
  set haptics(bool v) => _prefs.setBool('haptics', v);

  int get target => _prefs.getInt('target') ?? 6;
  set target(int v) => _prefs.setInt('target', v);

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
