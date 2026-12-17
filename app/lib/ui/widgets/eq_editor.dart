import 'package:flutter/material.dart';

import '../../link/speaker_link.dart';
import '../theme/palette.dart';
import 'eq_curve.dart';
import 'page_frame.dart' show GlowChip;

/// Drawn shapes for the five presets, in [eqPresetNames] order. The official
/// app never shows its preset curves, so these are illustrations, not data.
const _previewShapes = <List<double>>[
  [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
  [0, 0, 0, 0, 0, 1, 3, 5, 7, 8],
  [0, 0, 0, 0, 0, -1, -3, -5, -7, -8],
  [8, 7, 5, 3, 1, 0, 0, 0, 0, 0],
  [-8, -7, -5, -3, -1, 0, 0, 0, 0, 0],
];

const _bandLabels = [
  '31',
  '62',
  '125',
  '250',
  '500',
  '1k',
  '2k',
  '4k',
  '8k',
  '16k',
];

/// Presets, the curve and ten band sliders. The sliders belong to the Custom
/// chip: picking it sends the remembered bands, and letting go of a slider
/// sends the new ones. Nothing is sent while dragging.
class EqEditor extends StatefulWidget {
  const EqEditor({super.key, required this.palette, required this.link});

  final EggelPalette palette;
  final SpeakerLink? link;

  @override
  State<EqEditor> createState() => _EqEditorState();
}

class _EqEditorState extends State<EqEditor> {
  /// The bands while a finger is down, so the curve follows it.
  List<int>? _dragging;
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

  void _drag(int band, double v) {
    final next = List.of(_dragging ?? widget.link!.customBands);
    next[band] = v.round();
    setState(() => _dragging = next);
  }

  Future<void> _release() async {
    final bands = _dragging;
    if (bands == null) return;
    await _run(() => widget.link!.setCustomEq(bands));
    if (mounted) setState(() => _dragging = null);
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.link;
    final palette = widget.palette;
    final live = l != null && l.status == LinkStatus.connected;
    final custom = l?.customActive ?? false;
    final preset = (l?.eqPreset ?? 0).clamp(0, eqPresetNames.length - 1);
    final gains = custom
        ? [for (final b in _dragging ?? l!.customBands) b.toDouble()]
        : _previewShapes[preset];
    final canDrag = live && custom;
    final flat = custom && l!.customBands.every((b) => b == 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Opacity(
          opacity: live ? 1 : 0.55,
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (var i = 0; i < eqPresetNames.length; i++)
                GlowChip(
                  key: Key('preset-$i'),
                  label: eqPresetNames[i],
                  palette: palette,
                  selected: !custom && i == preset,
                  onTap: live ? () => _run(() => l.setEqPreset(i)) : null,
                ),
              GlowChip(
                key: const Key('preset-custom'),
                label: 'Custom',
                palette: palette,
                selected: custom,
                onTap: live
                    ? () => _run(() => l.setCustomEq(l.customBands))
                    : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Well(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
          child: EqCurve(gains: gains, palette: palette, height: 150),
        ),
        const SizedBox(height: 20),
        Opacity(
          opacity: canDrag ? 1 : 0.55,
          child: Well(
            padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
            child: SliderTheme(
              data: SliderThemeData(
                trackHeight: 4,
                activeTrackColor: palette.accent,
                inactiveTrackColor: Colors.white.withValues(alpha: 0.14),
                thumbColor: palette.accent,
                disabledActiveTrackColor: palette.accent,
                disabledInactiveTrackColor: Colors.white.withValues(
                  alpha: 0.14,
                ),
                disabledThumbColor: palette.accent,
                thumbShape: const RoundSliderThumbShape(
                  disabledThumbRadius: 7,
                  enabledThumbRadius: 7,
                ),
                overlayShape: SliderComponentShape.noOverlay,
                trackShape: const RoundedRectSliderTrackShape(),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i < _bandLabels.length; i++)
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            '${gains[i] > 0 ? '+' : ''}${gains[i].round()}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: eggelText,
                            ),
                          ),
                          SizedBox(
                            height: 132,
                            child: RotatedBox(
                              quarterTurns: 3,
                              child: Slider(
                                key: Key('band-$i'),
                                value: gains[i],
                                min: -SpeakerLink.maxBandDb.toDouble(),
                                max: SpeakerLink.maxBandDb.toDouble(),
                                semanticFormatterCallback: (v) =>
                                    '${_bandLabels[i]} hertz, ${v.round()} decibels',
                                onChanged: canDrag ? (v) => _drag(i, v) : null,
                                onChangeEnd: canDrag ? (_) => _release() : null,
                              ),
                            ),
                          ),
                          Text(
                            _bandLabels[i],
                            style: const TextStyle(
                              fontSize: 11,
                              color: eggelMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(
                _error ??
                    (custom
                        ? 'Each band goes from -12 to +12 dB. The speaker changes when you let go.'
                        : 'Pick Custom to set the bands yourself. Preset curves are drawn as a hint, not measured.'),
                key: const Key('bands-note'),
                style: const TextStyle(
                  fontSize: 13,
                  color: eggelMuted,
                  height: 1.4,
                ),
              ),
            ),
            if (canDrag && !flat) ...[
              const SizedBox(width: 12),
              GlowChip(
                key: const Key('eq-flat'),
                label: 'Flat',
                palette: palette,
                selected: false,
                onTap: () => _run(() => l.setCustomEq(List.filled(10, 0))),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// The dark inset box behind the EQ curve and the band sliders.
class Well extends StatelessWidget {
  const Well({super.key, required this.child, required this.padding});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.25),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
    ),
    child: child,
  );
}
