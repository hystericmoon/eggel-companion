import 'package:flutter/material.dart';

import 'link/demo_link.dart';
import 'main.dart';
import 'speaker/fake_speaker.dart';
import 'speaker/speaker.dart';
import 'tools/megaphone.dart';
import 'tools/tools_controller.dart';

/// The whole UI on fake data: no Bluetooth, no sound, no volume changes and no
/// saved settings. Run with `flutter run -t lib/main_demo.dart`.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final inner = FakeSpeaker(
    initial: const SpeakerState(
      connected: true,
      name: 'Headphones (Active 3)',
      playing: true,
      volume: 40,
      title: 'Midnight in Jakarta',
      artist: 'Sample Artist',
    ),
  );
  final tools = ToolsController(inner)..setVolumeCap(80);
  runApp(
    EggelApp(
      speaker: CappedSpeaker(inner, tools),
      tools: tools,
      link: DemoLink(),
      megaphone: Megaphone(DemoMegaphone()),
    ),
  );
}
