import 'package:eggel_companion/link/demo_link.dart';
import 'package:eggel_companion/link/speaker_link.dart';
import 'package:eggel_companion/speaker/fake_speaker.dart';
import 'package:eggel_companion/speaker/speaker.dart';
import 'package:eggel_companion/tools/tools_controller.dart';
import 'package:eggel_companion/ui/dashboard_page.dart';
import 'package:eggel_companion/ui/theme/palette.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The background and the orb never stop moving, so these tests pump a fixed
/// time instead of settling.
const _moment = Duration(milliseconds: 700);

class _App {
  _App(this.speaker, this.tools, this.theme);
  final FakeSpeaker speaker;
  final ToolsController tools;
  final ThemeController theme;
}

Future<_App> _open(
  WidgetTester tester, {
  Size size = const Size(1400, 1500),
  SpeakerState? state,
  SpeakerLink? link,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final speaker = state == null ? FakeSpeaker() : FakeSpeaker(initial: state);
  final tools = ToolsController(speaker);
  final theme = ThemeController();
  await tester.pumpWidget(
    MaterialApp(
      home: DashboardPage(
        speaker: CappedSpeaker(speaker, tools),
        theme: theme,
        tools: tools,
        link: link,
      ),
    ),
  );
  await tester.pump(_moment);
  addTearDown(() {
    tools.dispose();
    link?.dispose();
  });
  return _App(speaker, tools, theme);
}

Finder _key(String k) => find.byKey(Key(k));

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pump(_moment);
}

void main() {
  for (final (name, size) in const [
    ('desktop', Size(1400, 1500)),
    ('medium window', Size(800, 1000)),
    ('phone', Size(360, 780)),
  ]) {
    testWidgets('everything is on the page and fits: $name', (tester) async {
      await _open(tester, size: size, link: DemoLink());
      for (final k in [
        ...['status', 'volume', 'preset-3', 'preset-custom', 'band-9'],
        ...['battery', 'rename', 'stereo-hold', 'sleep-switch', 'sleep-ruler'],
        ...['cap-switch', 'cap-slider', 'alarm-switch', 'alarm-ring'],
        ...['alarm-day-7', 'night-switch', 'night-range', 'theme-rose'],
      ]) {
        expect(_key(k), findsOneWidget, reason: k);
      }
      expect(tester.takeException(), isNull);
    });
  }

  group('Now playing', () {
    testWidgets('shows connection and title, and toggles pause', (
      tester,
    ) async {
      final app = await _open(tester);
      expect(find.text('Connected'), findsOneWidget);
      expect(find.text('Track title'), findsOneWidget);
      await tester.tap(find.byTooltip('Pause'));
      await tester.pump();
      expect(app.speaker.calls, ['pause']);
      expect(find.byTooltip('Play'), findsOneWidget);
    });

    testWidgets('asks for media access until it is granted', (tester) async {
      final app = await _open(
        tester,
        state: const SpeakerState(connected: true, mediaAccess: false),
      );
      expect(_key('access-banner'), findsOneWidget);
      await tester.tap(find.text('Allow'));
      expect(app.speaker.calls, ['requestMediaAccess']);
    });

    testWidgets('controls are off when not connected', (tester) async {
      final app = await _open(tester, state: const SpeakerState());
      expect(find.text('Not connected'), findsOneWidget);
      await tester.tap(find.byTooltip('Play'));
      await tester.tapAt(
        tester.getTopRight(_key('volume')) + const Offset(-40, 60),
      );
      await tester.pump();
      expect(app.speaker.calls, isEmpty);
    });
  });

  testWidgets('choosing a color changes the theme', (tester) async {
    final app = await _open(tester);
    expect(app.theme.palette.name, 'Ember');
    await _tap(tester, _key('theme-aqua'));
    expect(app.theme.palette.name, 'Aqua');
  });

  group('Volume knob', () {
    testWidgets('turns when dragged, and never past the cap', (tester) async {
      final app = await _open(tester);
      app.tools.setVolumeCap(50);
      await app.speaker.setVolume(20);
      await tester.pump(_moment);
      final c = tester.getCenter(_key('volume'));
      final g = await tester.startGesture(
        c + const Offset(-60, 0),
        kind: PointerDeviceKind.mouse,
      );
      await g.moveTo(c + const Offset(-42, -42));
      expect(app.speaker.state.volume, closeTo(20 + 45 / 270 * 100, 2));
      await g.moveTo(c + const Offset(0, -60));
      await g.moveTo(c + const Offset(60, 0));
      expect(app.speaker.state.volume, 50);
      await g.up();
      await tester.pump(_moment);
    });

    testWidgets('a finger scrolling over the lights leaves the volume alone', (
      tester,
    ) async {
      final app = await _open(tester, size: const Size(360, 780));
      await tester.ensureVisible(_key('volume'));
      await tester.pump();
      final before = app.speaker.state.volume;
      final at = tester.getCenter(_key('volume')) + const Offset(124, 0);
      await tester.dragFrom(at, const Offset(0, -150));
      await tester.pump(_moment);
      expect(app.speaker.state.volume, before);
      expect(
        tester.getCenter(_key('volume')).dy,
        lessThan(at.dy - 100),
        reason: 'the page scrolled instead',
      );
    });
  });

  group('Sound', () {
    testWidgets('picking a preset tells the speaker', (tester) async {
      final link = DemoLink();
      await _open(tester, link: link);
      await _tap(tester, _key('preset-1'));
      expect(link.calls, ['preset:1']);
    });

    testWidgets('moving a band starts from the preset, sent on release', (
      tester,
    ) async {
      final link = DemoLink();
      await _open(tester, link: link);
      await tester.ensureVisible(_key('band-9'));
      await tester.pump();
      final g = await tester.startGesture(
        tester.getCenter(_key('band-9')),
        kind: PointerDeviceKind.mouse,
      );
      await g.moveBy(const Offset(0, 300));
      await tester.pump();
      expect(link.calls, isEmpty, reason: 'nothing while dragging');
      await g.up();
      await tester.pump(_moment);
      expect(link.calls, ['custom:7,6,5,3,1,0,0,0,0,-12']);
      await _tap(tester, _key('eq-flat'));
      expect(link.customBands, everyElement(0));
      expect(_key('eq-flat'), findsNothing);
    });

    testWidgets('is off without a speaker link', (tester) async {
      await _open(tester);
      expect(_key('needs-link'), findsOneWidget);
      expect(find.textContaining('Not available'), findsOneWidget);
      await _tap(tester, _key('preset-1'));
      expect(tester.takeException(), isNull);
    });
  });

  group('Speaker', () {
    testWidgets('renames', (tester) async {
      final link = DemoLink();
      await _open(tester, link: link);
      await _tap(tester, _key('rename'));
      await tester.enterText(_key('rename-field'), 'Kitchen');
      await _tap(tester, _key('rename-save'));
      expect(link.calls, ['rename:Kitchen']);
      expect(_key('rename-field'), findsNothing);
      expect(find.text('Kitchen'), findsNWidgets(2));
    });

    testWidgets('pairing needs a full hold, then a tap stops it', (
      tester,
    ) async {
      final link = DemoLink();
      await _open(tester, link: link);
      await _tap(tester, _key('stereo-hold'));
      expect(link.calls, isEmpty);

      final g = await tester.startGesture(
        tester.getCenter(_key('stereo-hold')),
      );
      for (var i = 0; i < 18; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await g.up();
      await tester.pump(_moment);
      expect(link.calls, ['pair:true']);
      await _tap(tester, _key('stereo-hold'));
      expect(link.calls, ['pair:true', 'pair:false']);
    });
  });

  group('Tools', () {
    testWidgets('the sleep timer starts, counts down and stops', (
      tester,
    ) async {
      final app = await _open(tester);
      await _tap(tester, _key('sleep-switch'));
      expect(app.tools.sleepRemaining!.inSeconds, closeTo(1800, 5));
      expect(_key('sleep-remaining'), findsOneWidget);
      await _tap(tester, _key('sleep-switch'));
      expect(app.tools.sleepRemaining, isNull);
    });

    testWidgets('the ruler sets the minutes of a running timer', (
      tester,
    ) async {
      final app = await _open(tester);
      await _tap(tester, _key('sleep-switch'));
      final g = await tester.startGesture(
        tester.getCenter(_key('sleep-ruler')),
        kind: PointerDeviceKind.mouse,
      );
      await g.moveBy(const Offset(-90, 0)); // ten minutes
      await g.moveBy(Offset.zero);
      await g.up();
      for (var i = 0; i < 200; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(app.tools.sleepRemaining!.inMinutes, greaterThanOrEqualTo(39));
      app.tools.cancelSleep();
    });

    testWidgets('the cap switches off and comes back', (tester) async {
      final app = await _open(tester);
      await _tap(tester, _key('cap-switch'));
      expect(app.tools.volumeCap, 80);
      await _tap(tester, _key('cap-slider')); // the middle
      expect(app.tools.volumeCap, 50);
      await _tap(tester, _key('cap-switch'));
      expect(app.tools.volumeCap, isNull);
      expect(find.text('No cap'), findsOneWidget);
      await _tap(tester, _key('cap-switch'));
      expect(app.tools.volumeCap, 50);
    });

    testWidgets('alarm time, days and switch', (tester) async {
      final app = await _open(tester);
      await _tap(tester, _key('alarm-switch'));
      await _tap(tester, _key('alarm-day-6'));
      expect(app.tools.alarmOn, isTrue);
      expect(app.tools.alarmDays, {6});
      // The bottom of the ring is noon.
      await tester.tapAt(
        tester.getCenter(_key('alarm-ring')) + const Offset(0, 80),
      );
      await tester.pump(_moment);
      expect(app.tools.alarmMinutes, 12 * 60);
    });

    testWidgets('night hours move in whole hours', (tester) async {
      final app = await _open(tester);
      final range = tester.getRect(_key('night-range'));
      final hour = (range.width - 22) / 16;
      // 22:00 is four hours in; drag it to 20:00.
      await tester.dragFrom(
        range.topLeft + Offset(11 + 4 * hour, 20),
        Offset(-2 * hour, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(_moment);
      expect(app.tools.nightStart, 20 * 60);
      expect(app.tools.nightEnd, 7 * 60);
    });
  });
}
