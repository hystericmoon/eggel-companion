import 'package:eggel_companion/speaker/fake_speaker.dart';
import 'package:eggel_companion/speaker/speaker.dart';
import 'package:eggel_companion/tools/megaphone.dart';
import 'package:eggel_companion/tools/tools_controller.dart';
import 'package:eggel_companion/ui/dashboard_page.dart';
import 'package:eggel_companion/ui/theme/palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Mic implements MegaphoneBackend {
  final calls = <String>[];
  String answer = 'ok';
  bool on = false;
  String error = '';

  @override
  Future<String> start() async {
    calls.add('start');
    on = answer == 'ok';
    return answer;
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    on = false;
  }

  @override
  Future<({bool on, double level, String error})> poll() async =>
      (on: on, level: 0.5, error: error);
}

const _talk = Key('megaphone-talk');
const _moment = Duration(milliseconds: 300);

Future<(_Mic, Megaphone)> _open(
  WidgetTester tester, {
  bool connected = true,
}) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final speaker = FakeSpeaker(initial: SpeakerState(connected: connected));
  final tools = ToolsController(speaker);
  final mic = _Mic();
  final mega = Megaphone(mic);
  addTearDown(tools.dispose);
  addTearDown(mega.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: DashboardPage(
        speaker: speaker,
        theme: ThemeController(),
        tools: tools,
        megaphone: mega,
      ),
    ),
  );
  await tester.ensureVisible(find.byKey(_talk));
  await tester.pump(_moment);
  return (mic, mega);
}

void main() {
  testWidgets('on only while the button is held', (tester) async {
    final (mic, mega) = await _open(tester);
    final g = await tester.startGesture(tester.getCenter(find.byKey(_talk)));
    await tester.pump(_moment);
    expect(find.text('Talk now'), findsOneWidget);
    // Sliding the finger must not stop it or scroll the page.
    await g.moveBy(const Offset(0, -120));
    await tester.pump(_moment);
    expect(mega.on, isTrue);
    expect(mega.level.value, 0.5);
    await g.up();
    await tester.pump(_moment);
    expect(mic.calls, ['start', 'stop']);
    expect(find.text('Hold to talk'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a swipe over the button scrolls and stays silent', (
    tester,
  ) async {
    final (mic, _) = await _open(tester);
    await tester.drag(find.byKey(_talk), const Offset(0, -150));
    await tester.pump(_moment);
    expect(mic.calls, isEmpty);
  });

  testWidgets('keep on stays on until switched off', (tester) async {
    final (mic, mega) = await _open(tester);
    await tester.ensureVisible(find.byKey(const Key('megaphone-switch')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('megaphone-switch')));
    await tester.pump(_moment);
    expect(mega.kept, isTrue);
    // Holding and letting go must not switch it off.
    final g = await tester.startGesture(tester.getCenter(find.byKey(_talk)));
    await tester.pump(_moment);
    await g.up();
    await tester.pump(_moment);
    expect(mic.calls, ['start']);
    await tester.tap(find.byKey(const Key('megaphone-switch')));
    await tester.pump(_moment);
    expect(mic.calls, ['start', 'stop']);
  });

  testWidgets('says why when it stops by itself', (tester) async {
    final (mic, mega) = await _open(tester);
    mega.keep(true);
    await tester.pump(_moment);
    mic
      ..on = false
      ..error = 'noSpeaker';
    await tester.pump(_moment);
    await tester.pump(_moment);
    expect(mega.on, isFalse);
    expect(find.textContaining('Connect the speaker'), findsOneWidget);
  });

  testWidgets('first use asks for the microphone, then waits', (tester) async {
    final (mic, mega) = await _open(tester);
    mic.answer = 'allowed';
    mega.keep(true);
    await tester.pump(_moment);
    await tester.pump();
    expect(mega.on, isFalse);
    expect(find.textContaining('Microphone allowed'), findsOneWidget);
  });

  testWidgets('off without the speaker', (tester) async {
    final (mic, _) = await _open(tester, connected: false);
    await tester.longPress(find.byKey(_talk));
    await tester.ensureVisible(find.byKey(const Key('megaphone-switch')));
    await tester.pump();
    await tester.tap(
      find.byKey(const Key('megaphone-switch')),
      warnIfMissed: false,
    );
    await tester.pump(_moment);
    expect(mic.calls, isEmpty);
    expect(find.textContaining('Connect the speaker'), findsOneWidget);
  });
}
