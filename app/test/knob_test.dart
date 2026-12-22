import 'package:eggel_companion/ui/widgets/studio_knob.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the gap below the knob never means full volume', (t) async {
    final got = <int>[];
    await t.pumpWidget(
      MaterialApp(
        home: Center(
          child: StudioKnob(
            value: 10,
            accent: Colors.orange,
            onChanged: got.add,
          ),
        ),
      ),
    );
    final c = t.getCenter(find.byType(StudioKnob));
    await t.tapAt(c + const Offset(30, 125));
    await t.tapAt(c + const Offset(-30, 125));
    await t.pump(const Duration(seconds: 1));
    expect(got, isEmpty);

    // From the 0 light, across the gap, to the far side.
    final g = await t.startGesture(
      c + const Offset(-90, 88),
      kind: PointerDeviceKind.mouse,
    );
    for (var x = -80.0; x <= 100; x += 20) {
      await g.moveTo(c + Offset(x, x > 80 ? 70 : 125));
      await t.pump();
    }
    await g.up();
    await t.pump(const Duration(seconds: 1));
    expect(got.every((v) => v <= 10), isTrue, reason: '$got');
  });
}
