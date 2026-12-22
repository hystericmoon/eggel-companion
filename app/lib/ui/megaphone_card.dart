import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../tools/megaphone.dart';
import 'motion/pointer_field.dart';
import 'theme/palette.dart';
import 'tools_cards.dart';
import 'widgets/glow_toggle.dart';

/// Talk into the phone, heard from the speaker. Hold the button for a quick
/// word, or switch it on to keep talking hands-free.
class MegaphoneCard extends StatelessWidget {
  const MegaphoneCard({
    super.key,
    required this.megaphone,
    required this.accent,
    required this.connected,
  });

  final Megaphone megaphone;
  final Color accent;
  final bool connected;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: megaphone,
    builder: (context, _) {
      final m = megaphone;
      // Stays usable while on, so it can always be switched off.
      final usable = connected || m.on;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(
            'Megaphone',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 10,
              children: [
                Flexible(
                  child: Text(
                    'Keep on',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: dimText,
                  ),
                ),
                IgnorePointer(
                  ignoring: !usable,
                  child: Opacity(
                    opacity: usable ? 1 : 0.4,
                    child: GlowToggle(
                      key: const Key('megaphone-switch'),
                      label: 'Keep the megaphone on',
                      value: m.kept,
                      accent: accent,
                      onChanged: usable ? m.keep : (_) {},
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _TalkButton(megaphone: m, accent: accent, enabled: usable),
          const SizedBox(height: 12),
          Text(
            !usable
                ? 'Connect the speaker over Bluetooth first.'
                : m.message.isNotEmpty
                ? m.message
                : 'Music pauses while you talk. Keep the phone away from the '
                      'speaker, or it whistles.',
            key: const Key('megaphone-note'),
            style: dimText,
          ),
        ],
      );
    },
  );
}

class _TalkButton extends StatelessWidget {
  const _TalkButton({
    required this.megaphone,
    required this.accent,
    required this.enabled,
  });

  final Megaphone megaphone;
  final Color accent;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final m = megaphone;
    final label = m.kept
        ? 'You\'re on'
        : m.on
        ? 'Talk now'
        : 'Hold to talk';
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: label,
      // Holding is hard with a screen reader: a tap switches it on and off.
      onTap: enabled ? () => m.keep(!m.on) : null,
      child: ExcludeSemantics(
        child: Listener(
          onPointerDown: (e) => PointerField.maybeOf(context)?.claim(e.pointer),
          child: RawGestureDetector(
            key: const Key('megaphone-talk'),
            behavior: HitTestBehavior.opaque,
            gestures: {
              // A short wait, so a swipe that begins here still scrolls. Once
              // it is on, the finger can slide without scrolling or stopping.
              if (enabled)
                LongPressGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                      LongPressGestureRecognizer
                    >(
                      () => LongPressGestureRecognizer(
                        duration: const Duration(milliseconds: 120),
                      ),
                      (r) => r
                        ..onLongPressStart = ((_) => m.hold(true))
                        ..onLongPressEnd = ((_) => m.hold(false))
                        ..onLongPressCancel = () => m.hold(false),
                    ),
            },
            child: CustomPaint(
              painter: _VoicePainter(m.level, accent, m.on),
              child: SizedBox(
                height: 96,
                width: double.infinity,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 10,
                  children: [
                    Icon(Icons.campaign_outlined, size: 26, color: _ink(m.on)),
                    Text(label, style: inter(17, color: _ink(m.on))),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Color _ink(bool on) => !enabled
      ? eggelDim
      : on
      ? eggelOnInk
      : eggelInk;
}

/// The button's face: gray when off, the theme color when on, with rings that
/// grow with the voice.
class _VoicePainter extends CustomPainter {
  _VoicePainter(this.level, this.accent, this.on) : super(repaint: level);

  final ValueNotifier<double> level;
  final Color accent;
  final bool on;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(22),
    );
    canvas.drawRRect(shape, Paint()..color = on ? accent : eggelWell2);
    if (!on) return;
    canvas.clipRRect(shape);
    final v = sqrt(level.value.clamp(0.0, 1.0));
    final paint = Paint()..color = eggelInk.withValues(alpha: 0.16);
    for (final r in const [0.45, 0.75, 1.05]) {
      canvas.drawCircle(
        size.center(Offset.zero),
        size.width / 2 * r * v,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_VoicePainter old) => old.accent != accent || old.on != on;
}
