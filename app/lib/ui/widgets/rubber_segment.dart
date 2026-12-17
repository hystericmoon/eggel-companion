import 'package:flutter/material.dart';

import '../motion/spring.dart';
import '../theme/palette.dart';
import 'control_area.dart';

/// A row of choices with a white thumb that stretches as it slides.
class RubberSegment extends StatefulWidget {
  const RubberSegment({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
    this.itemKey,
    this.scrolls = false,
  });

  final List<String> items;
  final int selected;

  /// Null turns the whole row off.
  final ValueChanged<int>? onSelected;
  final Key Function(int index)? itemKey;

  /// On narrow screens: keeps a readable width and scrolls sideways.
  final bool scrolls;

  @override
  State<RubberSegment> createState() => _RubberSegmentState();
}

class _RubberSegmentState extends State<RubberSegment>
    with SingleTickerProviderStateMixin {
  static const _minWidth = 620.0;

  late final _s = Spring(
    this,
    widget.selected.toDouble(),
    stiffness: 380,
    damping: 0.78,
    rest: 0.002,
  );
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(false));
  }

  @override
  void didUpdateWidget(RubberSegment old) {
    super.didUpdateWidget(old);
    if (widget.selected != _s.target) {
      _s.go(widget.selected.toDouble());
      _reveal(true);
    }
  }

  /// Brings the chosen item to the middle.
  void _reveal(bool animate) {
    if (!mounted || !_scroll.hasClients) return;
    final p = _scroll.position;
    final w = (p.maxScrollExtent + p.viewportDimension) / widget.items.length;
    final to = ((widget.selected + 0.5) * w - p.viewportDimension / 2).clamp(
      0.0,
      p.maxScrollExtent,
    );
    if (animate && !reduceMotion) {
      _scroll.animateTo(
        to,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    } else {
      _scroll.jumpTo(to);
    }
  }

  @override
  void dispose() {
    _s.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bar = CustomPaint(
      painter: _ThumbPainter(_s, widget.items.length),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          children: [
            for (var i = 0; i < widget.items.length; i++)
              Expanded(child: _item(i)),
          ],
        ),
      ),
    );
    if (!widget.scrolls) return bar;
    return ClipRRect(
      borderRadius: BorderRadius.circular(15),
      child: SingleChildScrollView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        child: SizedBox(width: _minWidth, child: bar),
      ),
    );
  }

  Widget _item(int i) {
    final pick = widget.onSelected;
    final on = i == widget.selected;
    return Pressable(
      key: widget.itemKey?.call(i),
      label: widget.items[i],
      selected: on,
      radius: 11,
      scale: 1,
      onTap: pick == null ? null : () => pick(i),
      child: SizedBox(
        height: 40,
        child: Center(
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 160),
            style: inter(
              13,
              color: on ? eggelOnInk : eggelInk.withValues(alpha: 0.7),
            ),
            child: Text(widget.items[i], maxLines: 1, softWrap: false),
          ),
        ),
      ),
    );
  }
}

class _ThumbPainter extends CustomPainter {
  _ThumbPainter(this.s, this.count) : super(repaint: s);

  final Spring s;
  final int count;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(15)),
      Paint()..color = eggelWell,
    );
    final w = (size.width - 8) / count;
    final stretch = (s.v.abs() * w * 0.018).clamp(0.0, w * 0.4);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(4 + (s.x + 0.5) * w, size.height / 2),
          width: w + stretch,
          height: (size.height - 8) * (1 - stretch / w * 0.2),
        ),
        const Radius.circular(11),
      ),
      Paint()..color = eggelInk,
    );
  }

  @override
  bool shouldRepaint(_ThumbPainter old) => old.count != count;
}
