import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Sends the microphone to the speaker. The Android side is MegaphoneBridge.kt.
abstract class MegaphoneBackend {
  /// "ok", "allowed" when the microphone permission was only just given, or an
  /// error code (see [Megaphone]).
  Future<String> start();
  Future<void> stop();
  Future<({bool on, double level, String error})> poll();
}

class ChannelMegaphone implements MegaphoneBackend {
  static const _channel = MethodChannel('eggel/megaphone');

  @override
  Future<String> start() async =>
      await _channel.invokeMethod<String>('start') ?? 'failed';

  @override
  Future<void> stop() => _channel.invokeMethod<void>('stop');

  @override
  Future<({bool on, double level, String error})> poll() async {
    final m = await _channel.invokeMapMethod<String, dynamic>('poll');
    return (
      on: m?['on'] as bool? ?? false,
      level: (m?['level'] as num?)?.toDouble() ?? 0,
      error: m?['error'] as String? ?? '',
    );
  }
}

/// Pretends to hear a voice, for `main_demo.dart`. No microphone, no sound.
class DemoMegaphone implements MegaphoneBackend {
  bool _on = false;
  int _n = 0;

  @override
  Future<String> start() async {
    _on = true;
    return 'ok';
  }

  @override
  Future<void> stop() async => _on = false;

  @override
  Future<({bool on, double level, String error})> poll() async =>
      (on: _on, level: const [0.2, 0.6, 0.9, 0.5, 0.7][_n++ % 5], error: '');
}

/// The megaphone's state: on while the button is held, or while it is kept on.
class Megaphone extends ChangeNotifier {
  Megaphone(this._backend);

  final MegaphoneBackend _backend;

  bool _held = false;
  bool _kept = false;
  Timer? _timer;
  int _run = 0;

  bool get on => _held || _kept;
  bool get kept => _kept;

  /// How loud the voice is, 0 to 1.
  final level = ValueNotifier<double>(0);

  /// Something the user should know, or empty.
  String message = '';

  static const _messages = {
    'allowed': 'Microphone allowed. Hold the button and talk.',
    'denied': 'Allow the microphone for Eggel in the phone\'s app settings.',
    'noSpeaker': 'Connect the speaker over Bluetooth first.',
    'interrupted': 'Stopped: another app is using the sound.',
    'failed': 'The microphone could not start. Another app may be using it.',
    // Leaving the app is the user's own doing, so it needs no message.
    'background': '',
  };

  void hold(bool v) => _change(() => _held = v);
  void keep(bool v) => _change(() => _kept = v);

  void _change(VoidCallback f) {
    final was = on;
    f();
    if (on != was) on ? _start() : _stop();
    notifyListeners();
  }

  Future<void> _start() async {
    final run = ++_run;
    message = '';
    var code = 'failed';
    try {
      code = await _backend.start();
    } on PlatformException {
      // Reported below.
    }
    if (run != _run) {
      // Released meanwhile. Only the permission question is worth answering.
      if (code == 'allowed' || code == 'denied') _say(code);
      return;
    }
    if (code != 'ok') return _end(code);
    _timer = Timer.periodic(const Duration(milliseconds: 80), (_) async {
      final s = await _backend.poll();
      if (run != _run) return;
      if (s.on) {
        level.value = s.level;
      } else {
        _end(s.error);
      }
    });
  }

  void _say(String code) {
    message = _messages[code] ?? _messages['failed']!;
    notifyListeners();
  }

  /// It stopped by itself.
  void _end(String code) {
    _held = _kept = false;
    _quiet();
    _say(code);
  }

  void _quiet() {
    _run++;
    _timer?.cancel();
    _timer = null;
    level.value = 0;
  }

  void _stop() {
    _quiet();
    unawaited(_backend.stop());
  }

  @override
  void dispose() {
    if (on) _stop();
    level.dispose();
    super.dispose();
  }
}
