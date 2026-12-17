import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../link/speaker_link.dart' show SpeakerLink;
import '../motion/spring.dart';
import '../theme/palette.dart';
import 'control_area.dart';

const _labels = [
  ...['31', '62', '125', '250', '500'],
  ...['1k', '2k', '4k', '8k', '16k'],
];
const _maxDb = SpeakerLink.maxBandDb;

/// Ten faders, each a handle over a light meter, from -12 to +12 dB.
class EqFaders extends StatelessWidget {
  const EqFaders({
    super.key,
    required this.bands,
    required this.accent,
    required this.enabled,
    required this.onChanged,
    required this.onReleased,
    this.gap = 8,
  });

  final List<int> bands;
  final Color accent;
  final bool enabled;
  final void Function(int band, int db) onChanged;

  /// The finger left the fader, or a key step was made.
  final VoidCallback onReleased;
  final double gap;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < _labels.length; i++) ...[
        if (i > 0) SizedBox(width: gap),
        Expanded(
          child: _Fader(
            index: i,
            value: bands[i],
            accent: accent,
            enabled: enabled,
            onChanged: (v) => onChanged(i, v),
            onReleased: onReleased,
          ),
        ),
      ],
    ],
  );
}

class _Fader extends StatefulWidget {
  const _Fader({
    required this.index,
    required this.value,
    required this.accent,
    required this.enabled,
    required this.onChanged,
    required this.onReleased,
  });

  final int index;
  final int value;
  final Color accent;
  final bool enabled;
  final ValueChanged<int> onChanged;
  final VoidCallback onReleased;

  @override
  State<_Fader> createState() => _FaderState();
}

class _FaderState extends State<_Fader> with SingleTickerProviderStateMixin {
  // Each band is a touch stiffer than the one before, so a preset change runs
  // across the row like a wave.
  late final _s = Spring(this, 0, stiffness: 260.0 + widget.index * 12);

  @override
  void initState() {
    super.initState();
    _s.go(widget.value.toDouble());
  }

  @override
  void didUpdateWidget(_Fader old) {
    super.didUpdateWidget(old);
    if (widget.value != _s.target) _s.go(widget.value.toDouble());
  }

  @override
  void dispose() {
    _s.dispose();
    super.dispose();
  }

  void _to(Offset at, Size size) =>
      _set(((0.5 - at.dy / size.height) * 2 * _maxDb).round());

  void _set(int db) {
    final v = db.clamp(-_maxDb, _maxDb);
    if (v != widget.value) widget.onChanged(v);
  }

  static String _sign(int v) => v > 0 ? '+$v' : '$v';

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _s,
          builder: (_, _) => Text(_sign(_s.x.round()), style: inter(13)),
        ),
      ),
      const SizedBox(height: 14),
      ControlArea(
        key: Key('band-${widget.index}'),
        label: '${_labels[widget.index]} hertz',
        value: '${_sign(widget.value)} decibels',
        enabled: widget.enabled,
        cursor: SystemMouseCursors.resizeUpDown,
        radius: 6,
        grabs: (at, size) {
          final handle = (0.5 - _s.target / (2 * _maxDb)) * size.height;
          return (at.dy - handle).abs() < 28;
        },
        onDown: _to,
        onMove: _to,
        onUp: widget.onReleased,
        onStep: (d) {
          _set(widget.value + d);
          widget.onReleased();
        },
        child: SizedBox(
          height: 190,
          width: double.infinity,
          child: CustomPaint(painter: _FaderPainter(_s, widget.accent)),
        ),
      ),
      const SizedBox(height: 12),
      ExcludeSemantics(
        child: Text(
          _labels[widget.index],
          softWrap: false,
          style: inter(13, weight: 400, color: eggelDim),
        ),
      ),
    ],
  );
}

class _FaderPainter extends CustomPainter {
  _FaderPainter(this.s, this.accent) : super(repaint: s);

  final Spring s;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    const bars = 25;
    final f = ((s.x + _maxDb) / (2 * _maxDb)).clamp(0.0, 1.0);
    final step = (size.height - 3) / (bars - 1);
    final lit = (f * (bars - 1) + 0.02).floor();
    canvas.drawRRect(
      RRect.fromLTRBR(
        0,
        size.height - 3 - lit * step,
        size.width,
        size.height,
        const Radius.circular(4),
      ),
      Paint()
        ..color = accent.withValues(alpha: 0.2)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    final paint = Paint();
    for (var j = 0; j < bars; j++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, size.height - 3 - j * step, size.width, 3),
          const Radius.circular(2),
        ),
        paint..color = j <= lit ? accent : const Color(0x1CFFFFFF),
      );
    }

    final rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * (1 - f)),
      width: min(38.0, size.width),
      height: 20,
    );
    final handle = RRect.fromRectAndRadius(rect, const Radius.circular(6));
    canvas.drawRRect(
      handle.shift(const Offset(0, 3)),
      Paint()
        ..color = const Color(0xAA000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawRRect(
      handle,
      Paint()
        ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, const [
          Color(0xFFFFFFFF),
          Color(0xFFD4D4D8),
        ]),
    );
    canvas.drawRRect(
      RRect.fromLTRBR(
        rect.left + 7,
        rect.top + 9,
        rect.right - 7,
        rect.top + 11,
        const Radius.circular(1),
      ),
      Paint()..color = eggelOnInk,
    );
  }

  @override
  bool shouldRepaint(_FaderPainter old) => old.accent != accent;
}
