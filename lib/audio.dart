import 'dart:async';
import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'store.dart';

/// Every short sound in the game. Those with several files pick one at random
/// so repeated cards do not sound mechanical.
enum Sfx {
  shuffle(['shuffle']),
  deal(['deal']),
  card(['place1', 'place2', 'place3', 'place4']),
  gather(['gather'], 0.6),
  trump(['trump'], 0.7),
  handWon(['win'], 0.7),
  handLost(['lose'], 0.6),
  matchWon(['match'], 0.8);

  const Sfx(this.files, [this.gain = 1]);
  final List<String> files;
  final double gain;
}

/// Sound for the game. This base class is silent, which is what tests use.
class GameAudio {
  const GameAudio();

  void play(Sfx sound) {}

  /// Music plays while at least one screen asks for it.
  void requestMusic(Object owner) {}
  void releaseMusic(Object owner) {}
}

/// Plays the bundled sounds, following the volume settings in [store].
class DeviceAudio extends GameAudio with WidgetsBindingObserver {
  DeviceAudio(this.store) {
    WidgetsBinding.instance.addObserver(this);
    store.addListener(_syncMusic);
    unawaited(_quietly(_load));
  }

  final Store store;
  final _random = Random();
  final _effects = <String, AudioPlayer>{};
  final _music = AudioPlayer(playerId: 'music');
  final _owners = <Object>{};
  bool _background = false;

  /// Track loaded in [_music], or null when nothing is playing.
  MusicTrack? _playing;
  bool _syncing = false, _again = false;

  static const _platform = MethodChannel('twentynine/audio');

  /// Sound is decoration: a failure must never disturb the game.
  Future<void> _quietly(Future<void> Function() body) async {
    try {
      await body();
    } catch (e) {
      debugPrint('Audio: $e');
    }
  }

  Future<void> _load() async {
    // Effects mix with whatever else the phone is playing.
    final mix = AudioContext(
      android: const AudioContextAndroid(
        contentType: AndroidContentType.sonification,
        usageType: AndroidUsageType.game,
        audioFocus: AndroidAudioFocus.none,
      ),
    );
    await Future.wait([
      for (final file in Sfx.values.expand((s) => s.files))
        () async {
          final player = AudioPlayer(playerId: file);
          await player.setAudioContext(mix);
          await player.setPlayerMode(PlayerMode.lowLatency);
          await player.setReleaseMode(ReleaseMode.stop);
          await player.setSource(AssetSource('audio/$file.ogg'));
          _effects[file] = player;
        }(),
    ]);
  }

  @override
  void play(Sfx sound) {
    // Each deal is a chance to start music that another app was in the way of.
    if (sound == Sfx.shuffle) _syncMusic();
    final volume = store.effectsVolume * sound.gain;
    if (store.muted || volume == 0 || _background) return;
    final file = sound.files[_random.nextInt(sound.files.length)];
    final player = _effects[file];
    if (player == null) return;
    unawaited(
      _quietly(() async {
        await player.stop();
        await player.setVolume(volume);
        await player.resume();
      }),
    );
  }

  @override
  void requestMusic(Object owner) {
    _owners.add(owner);
    _syncMusic();
  }

  @override
  void releaseMusic(Object owner) {
    _owners.remove(owner);
    _syncMusic();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Closing the app ends in "detached", which must stay silent too.
    _background =
        state != AppLifecycleState.resumed &&
        state != AppLifecycleState.inactive;
    _syncMusic();
  }

  MusicTrack? get _wanted {
    final silent = store.muted || store.musicVolume == 0 || _background;
    if (silent || _owners.isEmpty || store.music == MusicTrack.off) return null;
    return store.music;
  }

  /// Brings the player in line with the settings, one change at a time.
  Future<void> _syncMusic() async {
    if (_syncing) {
      _again = true;
      return;
    }
    _syncing = true;
    do {
      _again = false;
      await _quietly(_applyMusic);
    } while (_again);
    _syncing = false;
  }

  Future<void> _applyMusic() async {
    final want = _wanted;
    if (want == null) {
      if (_playing == null) return;
      _playing = null;
      return _music.stop();
    }
    // Background music sits well under the card sounds.
    final volume = store.musicVolume * 0.6;
    if (want == _playing) return _music.setVolume(volume);
    // Leave the player's own songs or podcast alone.
    if (_playing == null &&
        await _platform.invokeMethod<bool>('otherMusicPlaying') == true) {
      return;
    }
    await _music.setAudioContext(
      AudioContext(
        android: const AudioContextAndroid(
          usageType: AndroidUsageType.game,
          audioFocus: AndroidAudioFocus.gain,
        ),
      ),
    );
    await _music.setReleaseMode(ReleaseMode.loop);
    await _music.play(AssetSource('audio/${want.file}.ogg'), volume: volume);
    _playing = want;
  }
}
