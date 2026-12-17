import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../theme/palette.dart';
import 'ambient.dart';
import 'pointer_field.dart';
import 'spring.dart';

/// The window background: drifting aurora light with a grid of dots over it.
class Backdrop extends StatelessWidget {
  const Backdrop({super.key, required this.palette, required this.child});

  final EggelPalette palette;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return PointerArea(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(
            child: RepaintBoundary(child: _Aurora(palette: palette)),
          ),
          ExcludeSemantics(
            child: RepaintBoundary(child: _DotGrid(accent: palette.accent)),
          ),
          child,
        ],
      ),
    );
  }
}

// ---- Aurora ----------------------------------------------------------------

class _Aurora extends StatefulWidget {
  const _Aurora({required this.palette});
  final EggelPalette palette;

  @override
  State<_Aurora> createState() => _AuroraState();
}

class _AuroraState extends State<_Aurora> {
  static Future<ui.FragmentProgram>? _program;

  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    (_program ??= ui.FragmentProgram.fromAsset('shaders/aurora.frag')).then((
      p,
    ) {
      if (!mounted) return;
      setState(() => _shader = p.fragmentShader());
    }, onError: (Object e) => debugPrint('No aurora: $e'));
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _AuroraPainter(_shader, widget.palette),
    size: Size.infinite,
  );
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter(this.shader, this.palette)
    : super(repaint: AmbientClock.instance);

  final ui.FragmentShader? shader;
  final EggelPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final s = shader;
    if (s == null || size.isEmpty) {
      canvas.drawRect(Offset.zero & size, Paint()..color = eggelBackground);
      return;
    }
    // The light has no fine detail, so draw it small and stretch it: a 4K
    // window would otherwise run the shader on eight million pixels.
    final w = (size.width / 3).ceil();
    final h = (size.height / 3).ceil();
    final small = Size(w.toDouble(), h.toDouble());
    var i = 0;
    s
      ..setFloat(i++, small.width)
      ..setFloat(i++, small.height)
      ..setFloat(i++, AmbientClock.instance.time);
    for (final c in [palette.accent, palette.glow2, palette.glow3]) {
      s
        ..setFloat(i++, c.r)
        ..setFloat(i++, c.g)
        ..setFloat(i++, c.b);
    }
    final rec = ui.PictureRecorder();
    Canvas(rec).drawRect(Offset.zero & small, Paint()..shader = s);
    final pic = rec.endRecording();
    final image = pic.toImageSync(w, h);
    canvas.drawImageRect(
      image,
      Offset.zero & small,
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
    image.dispose();
    pic.dispose();
  }

  @override
  bool shouldRepaint(_AuroraPainter old) =>
      old.shader != shader || old.palette != palette;
}

// ---- Dot grid --------------------------------------------------------------

const _gap = 22.0;
const _dot = 1.6;

/// Dots that light up near the pointer, get shoved by fast moves, and pass a
/// ripple along when the background is pressed.
class _DotGrid extends StatefulWidget {
  const _DotGrid({required this.accent});
  final Color accent;

  @override
  State<_DotGrid> createState() => _DotGridState();
}

class _DotGridState extends State<_DotGrid>
    with SingleTickerProviderStateMixin {
  final _field = _DotField();
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  PointerField? _pointer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final p = PointerField.maybeOf(context);
    if (p == _pointer) return;
    _detach();
    _pointer = p;
    p?.addListener(_wake);
    p?.onBackgroundPress.add(_press);
  }

  void _detach() {
    _pointer?.removeListener(_wake);
    _pointer?.onBackgroundPress.remove(_press);
  }

  void _press(Offset at) {
    _field.ripples.add(_Ripple(at));
    _wake();
  }

  void _wake() {
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration now) {
    final dt = ((now - _last).inMicroseconds / 1e6).clamp(0.001, 0.033);
    _last = now;
    // Nothing moves any more: stop until the pointer does something.
    if (!_field.step(dt, _pointer)) _ticker.stop();
  }

  @override
  void dispose() {
    _detach();
    _ticker.dispose();
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _DotPainter(
      _field,
      widget.accent,
      MediaQuery.devicePixelRatioOf(context),
    ),
    size: Size.infinite,
  );
}

class _Ripple {
  _Ripple(this.at);
  final Offset at;
  double r = 0;
}

class _DotField extends ChangeNotifier {
  Size size = Size.zero;
  int count = 0;
  int cols = 0;
  Float32List x = Float32List(0), y = Float32List(0); // home
  Float32List dx = Float32List(0), dy = Float32List(0); // displacement
  Float32List vx = Float32List(0), vy = Float32List(0);
  Float32List lit = Float32List(0);
  final ripples = <_Ripple>[];

  /// Whether any dot is away from home.
  bool moved = false;

  void layout(Size s) {
    if (s == size) return;
    size = s;
    cols = max(0, ((s.width - s.width % _gap / 2) / _gap).ceil());
    final rows = max(0, ((s.height - s.height % _gap / 2) / _gap).ceil());
    count = cols * rows;
    x = Float32List(count);
    y = Float32List(count);
    dx = Float32List(count);
    dy = Float32List(count);
    vx = Float32List(count);
    vy = Float32List(count);
    lit = Float32List(count);
    for (var r = 0, i = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++, i++) {
        x[i] = s.width % _gap / 2 + c * _gap;
        y[i] = s.height % _gap / 2 + r * _gap;
      }
    }
  }

  /// Moves every dot by [dt] seconds. False when all of them are at rest.
  bool step(double dt, PointerField? pointer) {
    final still = reduceMotion;
    final p = pointer?.position;
    if (pointer != null) pointer.velocity *= exp(-dt * 9);
    final pv = pointer?.velocity ?? Offset.zero;
    for (final r in ripples) {
      r.r += dt * 760;
    }
    ripples.removeWhere((r) => r.r >= 420);
    var busy = ripples.isNotEmpty;
    moved = false;
    for (var i = 0; i < count; i++) {
      var near = 0.0;
      if (p != null) {
        final px = x[i] - p.dx, py = y[i] - p.dy;
        final d2 = px * px + py * py;
        if (d2 < 150 * 150) {
          final q = 1 - sqrt(d2) / 150;
          near = q * q * (3 - 2 * q);
        }
      }
      if (near == 0 &&
          ripples.isEmpty &&
          lit[i] == 0 &&
          dx[i] == 0 &&
          dy[i] == 0 &&
          vx[i] == 0 &&
          vy[i] == 0) {
        continue;
      }
      var fx = -190 * dx[i] - 9 * vx[i], fy = -190 * dy[i] - 9 * vy[i];
      var want = near;
      if (near > 0 && !still) {
        fx += pv.dx * near * 3.2;
        fy += pv.dy * near * 3.2;
      }
      for (final r in ripples) {
        final sx = x[i] - r.at.dx, sy = y[i] - r.at.dy;
        final m = max(1.0, sqrt(sx * sx + sy * sy));
        final off = (m - r.r) / 34;
        if (off.abs() > 2.2) continue;
        final g = exp(-off * off) * (1 - r.r / 420);
        want = max(want, g);
        if (!still) {
          fx += sx / m * g * 5200;
          fy += sy / m * g * 5200;
        }
      }
      vx[i] += fx * dt;
      vy[i] += fy * dt;
      dx[i] += vx[i] * dt;
      dy[i] += vy[i] * dt;
      final change = (want - lit[i]) * min(1.0, dt * (want > lit[i] ? 22 : 5));
      lit[i] += change;
      if (want == 0 && lit[i] < 0.004) lit[i] = 0;
      final moving =
          dx[i].abs() + dy[i].abs() > 0.02 || vx[i].abs() + vy[i].abs() > 0.2;
      if (!moving) dx[i] = dy[i] = vx[i] = vy[i] = 0;
      moved |= moving;
      if (moving || change.abs() > 0.0005) busy = true;
    }
    notifyListeners();
    return busy;
  }
}

class _DotPainter extends CustomPainter {
  _DotPainter(this.field, this.accent, double ratio)
    // A whole number of pixels per cell, so the tiles don't drift.
    : ratio = (_gap * ratio).round() / _gap,
      super(repaint: field);

  final _DotField field;
  final Color accent;
  final double ratio;

  @override
  void paint(Canvas canvas, Size size) {
    field.layout(size);
    final n = field.count;
    if (n == 0) return;
    if (field.moved) {
      final points = Float32List(n * 2);
      for (var i = 0; i < n; i++) {
        points[i * 2] = field.x[i] + field.dx[i];
        points[i * 2 + 1] = field.y[i] + field.dy[i];
      }
      canvas.drawRawPoints(
        ui.PointMode.points,
        points,
        Paint()
          ..color = const Color(0x26FFFFFF)
          ..strokeWidth = _dot * 2
          ..strokeCap = StrokeCap.round,
      );
    } else {
      // At rest the grid is one repeating tile, far cheaper than thousands of
      // separate dots in every frame.
      final at = Offset(field.x[0] - _gap / 2, field.y[0] - _gap / 2);
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..drawRect(
          // Whole cells only, so no dot is cut in half at the edges.
          Offset.zero & Size(field.cols * _gap, n / field.cols * _gap),
          Paint()
            ..shader = ui.ImageShader(
              _tile(ratio),
              TileMode.repeated,
              TileMode.repeated,
              (Matrix4.diagonal3Values(1 / ratio, 1 / ratio, 1)).storage,
            ),
        )
        ..restore();
    }
    final paint = Paint();
    for (var i = 0; i < n; i++) {
      final e = field.lit[i];
      if (e <= 0.02) continue;
      final at = Offset(field.x[i] + field.dx[i], field.y[i] + field.dy[i]);
      canvas.drawCircle(
        at,
        _dot + e * 5,
        paint..color = accent.withValues(alpha: e * 0.22),
      );
      canvas.drawCircle(
        at,
        _dot + e * 1.5,
        paint..color = accent.withValues(alpha: min(1, e * 1.2)),
      );
    }
  }

  @override
  bool shouldRepaint(_DotPainter old) =>
      old.accent != accent || old.ratio != ratio;

  static ui.Image? _image;
  static double _imageRatio = 0;

  /// One dot in the middle of an otherwise empty cell, at screen resolution.
  static ui.Image _tile(double ratio) {
    if (_image case final i? when _imageRatio == ratio) return i;
    final px = (_gap * ratio).round();
    final rec = ui.PictureRecorder();
    Canvas(rec)
      ..scale(px / _gap)
      ..drawCircle(
        const Offset(_gap / 2, _gap / 2),
        _dot,
        Paint()..color = const Color(0x26FFFFFF),
      );
    final pic = rec.endRecording();
    _image?.dispose();
    _image = pic.toImageSync(px, px);
    _imageRatio = ratio;
    pic.dispose();
    return _image!;
  }
}
