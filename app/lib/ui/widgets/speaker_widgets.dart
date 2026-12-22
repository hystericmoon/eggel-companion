import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../motion/ambient.dart';
import '../motion/pointer_field.dart';
import '../motion/spring.dart';
import '../theme/palette.dart';
import 'control_area.dart';

const _easeOut = Cubic(0.23, 1, 0.32, 1);

/// The battery as ten cells that fill up one after the other. Red at 20% or
/// lower; empty when [percent] is unknown.
class PowerCells extends StatefulWidget {
  const PowerCells({super.key, required this.percent});

  final int? percent;

  @override
  State<PowerCells> createState() => _PowerCellsState();
}

class _PowerCellsState extends State<PowerCells>
    with SingleTickerProviderStateMixin {
  late final _charge = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1280),
  );

  void _fill() => reduceMotion ? _charge.value = 1 : _charge.forward(from: 0);

  @override
  void initState() {
    super.initState();
    if (widget.percent != null) _fill();
  }

  @override
  void didUpdateWidget(PowerCells old) {
    super.didUpdateWidget(old);
    if (old.percent == null && widget.percent != null) _fill();
  }

  @override
  void dispose() {
    _charge.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: widget.percent == null
        ? 'Battery level unknown'
        : 'Battery ${widget.percent} percent',
    child: SizedBox(
      height: 72,
      width: double.infinity,
      child: CustomPaint(painter: _CellsPainter(_charge, widget.percent ?? 0)),
    ),
  );
}

class _CellsPainter extends CustomPainter {
  _CellsPainter(this.charge, this.percent) : super(repaint: charge);

  final Animation<double> charge;
  final int percent;

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 5.0;
    final w = (size.width - 9 * gap) / 10;
    final color = percent <= 20 ? const Color(0xFFFF4D4D) : eggelInk;
    final ms = charge.value * 1280;
    for (var i = 0; i < 10; i++) {
      final cell = RRect.fromRectAndRadius(
        Rect.fromLTWH(i * (w + gap), 0, w, size.height),
        const Radius.circular(7),
      );
      canvas.drawRRect(cell, Paint()..color = eggelWell2);
      final full = (percent / 10 - i).clamp(0.0, 1.0);
      final t = _easeOut.transform(((ms - 200 - i * 70) / 450).clamp(0.0, 1.0));
      if (full * t == 0) continue;
      canvas
        ..save()
        ..clipRRect(cell)
        ..drawRect(
          cell.outerRect.shift(Offset(0, size.height * (1 - t))),
          Paint()..color = color.withValues(alpha: full * t),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_CellsPainter old) => old.percent != percent;
}

/// A button that has to be held for a moment, so it can't go off by accident.
/// While [busy] it stays filled and a tap calls [onCancel].
class HoldButton extends StatefulWidget {
  const HoldButton({
    super.key,
    required this.label,
    required this.busyLabel,
    required this.busy,
    required this.accent,
    required this.onHeld,
    required this.onCancel,
  });

  final String label;
  final String busyLabel;
  final bool busy;
  final Color accent;

  /// Null turns the button off.
  final VoidCallback? onHeld;
  final VoidCallback onCancel;

  @override
  State<HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<HoldButton>
    with SingleTickerProviderStateMixin {
  static const _seconds = 1.5;

  final _fill = ValueNotifier<double>(0);
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  bool _held = false;
  bool _fired = false;
  bool _ring = false;

  @override
  void initState() {
    super.initState();
    if (widget.busy) _fill.value = 1;
  }

  @override
  void didUpdateWidget(HoldButton old) {
    super.didUpdateWidget(old);
    if (widget.busy != old.busy) _wake();
  }

  void _wake() {
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  Offset _from = Offset.zero;

  void _hold(bool on) {
    if (widget.onHeld == null || _held == on) return;
    if (on && widget.busy) return widget.onCancel();
    setState(() => _held = on);
    if (on) _fired = false;
    _wake();
  }

  void _tick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    final filling = (_held && !_fired) || widget.busy;
    final speed = widget.busy ? 5 : 1 / _seconds;
    _fill.value = (_fill.value + (filling ? dt * speed : -dt * 5)).clamp(0, 1);
    if (_fill.value == 1 && _held && !_fired && !widget.busy) {
      _fired = true;
      widget.onHeld?.call();
    }
    if (_fill.value == (filling ? 1 : 0)) _ticker.stop();
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    final k = e.logicalKey;
    if (k != LogicalKeyboardKey.enter && k != LogicalKeyboardKey.space) {
      return KeyEventResult.ignored;
    }
    if (e is KeyDownEvent) _hold(true);
    if (e is KeyUpEvent) _hold(false);
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.onHeld != null;
    final label = widget.busy ? widget.busyLabel : widget.label;
    return Semantics(
      container: true,
      button: true,
      enabled: on,
      label: label,
      onTap: !on ? null : (widget.busy ? widget.onCancel : widget.onHeld),
      child: ExcludeSemantics(
        child: Focus(
          canRequestFocus: on,
          onKeyEvent: _key,
          onFocusChange: (f) {
            setState(() => _ring = f);
            if (!f) _hold(false);
          },
          child: MouseRegion(
            cursor: on ? SystemMouseCursors.click : MouseCursor.defer,
            onExit: (_) => _hold(false),
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) {
                PointerField.maybeOf(context)?.claim(e.pointer);
                _from = e.position;
                _hold(true);
              },
              // A finger that moves is scrolling, not holding.
              onPointerMove: (e) {
                if ((e.position - _from).distance > kTouchSlop) _hold(false);
              },
              onPointerUp: (_) => _hold(false),
              onPointerCancel: (_) => _hold(false),
              child: AnimatedScale(
                scale: _held ? 0.97 : 1,
                duration: const Duration(milliseconds: 160),
                curve: _easeOut,
                child: FocusRing(
                  show: _ring && !_held,
                  radius: 15,
                  child: CustomPaint(
                    painter: _HoldPainter(_fill, widget.accent),
                    child: SizedBox(
                      height: 48,
                      width: double.infinity,
                      child: Center(
                        child: ValueListenableBuilder(
                          valueListenable: _fill,
                          builder: (_, f, _) => Text(
                            label,
                            maxLines: 1,
                            style: inter(
                              15,
                              color: !on
                                  ? eggelDim
                                  : f > 0.5
                                  ? eggelOnInk
                                  : eggelInk,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HoldPainter extends CustomPainter {
  _HoldPainter(this.fill, this.accent) : super(repaint: fill);

  final ValueNotifier<double> fill;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(15),
    );
    canvas
      ..drawRRect(shape, Paint()..color = eggelWell2)
      ..clipRRect(shape)
      ..drawRect(
        Rect.fromLTWH(0, 0, size.width * fill.value, size.height),
        Paint()..color = accent,
      );
  }

  @override
  bool shouldRepaint(_HoldPainter old) => old.accent != accent;
}

/// The glowing ring next to the track title. It wobbles while music plays and
/// calms down when it is paused. Decoration: it does not follow the sound.
class Orb extends StatefulWidget {
  const Orb({super.key, required this.palette, required this.active});

  final EggelPalette palette;
  final bool active;

  @override
  State<Orb> createState() => _OrbState();
}

class _OrbState extends State<Orb> {
  static double _wanted(bool active) => active ? 1 : 0.12;

  late final _energy = _Energy(_wanted(widget.active));

  @override
  void didUpdateWidget(Orb old) {
    super.didUpdateWidget(old);
    _energy.target = _wanted(widget.active);
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(
        size: const Size.square(230),
        painter: _OrbPainter(_energy, widget.palette),
      ),
    ),
  );
}

/// How much the orb moves; eases toward [target] in about a second.
class _Energy {
  _Energy(this.target) : _x = target;
  double target;
  double _x;
  double _last = 0;

  double at(double time) {
    final dt = (time - _last).clamp(0.0, 0.1);
    _last = time;
    return _x = reduceMotion ? target : target + (_x - target) * exp(-3 * dt);
  }
}

class _OrbPainter extends CustomPainter {
  _OrbPainter(this.energy, this.palette)
    : super(repaint: AmbientClock.instance);

  final _Energy energy;
  final EggelPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final t = AmbientClock.instance.time;
    final e = energy.at(t);
    final k = size.width / 460;
    canvas.saveLayer(Offset.zero & size, Paint());
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..scale(k);
    final colors = [palette.accent, palette.glow2, palette.glow3];
    for (var j = 0; j < 3; j++) {
      final path = Path();
      for (var i = 0; i < 120; i++) {
        final a = i / 120 * 2 * pi;
        final r =
            150 +
            e *
                (13 * sin(a * 3 + t * 1.3 + j * 2) +
                    9 * sin(a * 5 - t * 1.8 + j) +
                    5 * sin(a * 8 + t * 3.1 * (j + 1) / 2)) -
            j * 6;
        final p = Offset.fromDirection(a, r);
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      path.close();
      final c = colors[j];
      canvas.drawPath(
        path,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = RadialGradient(
            colors: [
              c.withValues(alpha: 0),
              c.withValues(alpha: 0),
              c.withValues(alpha: 0.33),
              c.withValues(alpha: 0.93),
            ],
            stops: const [0, 0.38, 0.83, 1],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: 185)),
      );
      canvas.drawPath(
        path,
        Paint()
          ..blendMode = BlendMode.plus
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = c,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OrbPainter old) => old.palette != palette;
}

/// Text with a soft light that sweeps across it every five seconds.
class ShinyText extends StatelessWidget {
  const ShinyText(this.text, {super.key, required this.style, this.align});

  final String text;
  final TextStyle style;
  final TextAlign? align;

  @override
  Widget build(BuildContext context) {
    // Room for the tails of letters like g, which hang below the line and
    // would otherwise fall outside the light.
    final text = Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        this.text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: align,
        style: style,
      ),
    );
    if (reduceMotion) return text;
    return AnimatedBuilder(
      animation: AmbientClock.instance,
      child: text,
      builder: (_, child) => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) {
          final x =
              r.width * (-0.25 + 3 * (AmbientClock.instance.time / 5 % 1));
          final half = r.width * 0.2;
          return LinearGradient(
            colors: const [eggelInk, Color(0x88FFFFFF), eggelInk],
            begin: Alignment.topLeft,
            end: const Alignment(1, 0.36),
          ).createShader(Rect.fromLTWH(x - half, 0, half * 2, half * 2));
        },
        child: child,
      ),
    );
  }
}
