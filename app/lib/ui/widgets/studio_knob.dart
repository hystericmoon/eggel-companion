import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../speaker/volume_curve.dart';
import '../motion/spring.dart';
import '../theme/palette.dart';
import 'control_area.dart';

const _start = 0.75 * pi;
const _sweep = 1.5 * pi;

/// The volume knob. Grab the knob to turn it from where it is; press one of
/// the lights around it to jump there. It stops hard at [cap].
class StudioKnob extends StatefulWidget {
  const StudioKnob({
    super.key,
    required this.value,
    required this.accent,
    this.cap = 100,
    this.enabled = true,
    required this.onChanged,
  });

  final double value;
  final int cap;
  final Color accent;
  final bool enabled;
  final ValueChanged<int> onChanged;

  @override
  State<StudioKnob> createState() => _StudioKnobState();
}

class _StudioKnobState extends State<StudioKnob>
    with SingleTickerProviderStateMixin {
  late final _s = Spring(this, widget.value, stiffness: 300, damping: 0.8);
  bool _held = false;
  bool _turning = false;
  double _angle = 0;
  double _exact = 0;

  @override
  void didUpdateWidget(StudioKnob old) {
    super.didUpdateWidget(old);
    if (!_held && widget.value != _s.target) _s.go(widget.value);
  }

  @override
  void dispose() {
    _s.dispose();
    super.dispose();
  }

  void _set(double v) {
    final n = v.round().clamp(0, widget.cap);
    if (n == _s.target) return;
    _s.go(n.toDouble());
    widget.onChanged(n);
  }

  static bool _onKnob(Offset d, Size size) => d.distance < size.width * 0.4;

  void _down(Offset at, Size size) {
    _held = true;
    final d = at - size.center(Offset.zero);
    _angle = d.direction;
    _exact = _s.target;
    _turning = _onKnob(d, size);
    if (!_turning) _jump(d, press: true);
  }

  void _jump(Offset d, {bool press = false}) {
    final q = (d.direction - _start + 4 * pi) % (2 * pi);
    final inGap = q > _sweep;
    // The gap at the bottom sits between silent and full volume. A press there
    // does nothing, and a drag can't leap across it.
    if (inGap) {
      if (press) return;
      if (_s.target <= 25) _set(0);
      if (_s.target >= 75) _set(100);
      return;
    }
    final v = q / _sweep * 100;
    if (press || (v - _s.target).abs() <= 50) _set(v);
  }

  void _move(Offset at, Size size) {
    final d = at - size.center(Offset.zero);
    if (!_turning) return _jump(d);
    var turn = d.direction - _angle;
    if (turn > pi) turn -= 2 * pi;
    if (turn < -pi) turn += 2 * pi;
    _angle = d.direction;
    _exact = (_exact + turn / _sweep * 100).clamp(0, widget.cap.toDouble());
    _set(_exact);
  }

  @override
  Widget build(BuildContext context) => ControlArea(
    label: 'Volume',
    value: '${widget.value.round()}',
    enabled: widget.enabled,
    radius: 200,
    grabs: (at, size) => _onKnob(at - size.center(Offset.zero), size),
    onDown: _down,
    onMove: _move,
    onUp: () => _held = false,
    onStep: (d) => _set(stepPercent(_s.target, up: d > 0)),
    onWheel: (d) => _set(_s.target + d * 2),
    child: CustomPaint(
      size: const Size.square(270),
      painter: _KnobPainter(_s, widget.cap, widget.accent),
    ),
  );
}

class _KnobPainter extends CustomPainter {
  _KnobPainter(this.s, this.cap, this.accent) : super(repaint: s);

  final Spring s;
  final int cap;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 270;
    canvas.scale(k);
    const c = Offset(135, 135);
    final n = (s.x / 100).clamp(0.0, 1.0);
    final hot = (s.v.abs() / 200).clamp(0.0, 1.0);

    // The ring of lights, brighter while it moves fast.
    final glow = Paint()
      ..color = accent.withValues(alpha: 0.8)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 + hot * 6);
    final fill = Paint();
    for (var i = 0; i <= 40; i++) {
      final f = i / 40;
      final at = c + Offset.fromDirection(_start + f * _sweep, 124);
      final on = n > 0 && f <= n + 0.002;
      final over = f > cap / 100 + 0.002;
      if (on) canvas.drawCircle(at, 4.4 + hot * 1.2, glow);
      fill.color = on
          ? accent
          : over
          ? const Color(0x1AFFFFFF)
          : const Color(0x38FFFFFF);
      canvas.drawCircle(at, over ? 2 : 3.4 + (on ? hot * 1.2 : 0), fill);
    }

    // The knob: shadow, rim, grips that turn with it, and the face.
    canvas.drawCircle(
      c + const Offset(0, 12),
      102,
      Paint()
        ..color = const Color(0xCC000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11),
    );
    canvas.drawCircle(c, 104, Paint()..color = const Color(0xFF0B0B0C));
    canvas.drawCircle(
      c,
      100,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 35),
          const Offset(0, 235),
          const [Color(0xFF55555C), Color(0xFF2A2A2E), Color(0xFF151517)],
          const [0, 0.5, 1],
        ),
    );
    final line = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2
      ..color = const Color(0x99000000);
    for (var i = 0; i < 72; i++) {
      final a = i / 72 * 2 * pi + n * _sweep;
      canvas.drawLine(
        c + Offset.fromDirection(a, 91),
        c + Offset.fromDirection(a, 98),
        line,
      );
    }
    canvas.drawCircle(
      c,
      88,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 47),
          const Offset(0, 223),
          const [Color(0xFF2D2D31), Color(0xFF19191B)],
        ),
    );

    // The pointer.
    final a = _start + n * _sweep;
    final from = c + Offset.fromDirection(a, 62);
    final to = c + Offset.fromDirection(a, 78);
    final pointer = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 6
      ..color = accent;
    canvas.drawLine(
      from,
      to,
      Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 6
        ..color = accent.withValues(alpha: 0.8)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawLine(from, to, pointer);

    paintText(
      canvas,
      '${(n * 100).round()}',
      c,
      inter(50 / k, tracking: -0.05, height: 1),
    );
  }

  @override
  bool shouldRepaint(_KnobPainter old) =>
      old.cap != cap || old.accent != accent;
}

/// Draws one line of text centered on [at].
void paintText(Canvas canvas, String text, Offset at, TextStyle style) {
  final t = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
  )..layout();
  t.paint(canvas, at - Offset(t.width / 2, t.height / 2));
  t.dispose();
}
