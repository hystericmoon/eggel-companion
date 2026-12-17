import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../motion/pointer_field.dart';

/// The shared behavior of every draggable control: a press grabs it at once,
/// arrow keys and the wheel step it, and screen readers see a slider.
///
/// On touch screens the page has to stay scrollable, so a finger only grabs
/// where [grabs] says so. Elsewhere a tap sets the value, a sideways drag moves
/// [horizontal] controls, and anything else scrolls the page.
class ControlArea extends StatefulWidget {
  const ControlArea({
    super.key,
    required this.label,
    required this.value,
    required this.child,
    this.enabled = true,
    this.onDown,
    this.onMove,
    this.onUp,
    this.onStep,
    this.onWheel,
    this.grabs,
    this.horizontal = false,
    this.cursor = SystemMouseCursors.grab,
    this.radius = 14,
  });

  final String label;
  final String value;
  final bool enabled;

  /// Positions are local to the control; its size comes along.
  final void Function(Offset at, Size size)? onDown;
  final void Function(Offset at, Size size)? onMove;
  final VoidCallback? onUp;

  /// Arrow keys and screen readers: +1 or -1.
  final void Function(int direction)? onStep;

  /// Wheel: +1 (up) or -1 (down). Null leaves the wheel to the page.
  final void Function(int direction)? onWheel;

  /// Whether a finger here takes hold at once. Null means anywhere, or nowhere
  /// when [horizontal].
  final bool Function(Offset at, Size size)? grabs;
  final bool horizontal;
  final MouseCursor cursor;
  final double radius;
  final Widget child;

  @override
  State<ControlArea> createState() => _ControlAreaState();
}

class _ControlAreaState extends State<ControlArea> {
  final _focus = FocusNode();
  int? _pointer;
  bool _ring = false;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  static const _touch = {
    PointerDeviceKind.touch,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
  };

  bool _grabs(PointerDownEvent e) =>
      !_touch.contains(e.kind) ||
      (widget.grabs?.call(e.localPosition, context.size!) ??
          !widget.horizontal);

  void _down(PointerDownEvent e) {
    PointerField.maybeOf(context)?.claim(e.pointer);
    if (!widget.enabled || _pointer != null) return;
    if (e.kind == PointerDeviceKind.mouse && e.buttons != kPrimaryButton) {
      return;
    }
    if (!_grabs(e)) return;
    _pointer = e.pointer;
    _focus.requestFocus();
    if (_ring) setState(() => _ring = false);
    widget.onDown?.call(e.localPosition, context.size!);
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    widget.onUp?.call();
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    final step = widget.onStep;
    if (e is KeyUpEvent || !widget.enabled || step == null) {
      return KeyEventResult.ignored;
    }
    final d = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.arrowRight => 1,
      LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.arrowLeft => -1,
      _ => 0,
    };
    if (d == 0) return KeyEventResult.ignored;
    if (!_ring) setState(() => _ring = true);
    step(d);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.enabled;
    final step = on ? widget.onStep : null;
    return Semantics(
      container: true,
      slider: true,
      enabled: on,
      label: widget.label,
      value: widget.value,
      increasedValue: step == null ? null : widget.value,
      decreasedValue: step == null ? null : widget.value,
      onIncrease: step == null ? null : () => step(1),
      onDecrease: step == null ? null : () => step(-1),
      child: Focus(
        focusNode: _focus,
        canRequestFocus: on,
        onKeyEvent: _key,
        onFocusChange: (f) => setState(() => _ring = f && _pointer == null),
        child: MouseRegion(
          cursor: on ? widget.cursor : MouseCursor.defer,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: (e) {
              if (e.pointer == _pointer) {
                widget.onMove?.call(e.localPosition, context.size!);
              }
            },
            onPointerUp: _up,
            onPointerCancel: _up,
            onPointerSignal: (e) {
              final wheel = on ? widget.onWheel : null;
              if (wheel == null || e is! PointerScrollEvent) return;
              GestureBinding.instance.pointerSignalResolver.register(e, (_) {
                if (e.scrollDelta.dy != 0) {
                  wheel(e.scrollDelta.dy < 0 ? 1 : -1);
                }
              });
            },
            child: RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              gestures: {
                if (on) ...{
                  _GrabRecognizer:
                      GestureRecognizerFactoryWithHandlers<_GrabRecognizer>(
                        () => _GrabRecognizer(
                          (e) => _pointer == null && _grabs(e),
                        ),
                        (_) {},
                      ),
                  TapGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                        TapGestureRecognizer
                      >(
                        () => TapGestureRecognizer(supportedDevices: _touch),
                        (r) => r.onTapUp = (d) {
                          widget.onDown?.call(d.localPosition, context.size!);
                          widget.onUp?.call();
                        },
                      ),
                  if (widget.horizontal)
                    HorizontalDragGestureRecognizer:
                        GestureRecognizerFactoryWithHandlers<
                          HorizontalDragGestureRecognizer
                        >(
                          () => HorizontalDragGestureRecognizer(
                            supportedDevices: _touch,
                          ),
                          (r) => r
                            ..onStart = (d) {
                              widget.onDown?.call(
                                d.localPosition,
                                context.size!,
                              );
                            }
                            ..onUpdate = (d) {
                              widget.onMove?.call(
                                d.localPosition,
                                context.size!,
                              );
                            }
                            ..onEnd = ((_) => widget.onUp?.call()),
                        ),
                },
              },
              child: FocusRing(
                show: _ring,
                radius: widget.radius,
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Wins the gesture at once, for the presses the control takes hold of.
class _GrabRecognizer extends EagerGestureRecognizer {
  _GrabRecognizer(this.grabs);
  final bool Function(PointerDownEvent) grabs;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      grabs(event) && super.isPointerAllowed(event);
}

/// The keyboard focus outline, drawn just outside the control.
class FocusRing extends StatelessWidget {
  const FocusRing({
    super.key,
    required this.show,
    required this.radius,
    required this.child,
  });

  final bool show;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(foregroundPainter: show ? _Ring(radius) : null, child: child);
}

class _Ring extends CustomPainter {
  _Ring(this.radius);
  final double radius;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
    RRect.fromRectAndRadius(
      (Offset.zero & size).inflate(3.5),
      Radius.circular(radius + 3.5),
    ),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = const Color(0x99FAFAFA),
  );

  @override
  bool shouldRepaint(_Ring old) => old.radius != radius;
}

/// A button that shrinks a little while pressed. Works with mouse, touch,
/// Enter, Space and screen readers.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.label,
    required this.child,
    this.onTap,
    this.selected,
    this.toggled,
    this.radius = 14,
    this.scale = 0.95,
    this.tooltip = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool? selected;
  final bool? toggled;
  final double radius;
  final double scale;

  /// Also shows [label] on hover; for buttons that are only an icon.
  final bool tooltip;
  final Widget child;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  bool _ring = false;

  void _press(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    final body = Semantics(
      container: true,
      button: widget.toggled == null,
      toggled: widget.toggled,
      selected: widget.selected,
      enabled: on,
      label: widget.label,
      onTap: widget.onTap,
      child: ExcludeSemantics(
        child: FocusableActionDetector(
          enabled: on,
          mouseCursor: on ? SystemMouseCursors.click : MouseCursor.defer,
          onShowFocusHighlight: (v) => setState(() => _ring = v),
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) => widget.onTap?.call(),
            ),
          },
          child: Listener(
            onPointerDown: (e) =>
                PointerField.maybeOf(context)?.claim(e.pointer),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: on ? (_) => _press(true) : null,
              onTapUp: on ? (_) => _press(false) : null,
              onTapCancel: on ? () => _press(false) : null,
              onTap: widget.onTap,
              child: AnimatedScale(
                scale: _down ? widget.scale : 1,
                duration: const Duration(milliseconds: 160),
                curve: const Cubic(0.23, 1, 0.32, 1),
                child: FocusRing(
                  show: _ring,
                  radius: widget.radius,
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (!widget.tooltip) return body;
    return Tooltip(
      message: widget.label,
      excludeFromSemantics: true,
      child: body,
    );
  }
}
