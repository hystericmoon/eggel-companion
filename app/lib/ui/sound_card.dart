import 'package:flutter/material.dart';

import '../link/speaker_link.dart';
import 'theme/palette.dart';
import 'tools_cards.dart' show CardTitle;
import 'widgets/control_area.dart';
import 'widgets/eq_faders.dart';
import 'widgets/rubber_segment.dart';

/// Drawn shapes for the five presets, in [eqPresetNames] order. The official
/// app never shows its preset curves, so these are illustrations, not data.
const _shapes = <List<int>>[
  [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
  [0, 0, 0, 0, 0, 1, 3, 5, 6, 7],
  [0, 0, 0, 0, 0, -1, -3, -5, -6, -7],
  [7, 6, 5, 3, 1, 0, 0, 0, 0, 0],
  [-7, -6, -5, -3, -1, 0, 0, 0, 0, 0],
];

/// EQ presets and ten bands. Moving a band switches to Custom, starting from
/// the shape on screen. The speaker is told once the band is let go.
class SoundCard extends StatefulWidget {
  const SoundCard({
    super.key,
    required this.palette,
    required this.link,
    this.phone = false,
  });

  final EggelPalette palette;
  final SpeakerLink? link;
  final bool phone;

  @override
  State<SoundCard> createState() => _SoundCardState();
}

class _SoundCardState extends State<SoundCard> {
  /// The bands from the first touch until the speaker has taken them.
  List<int>? _moving;
  String? _error;

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      if (mounted) setState(() => _error = null);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'The speaker did not take the change. Try again.',
        );
      }
    }
  }

  Future<void> _release() async {
    final sent = _moving;
    if (sent == null) return;
    await _run(() => widget.link!.setCustomEq(sent));
    // Keep newer moves made while the speaker was answering.
    if (mounted && identical(sent, _moving)) setState(() => _moving = null);
  }

  String _note(SpeakerLink? l, bool live, bool custom) {
    if (l == null) return 'Not available on this device yet';
    if (!l.available) return 'Needs the speaker key in settings.json';
    if (!live) return l.detail.isEmpty ? 'Connecting to the speaker' : l.detail;
    return custom ? 'Your own sound' : 'Drag a band to make it yours';
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.link;
    final live = l != null && l.status == LinkStatus.connected;
    final custom = _moving != null || (l?.customActive ?? false);
    final preset = (l?.eqPreset ?? 0).clamp(0, eqPresetNames.length - 1);
    final bands = _moving ?? (custom ? l!.customBands : _shapes[preset]);
    final flat = bands.every((b) => b == 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CardTitle(
          'Sound',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              Flexible(
                child: Text(
                  _error ?? _note(l, live, custom),
                  key: const Key('eq-note'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: dimText,
                ),
              ),
              if (live && custom && !flat)
                Pressable(
                  key: const Key('eq-flat'),
                  label: 'Reset',
                  onTap: () => _run(() => l.setCustomEq(List.filled(10, 0))),
                  child: Text('Reset', style: inter(14)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Opacity(
          opacity: live ? 1 : 0.5,
          child: Column(
            children: [
              RubberSegment(
                items: const [...eqPresetNames, 'Custom'],
                selected: custom ? 5 : preset,
                scrolls: widget.phone,
                itemKey: (i) => Key(i == 5 ? 'preset-custom' : 'preset-$i'),
                onSelected: !live
                    ? null
                    : (i) => _run(
                        () => i == 5
                            ? l.setCustomEq(l.customBands)
                            : l.setEqPreset(i),
                      ),
              ),
              const SizedBox(height: 18),
              EqFaders(
                bands: bands,
                accent: widget.palette.accent,
                enabled: live,
                gap: widget.phone ? 4 : 8,
                onChanged: (band, db) => setState(
                  () => _moving = List.of(_moving ?? bands)..[band] = db,
                ),
                onReleased: _release,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
