import 'package:flutter/widgets.dart';

import '../motion/spring.dart';
import '../theme/palette.dart';
import 'control_area.dart';

/// An on/off switch: gray when off, a glowing knob in the theme color when on.
class GlowToggle extends StatefulWidget {
  const GlowToggle({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    required this.accent,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Color accent;

  @override
  State<GlowToggle> createState() => _GlowToggleState();
}

class _GlowToggleState extends State<GlowToggle>
    with SingleTickerProviderStateMixin {
  late final _s = Spring(this, widget.value ? 1 : 0, damping: 1, rest: 0.003);

  @override
  void didUpdateWidget(GlowToggle old) {
    super.didUpdateWidget(old);
    final to = widget.value ? 1.0 : 0.0;
    if (_s.target != to) _s.go(to);
  }

  @override
  void dispose() {
    _s.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Pressable(
    label: widget.label,
    toggled: widget.value,
    radius: 17,
    scale: 1,
    onTap: () => widget.onChanged(!widget.value),
    // Taller than it looks, so it is easy to hit with a finger.
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: CustomPaint(
        size: const Size(62, 34),
        painter: _TogglePainter(_s, widget.accent),
      ),
    ),
  );
}

class _TogglePainter extends CustomPainter {
  _TogglePainter(this.s, this.accent) : super(repaint: s);

  final Spring s;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final t = s.x.clamp(0.0, 1.0);
    final lit = Color.lerp(eggelWell, accent, 0.18)!;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(17)),
      Paint()..color = Color.lerp(const Color(0xFF222226), lit, t)!,
    );
    final at = Offset(17 + 28 * t, 17);
    if (t > 0.01) {
      canvas.drawCircle(
        at,
        16,
        Paint()
          ..color = accent.withValues(alpha: 0.65 * t)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
      );
    }
    canvas.drawCircle(
      at,
      13,
      Paint()..color = Color.lerp(const Color(0xFF77777F), accent, t)!,
    );
  }

  @override
  bool shouldRepaint(_TogglePainter old) => old.accent != accent;
}
