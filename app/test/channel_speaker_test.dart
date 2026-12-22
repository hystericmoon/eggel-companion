import 'package:eggel_companion/speaker/channel_speaker.dart';
import 'package:eggel_companion/speaker/volume_floor.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _bluetooth = 'Headphones (Active 3)';
const _laptop = 'Speakers (Realtek)';

/// The native side: one output with a volume, and maybe per-app volume.
class _Device {
  _Device(this.name, this.volume, {this.steps = 0, this.session}) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('eggel/media'), (
          call,
        ) async {
          if (call.method == 'setVolume') {
            final a = call.arguments as Map;
            volume = a['volume'] as double;
            if (steps > 0) {
              volume = (volume * steps / 100).round() * 100 / steps;
            }
            if (session != null) session = a['sessionScale'] as double;
            sets++;
            return null;
          }
          return {
            'connected': true,
            'name': name,
            'volume': volume,
            if (steps > 0) 'steps': steps,
            if (steps == 0) 'sessionMin': session ?? 1.0,
            if (steps == 0) 'sessionMax': session ?? 1.0,
          };
        });
  }

  String name;
  double volume;
  final int steps;
  double? session;
  int sets = 0;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> poll(WidgetTester t) => t.pump(const Duration(seconds: 1));

  testWidgets('another output keeps its own volume', (t) async {
    final d = _Device(_bluetooth, 50, session: 1);
    final s = ChannelSpeaker();
    await poll(t);
    await s.setVolume(60);
    d
      ..name = _laptop
      ..volume = 12;
    await poll(t);
    expect(d.volume, 12);
    expect(s.state.volume, 12);
    // Back on the Eggel, which Windows left louder: as quiet as before.
    d
      ..name = _bluetooth
      ..volume = 100;
    await poll(t);
    expect(s.state.volume, 60);
    expect(d.volume, closeTo(planVolume(60, 5.5).endpoint, 1e-6));
    s.dispose();
  });

  testWidgets('a phone with 15 steps does not move the knob back', (t) async {
    final d = _Device('Active 3', 100 * 4 / 15, steps: 15);
    final s = ChannelSpeaker();
    await poll(t);
    for (final v in [5.0, 20.0, 45.0, 77.0]) {
      await s.setVolume(v);
      final sets = d.sets;
      await poll(t);
      await poll(t);
      expect(s.state.volume, v);
      expect(d.sets, sets, reason: 'polling must not set the volume');
    }
    // The volume keys still move it.
    d.volume = 100 * 2 / 15;
    await poll(t);
    expect(s.state.volume, closeTo(41, 1));
    s.dispose();
  });

  testWidgets('a quiet level holds while no app plays', (t) async {
    final d = _Device(_bluetooth, 50); // no app: per-app volume reads as 1
    final s = ChannelSpeaker();
    await poll(t);
    await s.setVolume(5);
    await poll(t);
    await poll(t);
    expect(s.state.volume, 5);
    // Changed in Windows meanwhile: that wins.
    d.volume = 40;
    await poll(t);
    expect(d.volume, closeTo(40, 1e-6));
    expect(s.state.volume, greaterThan(50));
    s.dispose();
  });
}
