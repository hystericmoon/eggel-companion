import 'dart:async';

import 'ble_link.dart';
import 'speaker_link.dart';

/// A speaker link that answers from memory, for `main_demo.dart` and tests.
/// It never touches Bluetooth.
class DemoLink extends SpeakerLink {
  DemoLink({super.pairingWindow}) : super(_NoBle()) {
    status = LinkStatus.connected;
    battery = 78;
    eqPreset = 3;
    name = 'Active 3';
  }

  /// Every change asked for, oldest first.
  final List<String> calls = [];

  Timer? _pairing;

  @override
  bool get available => true;

  @override
  Future<void> start() async {}

  @override
  Future<void> setCustomEq(List<int> bands) async {
    calls.add('custom:${bands.join(',')}');
    customBands = List.of(bands);
    customActive = true;
    notifyListeners();
  }

  @override
  Future<void> setEqPreset(int index) async {
    calls.add('preset:$index');
    customActive = false;
    eqPreset = index;
    notifyListeners();
  }

  @override
  Future<void> setStereoPairing(bool on) async {
    calls.add('pair:$on');
    stereoPairing = on;
    _pairing?.cancel();
    if (on) {
      _pairing = Timer(pairingWindow, () {
        stereoPairing = false;
        notifyListeners();
      });
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _pairing?.cancel();
    super.dispose();
  }

  @override
  Future<void> rename(String newName) async {
    calls.add('rename:$newName');
    name = newName.trim();
    notifyListeners();
  }
}

class _NoBle implements BleLink {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  void dispose() {}
}
