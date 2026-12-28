import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

/// Keeps the screen on while somebody plays, even if they think for longer
/// than the phone would wait. It may go dark again some time after the last
/// touch, in case the phone was put away.
class Awake {
  static const _channel = MethodChannel('twentynine/screen');
  static const patience = Duration(minutes: 3);

  Timer? _timer;

  void start() {
    GestureBinding.instance.pointerRouter.addGlobalRoute(_touched);
    _stay();
  }

  void stop() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_touched);
    _timer?.cancel();
    _timer = null;
    _set(on: false);
  }

  void _touched(PointerEvent event) {
    if (event is PointerDownEvent) _stay();
  }

  void _stay() {
    if (_timer?.isActive != true) _set(on: true);
    _timer?.cancel();
    _timer = Timer(patience, () => _set(on: false));
  }

  static Future<void> _set({required bool on}) async {
    try {
      await _channel.invokeMethod<void>('keepOn', on);
    } on MissingPluginException {
      // Only phones have this.
    } on PlatformException {
      // Then the screen goes dark as usual.
    }
  }
}
