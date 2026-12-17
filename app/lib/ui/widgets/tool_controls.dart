import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../motion/spring.dart';
import '../theme/palette.dart';
import 'control_area.dart';
import 'studio_knob.dart' show paintText;

/// "07:05" from minutes since midnight.
String clockText(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
    '${(minutes % 60).toString().padLeft(2, '0')}';

final _axis = inter(13, weight: 400, color: eggelDim);

// ---- Ruler (sleep timer) ---------------------------------------------------

/// A ruler of minutes that slides under a fixed line. It can be flicked and
/// settles on a whole minute.
class MinuteRuler extends StatefulWidget {
  const MinuteRuler({
    super.key,
    required this.minutes,
    required this.accent,
    required this.onChanged,
    required this.onSettled,
  });

  static const max = 120;

  final int minutes;
  final Color accent;

  /// On every whole minute that passes under the line.
  final ValueChanged<int> onChanged;

  /// Once it has come to rest after being moved.
  final ValueChanged<int> onSettled;

  @override
  State<MinuteRuler> createState() => _MinuteRulerState();
}

class _MinuteRulerState extends State<MinuteRuler>
    with SingleTickerProviderStateMixin {
  static const _perMinute = 9.0;

  late final _x = ValueNotifier(widget.minutes.toDouble());
  late final Ticker _ticker = createTicker(_tick);
  late int _told = widget.minutes;
  bool _held = false;
  double _speed = 0; // minutes per frame
  double _lastX = 0;
  final _since = Stopwatch();

  bool get _busy => _held || _ticker.isActive;

  @override
  void didUpdateWidget(MinuteRuler old) {
    super.didUpdateWidget(old);
    if (!_busy && widget.minutes != _told) {
      _told = widget.minutes;
      _x.value = widget.minutes.toDouble();
    }
  }

  void _moveTo(double x) {
    _x.value = x.clamp(1.0, MinuteRuler.max.toDouble());
    final n = _x.value.round();
    if (n == _told) return;
    _told = n;
    widget.onChanged(n);
  }

  void _down(Offset at, Size _) {
    _held = true;
    _speed = 0;
    _lastX = at.dx;
    _ticker.stop();
  }

  void _move(Offset at, Size _) {
    final d = (_lastX - at.dx) / _perMinute;
    _lastX = at.dx;
    _speed = reduceMotion ? 0 : d.clamp(-4, 4);
    _since
      ..reset()
      ..start();
    _moveTo(_x.value + d);
  }

  void _up() {
    _held = false;
    if (_since.elapsedMilliseconds > 80) _speed = 0;
    if (!_ticker.isActive) _ticker.start();
  }

  void _tick(Duration _) {
    _moveTo(_x.value + _speed);
    _speed *= 0.94;
    if (_speed.abs() > 0.05) return;
    final to = _x.value.roundToDouble();
    _moveTo(_x.value + (to - _x.value) * 0.22);
    if ((to - _x.value).abs() < 0.01) {
      _speed = 0;
      _ticker.stop();
      _moveTo(to);
      widget.onSettled(to.round());
    }
  }

  void _step(int d) {
    _ticker.stop();
    _speed = 0;
    _moveTo(_x.value.roundToDouble() + d);
    widget.onSettled(_told);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _x.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ControlArea(
    label: 'Sleep minutes',
    horizontal: true,
    value: '${widget.minutes} minutes',
    onDown: _down,
    onMove: _move,
    onUp: _up,
    onStep: _step,
    onWheel: _step,
    child: SizedBox(
      height: 72,
      width: double.infinity,
      child: CustomPaint(painter: _RulerPainter(_x, widget.accent)),
    ),
  );
}

class _RulerPainter extends CustomPainter {
  _RulerPainter(this.x, this.accent) : super(repaint: x);

  final ValueNotifier<double> x;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.width / 2;
    for (var i = 0; i <= MinuteRuler.max; i++) {
      final p = mid + (i - x.value) * _MinuteRulerState._perMinute;
      if (p < 0 || p > size.width) continue;
      final ink = eggelInk.withValues(alpha: 1 - (p - mid).abs() / mid);
      canvas.drawRect(
        Rect.fromLTWH(p - 0.75, 14, 1.5, i % 5 == 0 ? 24 : 11),
        Paint()..color = ink,
      );
      if (i % 15 == 0) {
        paintText(
          canvas,
          '$i',
          Offset(p, 57),
          inter(13, weight: 400, color: ink),
        );
      }
    }
    final line = Rect.fromLTWH(mid - 1.5, 5, 3, 37);
    canvas
      ..drawRect(
        line,
        Paint()
          ..color = accent.withValues(alpha: 0.9)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      )
      ..drawRect(line, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(_RulerPainter old) => old.accent != accent;
}

// ---- Wave bars (volume cap) ------------------------------------------------

/// A row of bars that fills up to the cap; fast moves push a wave through it.
class WaveSlider extends StatefulWidget {
  const WaveSlider({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  State<WaveSlider> createState() => _WaveSliderState();
}

class _WaveSliderState extends State<WaveSlider>
    with SingleTickerProviderStateMixin {
  late final _s = Spring(
    this,
    widget.value.toDouble(),
    stiffness: 240,
    damping: 1,
  );

  @override
  void didUpdateWidget(WaveSlider old) {
    super.didUpdateWidget(old);
    if (widget.value != _s.target) _s.go(widget.value.toDouble());
  }

  @override
  void dispose() {
    _s.dispose();
    super.dispose();
  }

  void _set(double v) {
    final n = ((v / 5).round() * 5).clamp(5, 100);
    if (n == _s.target) return;
    _s.go(n.toDouble());
    widget.onChanged(n);
  }

  void _to(Offset at, Size size) => _set(at.dx / size.width * 100);

  @override
  Widget build(BuildContext context) => ControlArea(
    label: widget.label,
    horizontal: true,
    value: '${widget.value}',
    radius: 12,
    onDown: _to,
    onMove: _to,
    onStep: (d) => _set(_s.target + d * 5),
    child: SizedBox(
      height: 60,
      width: double.infinity,
      child: CustomPaint(painter: _WavePainter(_s)),
    ),
  );
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.s) : super(repaint: s);

  final Spring s;

  @override
  void paint(Canvas canvas, Size size) {
    const bars = 26, gap = 4.0;
    final w = (size.width - (bars - 1) * gap) / bars;
    final head = s.x / 100 * bars - 0.5;
    final amp = (s.v.abs() / 220).clamp(0.0, 1.0);
    final reach = 1.5 + 5 * amp;
    final way = s.v < 0 ? -1 : 1;
    for (var i = 0; i < bars; i++) {
      // The wave trails behind the moving edge.
      final q = (i - head) * way;
      final r = q < 0 ? reach * 1.6 : reach * 0.7;
      final c = q.abs() < r ? cos(pi * q / 2 / r) : 0.0;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(i * (w + gap) + w / 2, size.height / 2),
            width: w,
            height: 12 + 46 * amp * c * c,
          ),
          const Radius.circular(9),
        ),
        Paint()..color = i <= head + 0.01 ? eggelInk : eggelWell2,
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => false;
}

// ---- Day ring (alarm) ------------------------------------------------------

/// A 24 hour ring: midnight at the top, gold ticks by day and violet ones by
/// night. The dot moves in steps of five minutes.
class DayRing extends StatefulWidget {
  const DayRing({
    super.key,
    required this.minutes,
    required this.accent,
    required this.onChanged,
  });

  final int minutes;
  final Color accent;
  final ValueChanged<int> onChanged;

  @override
  State<DayRing> createState() => _DayRingState();
}

class _DayRingState extends State<DayRing> with SingleTickerProviderStateMixin {
  // Runs past 0 and 1440, so the dot can take the short way over midnight.
  late final _s = Spring(
    this,
    widget.minutes.toDouble(),
    stiffness: 380,
    damping: 0.8,
  );
  late int _minutes = widget.minutes;

  @override
  void didUpdateWidget(DayRing old) {
    super.didUpdateWidget(old);
    if (widget.minutes != _minutes) _go(widget.minutes);
  }

  void _go(int minutes) {
    setState(() => _minutes = minutes);
    var d = (minutes - _s.target) % 1440;
    if (d > 720) d -= 1440;
    _s.go(_s.target + d);
  }

  void _set(double minutes) {
    final m = (minutes / 5).round() * 5 % 1440;
    if (m == _minutes) return;
    _go(m);
    widget.onChanged(m);
  }

  void _to(Offset at, Size size) {
    final a = (at - size.center(Offset.zero)).direction + pi / 2;
    _set(a / (2 * pi) * 1440);
  }

  @override
  void dispose() {
    _s.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ControlArea(
    label: 'Alarm time',
    grabs: (at, size) {
      final c = size.center(Offset.zero);
      final a = _s.target / 1440 * 2 * pi - pi / 2;
      final dot = c + Offset.fromDirection(a, size.width / 2 - 17);
      return (at - dot).distance < 30;
    },
    value: clockText(_minutes),
    radius: 95,
    onDown: _to,
    onMove: _to,
    onStep: (d) => _set(_minutes + d * 5),
    onWheel: (d) => _set(_minutes + d * 5),
    child: CustomPaint(
      size: const Size.square(190),
      painter: _DayPainter(_s, _minutes, widget.accent),
    ),
  );
}

class _DayPainter extends CustomPainter {
  _DayPainter(this.s, this.minutes, this.accent) : super(repaint: s);

  final Spring s;
  final int minutes;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 14;
    final at = s.x % 1440;
    for (var i = 0; i < 48; i++) {
      final a = i / 48 * 2 * pi - pi / 2;
      var d = (i * 30 - at).abs();
      d = min(d, 1440 - d);
      final swell = exp(-pow(d / 55, 2));
      canvas.drawLine(
        c + Offset.fromDirection(a, r - 9 - swell * 5),
        c + Offset.fromDirection(a, r + 3),
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = i % 12 == 0 ? 4 : 2
          ..color = i >= 12 && i < 36
              ? const Color(0xFFE0AA45)
              : const Color(0xFF6A6AA0),
      );
    }
    for (final (i, label) in const ['00', '06', '12', '18'].indexed) {
      final a = i / 4 * 2 * pi - pi / 2;
      paintText(canvas, label, c + Offset.fromDirection(a, r - 25), _axis);
    }
    final dot = c + Offset.fromDirection(at / 1440 * 2 * pi - pi / 2, r - 3);
    canvas
      ..drawCircle(
        dot,
        12,
        Paint()
          ..color = accent.withValues(alpha: 0.8)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      )
      ..drawCircle(dot, 11, Paint()..color = accent);
    paintText(
      canvas,
      clockText(minutes),
      c,
      inter(29, tracking: -0.03, height: 1),
    );
  }

  @override
  bool shouldRepaint(_DayPainter old) =>
      old.minutes != minutes || old.accent != accent;
}

// ---- Night range -----------------------------------------------------------

/// Two handles on a line from 18:00 to 10:00, in whole hours.
class NightRange extends StatefulWidget {
  const NightRange({
    super.key,
    required this.start,
    required this.end,
    required this.accent,
    required this.onChanged,
  });

  /// Minutes since midnight.
  final int start;
  final int end;
  final Color accent;
  final void Function(int start, int end) onChanged;

  @override
  State<NightRange> createState() => _NightRangeState();
}

const _hours = 16;
const _inset = 11.0;

class _NightRangeState extends State<NightRange> with TickerProviderStateMixin {
  late final _a = Spring(
    this,
    _hour(widget.start),
    stiffness: 520,
    damping: .9,
  );
  late final _b = Spring(this, _hour(widget.end), stiffness: 520, damping: .9);
  int _grabbed = 0;

  /// Hours after 18:00, kept on the line.
  static double _hour(int minutes) {
    final h = (minutes - 18 * 60) % 1440 / 60;
    // Times off the line sit at the nearest end.
    return h <= _hours ? h : (h < 20 ? _hours.toDouble() : 0);
  }

  static int _minutes(double h) => (h.round() * 60 + 18 * 60) % 1440;

  @override
  void didUpdateWidget(NightRange old) {
    super.didUpdateWidget(old);
    if (widget.start != old.start) _a.go(_hour(widget.start));
    if (widget.end != old.end) _b.go(_hour(widget.end));
  }

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  void _put(int handle, double h) {
    final a = _hour(widget.start), b = _hour(widget.end);
    if (handle == 0) {
      final to = h.roundToDouble().clamp(0.0, max<double>(0, b - 1));
      if (to != a) widget.onChanged(_minutes(to), widget.end);
    } else {
      final to = h.roundToDouble().clamp(
        min<double>(a + 1, _hours.toDouble()),
        _hours.toDouble(),
      );
      if (to != b) widget.onChanged(widget.start, _minutes(to));
    }
  }

  double _at(Offset at, Size size) =>
      (at.dx - _inset) / (size.width - 2 * _inset) * _hours;

  @override
  Widget build(BuildContext context) => ControlArea(
    label: 'Night hours',
    horizontal: true,
    value: '${clockText(widget.start)} to ${clockText(widget.end)}',
    onDown: (at, size) {
      final h = _at(at, size);
      _grabbed = (h - _a.target).abs() <= (h - _b.target).abs() ? 0 : 1;
      _put(_grabbed, h);
    },
    onMove: (at, size) => _put(_grabbed, _at(at, size)),
    // Keys move the handle that was used last.
    onStep: (d) => _put(_grabbed, (_grabbed == 0 ? _a : _b).target + d),
    child: SizedBox(
      height: 60,
      width: double.infinity,
      child: CustomPaint(painter: _RangePainter(_a, _b, widget.accent)),
    ),
  );
}

class _RangePainter extends CustomPainter {
  _RangePainter(this.a, this.b, this.accent)
    : super(repaint: Listenable.merge([a, b]));

  final Spring a;
  final Spring b;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    double x(double h) => _inset + h / _hours * (size.width - 2 * _inset);
    RRect line(double from, double to) =>
        RRect.fromLTRBR(from, 18, to, 22, const Radius.circular(4));
    canvas
      ..drawRRect(line(0, size.width), Paint()..color = eggelWell2)
      ..drawRRect(
        line(x(a.x), x(b.x)),
        Paint()
          ..color = accent.withValues(alpha: 0.5)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      )
      ..drawRRect(line(x(a.x), x(b.x)), Paint()..color = accent);
    for (final s in [a, b]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x(s.x), 20), width: 22, height: 22),
          const Radius.circular(8),
        ),
        Paint()..color = eggelInk,
      );
    }
    for (var h = 0; h <= _hours; h += 4) {
      paintText(
        canvas,
        '${(18 + h) % 24}'.padLeft(2, '0'),
        Offset(x(h.toDouble()), 49),
        _axis,
      );
    }
  }

  @override
  bool shouldRepaint(_RangePainter old) => old.accent != accent;
}
