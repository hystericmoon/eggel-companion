import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// True when the system asks for less motion: springs then jump to the end and
/// the background stands still.
bool get reduceMotion => WidgetsBinding
    .instance
    .platformDispatcher
    .accessibilityFeatures
    .disableAnimations;

/// A number on a spring. [go] sets where it should end up; listeners are told
/// on every frame until it rests.
class Spring extends ChangeNotifier {
  Spring(
    TickerProvider vsync,
    this.x, {
    this.stiffness = 420,
    this.damping = 0.72,
    this.rest = 0.01,
  }) : target = x {
    _ticker = vsync.createTicker(_tick);
  }

  final double stiffness;

  /// 1 settles without overshoot; lower values bounce.
  final double damping;

  /// How close to the target counts as arrived.
  final double rest;

  late final Ticker _ticker;
  Duration _last = Duration.zero;

  double x;
  double v = 0;
  double target;

  void go(double to) {
    target = to;
    if (reduceMotion) {
      jump(to);
    } else if (!_ticker.isActive && (x != to || v != 0)) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void jump(double to) {
    _ticker.stop();
    x = target = to;
    v = 0;
    notifyListeners();
  }

  void _tick(Duration now) {
    final dt = ((now - _last).inMicroseconds / 1e6).clamp(0.001, 0.033);
    _last = now;
    for (var i = 0; i < 4; i++) {
      final h = dt / 4;
      v += (stiffness * (target - x) - 2 * damping * sqrt(stiffness) * v) * h;
      x += v * h;
    }
    if ((target - x).abs() < rest && v.abs() < rest * 5) {
      x = target;
      v = 0;
      _ticker.stop();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}
