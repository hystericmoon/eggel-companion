import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../motion/pointer_field.dart';
import '../motion/spring.dart';
import '../theme/palette.dart';

/// A dark card whose border lights up in the theme colors around the pointer.
class GlowCard extends StatefulWidget {
  const GlowCard({
    super.key,
    required this.palette,
    required this.child,
    this.padding = 22,
  });

  final EggelPalette palette;
  final double padding;
  final Widget child;

  @override
  State<GlowCard> createState() => _GlowCardState();
}

class _GlowCardState extends State<GlowCard>
    with SingleTickerProviderStateMixin {
  // Fades the glow in and out, so it doesn't pop when the pointer jumps.
  late final _near = Spring(this, 0, stiffness: 160, damping: 1, rest: 0.004);
  final _at = ValueNotifier(Offset.zero);
  PointerField? _pointer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final p = PointerField.maybeOf(context);
    if (p == _pointer) return;
    _pointer?.removeListener(_follow);
    _pointer = p?..addListener(_follow);
  }

  void _follow() {
    final p = _pointer?.position;
    final box = context.findRenderObject();
    if (p == null || box is! RenderBox || !box.hasSize) {
      if (_near.target != 0) _near.go(0);
      return;
    }
    final at = box.globalToLocal(p);
    final dx = max(max(-at.dx, 0.0), at.dx - box.size.width);
    final dy = max(max(-at.dy, 0.0), at.dy - box.size.height);
    final near = (1 - sqrt(dx * dx + dy * dy) / 90).clamp(0.0, 1.0);
    if (near > 0) _at.value = at;
    if (_near.target != near) _near.go(near);
  }

  @override
  void dispose() {
    _pointer?.removeListener(_follow);
    _near.dispose();
    _at.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _CardPainter(_near, _at, widget.palette),
    child: Padding(
      padding: EdgeInsets.all(widget.padding),
      child: widget.child,
    ),
  );
}

class _CardPainter extends CustomPainter {
  _CardPainter(this.near, this.at, this.palette)
    : super(repaint: Listenable.merge([near, at]));

  final Spring near;
  final ValueNotifier<Offset> at;
  final EggelPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(28),
    );
    canvas.drawRRect(shape, Paint()..color = eggelCard);
    canvas.drawRRect(
      shape.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = eggelLine,
    );
    final n = near.x.clamp(0.0, 1.0);
    if (n < 0.005) return;
    final a = palette.accent, b = palette.glow2, c = palette.glow3;
    canvas.drawRRect(
      shape,
      Paint()
        ..shader = ui.Gradient.radial(at.value, 260, [
          a.withValues(alpha: 0.13 * n),
          a.withValues(alpha: 0),
        ]),
    );
    canvas.drawRRect(
      shape.deflate(0.75),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..shader = ui.Gradient.radial(
          at.value,
          300,
          [
            a.withValues(alpha: n),
            b.withValues(alpha: n),
            c.withValues(alpha: n),
            c.withValues(alpha: 0),
          ],
          const [0, 0.45, 0.65, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(_CardPainter old) => old.palette != palette;
}
