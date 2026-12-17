import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Where the pointer is and how fast it moves, shared by the background and
/// the glowing card borders.
class PointerField extends ChangeNotifier {
  /// Window position, or null when the pointer is away.
  Offset? position;
  Offset velocity = Offset.zero;

  /// Called when the empty background is pressed.
  final List<void Function(Offset)> onBackgroundPress = [];

  Duration _at = Duration.zero;
  int? _claimed;

  void move(Offset to, Duration at) {
    final ms = (at - _at).inMicroseconds / 1000;
    final from = position;
    if (from != null && ms < 120) {
      velocity = (to - from) / (ms < 8 ? 8 : ms) * 1000;
    }
    position = to;
    _at = at;
    notifyListeners();
  }

  void leave() {
    position = null;
    velocity = Offset.zero;
    notifyListeners();
  }

  /// A control took this press, so the background must not react to it.
  void claim(int pointer) => _claimed = pointer;

  void press(PointerDownEvent e) {
    move(e.position, e.timeStamp);
    if (_claimed != e.pointer) {
      for (final f in onBackgroundPress) {
        f(e.position);
      }
    }
    _claimed = null;
  }

  static PointerField? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_PointerScope>()?.field;
}

/// Tracks the pointer over [builder]'s whole area.
class PointerArea extends StatefulWidget {
  const PointerArea({super.key, required this.child});

  final Widget child;

  @override
  State<PointerArea> createState() => _PointerAreaState();
}

class _PointerAreaState extends State<PointerArea> {
  final _field = PointerField();

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    void left(PointerEvent e) {
      if (e.kind != PointerDeviceKind.mouse) _field.leave();
    }

    return _PointerScope(
      field: _field,
      child: MouseRegion(
        onExit: (_) => _field.leave(),
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerHover: (e) => _field.move(e.position, e.timeStamp),
          onPointerMove: (e) => _field.move(e.position, e.timeStamp),
          onPointerDown: _field.press,
          onPointerUp: left,
          onPointerCancel: left,
          child: widget.child,
        ),
      ),
    );
  }
}

class _PointerScope extends InheritedWidget {
  const _PointerScope({required this.field, required super.child});

  final PointerField field;

  @override
  bool updateShouldNotify(_PointerScope old) => field != old.field;
}
