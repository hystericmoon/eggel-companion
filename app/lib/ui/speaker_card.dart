import 'package:flutter/material.dart';

import '../link/speaker_link.dart';
import 'theme/palette.dart';
import 'tools_cards.dart' show BigNumber, CardTitle, InkButton;
import 'widgets/control_area.dart';
import 'widgets/speaker_widgets.dart';

/// The speaker itself: battery, name and stereo pairing. All of it needs the
/// speaker link, so without one the card says why.
class SpeakerCard extends StatefulWidget {
  const SpeakerCard({
    super.key,
    required this.palette,
    required this.link,
    required this.name,
  });

  final EggelPalette palette;
  final SpeakerLink? link;

  /// Shown until the speaker has told its own name.
  final String name;

  @override
  State<SpeakerCard> createState() => _SpeakerCardState();
}

class _SpeakerCardState extends State<SpeakerCard> {
  final _field = TextEditingController();
  bool _renaming = false;
  String? _nameError;
  String? _pairError;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    try {
      await widget.link!.rename(_field.text);
      if (mounted) {
        setState(() {
          _renaming = false;
          _nameError = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _nameError = e is ArgumentError
              ? '${e.message}'
              : 'The speaker did not answer. Try again.',
        );
      }
    }
  }

  Future<void> _pair(bool on) async {
    try {
      await widget.link!.setStereoPairing(on);
      if (mounted) setState(() => _pairError = null);
    } catch (_) {
      if (mounted) {
        setState(() => _pairError = 'The speaker did not answer. Try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.link;
    final live = l != null && l.status == LinkStatus.connected;
    final name = l?.name ?? widget.name;
    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.end,
          style: inter(15),
        ),
        if (live) Text(_renaming ? 'Cancel' : 'Tap to rename', style: dimText),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CardTitle('Speaker'),
        const SizedBox(height: 18),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BigNumber(
                  key: const Key('battery'),
                  '${l?.battery ?? '--'}',
                  unit: '%',
                ),
                const SizedBox(height: 6),
                Text('Battery', style: dimText),
              ],
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Align(
                alignment: Alignment.bottomRight,
                child: !live
                    ? label
                    : Pressable(
                        key: const Key('rename'),
                        label: _renaming ? 'Cancel renaming' : 'Rename $name',
                        onTap: () => setState(() {
                          _renaming = !_renaming;
                          _nameError = null;
                          _field.text = name;
                        }),
                        child: label,
                      ),
              ),
            ),
          ],
        ),
        if (live && _renaming) ...[
          const SizedBox(height: 14),
          Row(
            spacing: 8,
            children: [
              Expanded(child: _nameField()),
              InkButton(
                key: const Key('rename-save'),
                label: 'Save',
                onTap: _save,
              ),
            ],
          ),
          if (_nameError != null) ...[
            const SizedBox(height: 8),
            Text(_nameError!, style: dimText),
          ],
        ],
        const SizedBox(height: 18),
        PowerCells(percent: l?.battery),
        const SizedBox(height: 18),
        const Spacer(),
        if (!live)
          Text(
            l == null
                ? 'Battery, name and stereo pairing need the speaker link, which is not available on this device yet.'
                : !l.available
                ? 'Battery, name and stereo pairing need the speaker key in settings.json.'
                : l.detail.isEmpty
                ? 'Connecting to the speaker.'
                : l.detail,
            key: const Key('needs-link'),
            style: dimText,
          )
        else ...[
          Text(
            _pairError ?? 'Pair a second Active 3 for stereo. The speaker may make a sound.',
            key: const Key('stereo-note'),
            style: dimText,
          ),
          const SizedBox(height: 12),
          HoldButton(
            key: const Key('stereo-hold'),
            label: 'Hold to pair',
            busyLabel: 'Looking for a speaker. Tap to stop',
            busy: l.stereoPairing,
            accent: widget.palette.accent,
            onHeld: () => _pair(true),
            onCancel: () => _pair(false),
          ),
        ],
      ],
    );
  }

  Widget _nameField() => TextField(
    key: const Key('rename-field'),
    controller: _field,
    autofocus: true,
    maxLength: SpeakerLink.maxNameBytes,
    style: inter(15),
    cursorColor: eggelInk,
    onSubmitted: (_) => _save(),
    decoration: InputDecoration(
      counterText: '',
      isDense: true,
      filled: true,
      fillColor: eggelWell,
      hintText: 'Speaker name',
      hintStyle: dimText,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    ),
  );
}
