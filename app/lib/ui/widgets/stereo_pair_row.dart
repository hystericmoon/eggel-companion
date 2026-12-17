import 'package:flutter/material.dart';

import '../../link/speaker_link.dart';
import '../theme/palette.dart';
import 'page_frame.dart' show GlowChip;

/// Starts or stops stereo pairing with a second Active 3.
class StereoPairRow extends StatefulWidget {
  const StereoPairRow({super.key, required this.link, required this.palette});

  final SpeakerLink link;
  final EggelPalette palette;

  @override
  State<StereoPairRow> createState() => _StereoPairRowState();
}

class _StereoPairRowState extends State<StereoPairRow> {
  String? _error;

  Future<void> _toggle(bool on) async {
    try {
      await widget.link.setStereoPairing(on);
      if (mounted) setState(() => _error = null);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'The speaker did not answer. Try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pairing = widget.link.stereoPairing;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Stereo pair',
                  style: TextStyle(fontSize: 14, color: eggelText),
                ),
                const SizedBox(height: 2),
                Text(
                  _error ??
                      (pairing
                          ? 'Looking for the second speaker for about 10 seconds.'
                          : 'Turn on a second Active 3 nearby, then start. The speaker may make a sound.'),
                  key: const Key('stereo-note'),
                  style: const TextStyle(fontSize: 12, color: eggelMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          GlowChip(
            key: const Key('stereo-toggle'),
            label: pairing ? 'Stop' : 'Start',
            palette: widget.palette,
            selected: pairing,
            onTap: () => _toggle(!pairing),
          ),
        ],
      ),
    );
  }
}
