import 'package:flutter/material.dart';

import '../link/speaker_link.dart';
import 'theme/palette.dart';
import 'widgets/eq_editor.dart';
import 'widgets/glass.dart';
import 'widgets/page_frame.dart';

/// Sound: EQ presets and custom bands. Live when the speaker link is connected; otherwise a
/// preview that says why, so nothing pretends to change the sound.
class SoundPage extends StatelessWidget {
  const SoundPage({super.key, required this.palette, this.link});

  final EggelPalette palette;
  final SpeakerLink? link;

  @override
  Widget build(BuildContext context) {
    final l = link;
    if (l == null) return _build(context, null);
    return ListenableBuilder(listenable: l, builder: (c, _) => _build(c, l));
  }

  Widget _build(BuildContext context, SpeakerLink? l) {
    final live = l != null && l.status == LinkStatus.connected;
    final note = l == null
        ? 'The equalizer needs the speaker link, which is not available on this device yet. This is a preview.'
        : !l.available
        ? 'Add the speaker\'s Tuya key to settings.json to turn on the equalizer. This is a preview.'
        : live
        ? 'Changes are made on the speaker itself.'
        : '${l.detail.isEmpty ? 'Connecting to the speaker' : l.detail}. This is a preview until it connects.';
    return PageFrame(
      palette: palette,
      title: 'Sound',
      children: [
        GlassCard(
          child: Row(
            children: [
              Icon(
                live ? Icons.link : Icons.lock_outline,
                color: palette.accent,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  note,
                  key: const Key('eq-note'),
                  style: const TextStyle(fontSize: 13, color: eggelMuted),
                ),
              ),
            ],
          ),
        ),
        EqEditor(palette: palette, link: l),
      ],
    );
  }
}
