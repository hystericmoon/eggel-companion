import 'dart:async';

import 'package:flutter/widgets.dart';

import 'spring.dart';

/// One slow clock for everything that moves on its own: the aurora, the orb
/// and the shine on the title. Each frame redraws the whole page, so sharing
/// the ticks is what keeps an idle window cheap. It ticks 30 times a second,
/// half as often when the window is not in focus, and not at all when hidden.
class AmbientClock extends ChangeNotifier with WidgetsBindingObserver {
  AmbientClock._();
  static final instance = AmbientClock._();

  final _watch = Stopwatch();
  Timer? _timer;

  /// Seconds since the first listener. Starts a little way in, where the
  /// aurora already looks good.
  double get time => 4 + _watch.elapsedMicroseconds / 1e6;

  @override
  void addListener(VoidCallback listener) {
    final first = !hasListeners;
    super.addListener(listener);
    if (!first) return;
    WidgetsBinding.instance.addObserver(this);
    _run(WidgetsBinding.instance.lifecycleState);
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (hasListeners) return;
    WidgetsBinding.instance.removeObserver(this);
    _stop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _run(state);

  void _stop() {
    _timer?.cancel();
    _timer = null;
    _watch.stop();
  }

  void _run(AppLifecycleState? state) {
    _stop();
    final ms = switch (state) {
      null || AppLifecycleState.resumed => 33,
      AppLifecycleState.inactive => 66,
      _ => 0,
    };
    if (ms == 0 || reduceMotion) return;
    _watch.start();
    _timer = Timer.periodic(
      Duration(milliseconds: ms),
      (_) => notifyListeners(),
    );
  }
}
