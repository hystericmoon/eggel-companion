import 'dart:async';
import 'dart:typed_data';

import 'package:eggel_companion/link/ble_link.dart';
import 'package:eggel_companion/link/speaker_link.dart';
import 'package:eggel_companion/link/tuya_protocol.dart';
import 'package:eggel_companion/ui/theme/palette.dart';
import 'package:eggel_companion/ui/widgets/eq_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// A made-up key and ids: never the real speaker's.
const _creds = TuyaCredentials(
  uuid: 'uuidtest00000000',
  deviceId: 'devtest000000000',
  localKey: 'k3y!ab',
);

TuyaCodec _codec() => TuyaCodec(
  localKey: _creds.localKey,
  uuid: _creds.uuid,
  deviceId: _creds.deviceId,
  random: (n) => Uint8List(n),
);

/// Plays the speaker's side of the handshake over [BleLink].
class FakeBle implements BleLink {
  final _events = StreamController<LinkEvent>.broadcast();
  final _speaker = _codec();
  final received = <TuyaFrame>[];
  bool connected = false;

  @override
  Stream<LinkEvent> get events => _events.stream;
  @override
  int get packetSize => 20;

  @override
  Future<void> connect() async {
    scheduleMicrotask(() => _events.add(LinkStatusEvent('connected')));
  }

  void _emit(int code, List<int> body, {int responseTo = 0}) {
    for (final p in _speaker.build(
      code,
      body,
      packetSize: 20,
      responseTo: responseTo,
    )) {
      _events.add(LinkDataEvent(p));
    }
  }

  @override
  Future<void> write(Uint8List packet) async {
    final f = _speaker.feed(packet);
    if (f == null) return;
    received.add(f);
    if (f.code == TuyaCode.deviceInfo) {
      final info = Uint8List(40)..setAll(6, [1, 2, 3, 4, 5, 6]);
      _speaker.startSession(info);
      _emit(TuyaCode.deviceInfo, info, responseTo: f.seq);
    } else if (f.code == TuyaCode.pair) {
      _emit(TuyaCode.pair, [2], responseTo: f.seq);
    } else if (f.code == TuyaCode.refresh) {
      _emit(TuyaCode.dpReport, [
        0, 0, 0, 0, 0, 0x80, 0, //
        ...encodeDataPoints([
          DataPoint.enumeration(Dp.eqPreset, 3),
          DataPoint(Dp.battery, 2, Uint8List.fromList([0, 0, 0, 87])),
        ]),
      ]);
    }
  }

  @override
  Future<void> disconnect() async {}
  @override
  void dispose() => _events.close();
}

void main() {
  test('frames survive a round trip, split into 20-byte packets', () {
    final a = _codec();
    final b = _codec();
    final info = Uint8List(40)..setAll(6, [9, 8, 7, 6, 5, 4]);
    a.startSession(info);
    b.startSession(info);
    final body = List.generate(50, (i) => i);
    TuyaFrame? got;
    for (final p in a.build(TuyaCode.dpWrite, body, packetSize: 20)) {
      expect(p.length, lessThanOrEqualTo(20));
      got = b.feed(p) ?? got;
    }
    expect(got, isNotNull);
    expect(got!.crcOk, isTrue);
    expect(got.code, TuyaCode.dpWrite);
    expect(got.body, body);
  });

  test('parses the full report captured from the speaker', () {
    final body = Uint8List.fromList(
      _hex(
        '000000000080000201000100050200040000001a14010001011504000100'
        '1b02000400000064',
      ),
    );
    final dps = parseDataPoints(body, start: 7);
    expect(dps.map((d) => d.id), [2, 5, 20, 21, 27]);
    expect(dps[1].asInt, 26);
    expect(dps[3].asInt, 0);
    expect(dps[4].asInt, 100);
  });

  test('encodes the EQ write like the phone does', () {
    final dps = encodeDataPoints([
      DataPoint.boolean(20, true),
      DataPoint.enumeration(21, 3),
    ]);
    expect(dps, _hex('14010001011504000103'));
  });

  test('pair body is 46 bytes', () {
    expect(_codec().pairBody().length, 46);
  });

  test('link handshakes, shows battery and EQ, and writes a preset', () async {
    final ble = FakeBle();
    final link = SpeakerLink(ble, credentials: _creds);
    await link.start();
    for (var i = 0; i < 100 && link.battery == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(link.status, LinkStatus.connected);
    expect(link.battery, 87);
    expect(link.eqPreset, 3);

    await link.setEqPreset(1);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final write = ble.received.lastWhere((f) => f.code == TuyaCode.dpWrite);
    expect(write.body.sublist(5), _hex('14010001011504000101'));
    expect(link.eqPreset, 1);

    await link.rename('Kitchen');
    await link.setSpeakerVolume(40);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final writes = ble.received
        .where((f) => f.code == TuyaCode.dpWrite)
        .toList();
    expect(writes[writes.length - 2].body.sublist(5), [
      ..._hex('2000'),
      0,
      7,
      ...'Kitchen'.codeUnits,
    ]);
    expect(
      writes.last.body.sublist(5),
      _hex(
        '050200040000'
        '0028',
      ),
    );
    expect(link.name, 'Kitchen');
    expect(link.volume, 40);
    await expectLater(link.rename(''), throwsArgumentError);
    link.dispose();
  });

  Future<(SpeakerLink, FakeBle)> connected({
    List<int>? bands,
    bool active = false,
    void Function(List<int>, bool)? onCustomEq,
  }) async {
    final ble = FakeBle();
    final link = SpeakerLink(
      ble,
      credentials: _creds,
      pairingWindow: const Duration(milliseconds: 100),
      customBands: bands,
      customActive: active,
      onCustomEq: onCustomEq,
    );
    await link.start();
    for (var i = 0; i < 100 && link.battery == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return (link, ble);
  }

  List<int> lastWrite(FakeBle ble) =>
      ble.received.lastWhere((f) => f.code == TuyaCode.dpWrite).body.sublist(5);

  test('custom EQ bytes match the captured scene', () async {
    final saved = <(List<int>, bool)>[];
    final (link, ble) = await connected(
      onCustomEq: (b, a) => saved.add((b, a)),
    );
    const bands = [-12, 6, 3, -3, 0, 0, 0, 0, 0, 12];
    await link.setCustomEq(bands);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    // From the 2026-12-17 capture, choosing a saved scene.
    expect(
      lastWrite(ble),
      _hex('14010001011600000d000a65b4c6c3bdc0c0c0c0c0cc'),
    );
    expect(link.customActive, isTrue);
    expect(saved.single.$1, bands);
    expect(decodeCustomEq(encodeCustomEq(bands)), bands);

    await link.setEqPreset(4);
    expect(link.customActive, isFalse);
    expect(link.customBands, bands, reason: 'kept for next time');
    await expectLater(
      link.setCustomEq(List.filled(10, 13)),
      throwsArgumentError,
    );
    link.dispose();
  });

  test('a full status does not end a remembered custom EQ', () async {
    final (link, _) = await connected(bands: List.filled(10, 2), active: true);
    expect(link.eqPreset, 3);
    expect(link.customActive, isTrue);
    link.applyReport([DataPoint.enumeration(Dp.eqPreset, 3)], full: true);
    expect(link.customActive, isTrue);
    link.applyReport([DataPoint.enumeration(Dp.eqPreset, 3)]);
    expect(link.customActive, isFalse);
    link.dispose();
  });

  test('stereo pairing starts, stops and times out', () async {
    final (link, ble) = await connected();
    await link.setStereoPairing(true);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(lastWrite(ble), _hex('1d01000101'));
    expect(link.stereoPairing, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(link.stereoPairing, isFalse);
    await link.setStereoPairing(false);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(lastWrite(ble), _hex('1d01000100'));
    link.dispose();
  });

  testWidgets('sliders unlock with Custom and send on release', (tester) async {
    final ble = FakeBle();
    final link = SpeakerLink(ble, credentials: _creds);
    link.start();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(seconds: 2));
    expect(link.status, LinkStatus.connected);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: link,
              builder: (_, _) => EqEditor(palette: ember, link: link),
            ),
          ),
        ),
      ),
    );
    Slider band(int i) => tester.widget(find.byKey(Key('band-$i')));
    expect(band(0).onChanged, isNull);

    await tester.tap(find.byKey(const Key('preset-custom')));
    await tester.pumpAndSettle();
    expect(band(0).onChanged, isNotNull);

    final before = ble.received.length;
    final g = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('band-0'))),
    );
    await g.moveBy(const Offset(0, 30));
    await g.moveBy(const Offset(0, 200));
    await tester.pump();
    expect(ble.received.length, before, reason: 'nothing while dragging');
    await g.up();
    await tester.pumpAndSettle();
    expect(link.customBands.first, -12);
    expect(lastWrite(ble).last, 0xC0);
    link.dispose();
    await tester.pump(const Duration(seconds: 10));
  });

  test('without credentials the link stays off', () async {
    final link = SpeakerLink(FakeBle());
    expect(link.available, isFalse);
    await link.start();
    expect(link.status, LinkStatus.off);
    link.dispose();
  });
}

List<int> _hex(String s) => [
  for (var i = 0; i < s.length; i += 2)
    int.parse(s.substring(i, i + 2), radix: 16),
];
