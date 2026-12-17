import 'package:eggel_companion/speaker/fake_speaker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FakeSpeaker', () {
    test('pause and play update state and emit', () async {
      final s = FakeSpeaker();
      final emitted = <bool>[];
      final sub = s.states.listen((st) => emitted.add(st.playing));
      await s.pause();
      await s.play();
      await Future<void>.delayed(Duration.zero);
      expect(emitted, [false, true]);
      expect(s.state.playing, isTrue);
      await sub.cancel();
      s.dispose();
    });

    test('volume is clamped to 0..100', () async {
      final s = FakeSpeaker();
      await s.setVolume(150);
      expect(s.state.volume, 100);
      await s.setVolume(-5);
      expect(s.state.volume, 0);
      s.dispose();
    });
  });
}
