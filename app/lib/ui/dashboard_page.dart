import 'package:flutter/material.dart';

import '../link/speaker_link.dart';
import '../speaker/speaker.dart';
import '../tools/megaphone.dart';
import '../tools/tools_controller.dart';
import 'megaphone_card.dart';
import 'motion/backdrop.dart';
import 'sound_card.dart';
import 'speaker_card.dart';
import 'theme/palette.dart';
import 'tools_cards.dart';
import 'widgets/control_area.dart';
import 'widgets/glow_card.dart';
import 'widgets/speaker_widgets.dart';
import 'widgets/studio_knob.dart';

/// Short name of the connection, from the output's name: "USB-C", "Bluetooth"
/// or empty when it can't be told.
String outputLabel(String name) {
  final n = name.toLowerCase();
  if (n.contains('active 3')) return 'Bluetooth';
  return n.contains('(speaker)') ? 'USB-C' : '';
}

/// The whole app on one page: now playing, volume, sound, speaker and tools.
/// Twelve columns on wide windows, one on phones.
class DashboardPage extends StatelessWidget {
  const DashboardPage({
    super.key,
    required this.speaker,
    required this.theme,
    required this.tools,
    this.link,
    this.megaphone,
  });

  final Speaker speaker;
  final ThemeController theme;
  final ToolsController tools;
  final SpeakerLink? link;
  final Megaphone? megaphone;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([theme, tools, ?link]),
      builder: (context, _) => StreamBuilder<SpeakerState>(
        stream: speaker.states,
        initialData: speaker.state,
        builder: (context, snap) => Scaffold(
          backgroundColor: eggelBackground,
          body: Backdrop(
            palette: theme.palette,
            child: SafeArea(
              // The page scrolls behind the navigation bar.
              bottom: false,
              child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  padding:
                      (box.maxWidth <= 620
                          ? const EdgeInsets.fromLTRB(14, 14, 14, 24)
                          : const EdgeInsets.fromLTRB(20, 24, 20, 48)) +
                      EdgeInsets.only(
                        bottom: MediaQuery.viewPaddingOf(context).bottom,
                      ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1200),
                      child: _page(snap.data!, box.maxWidth),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _page(SpeakerState s, double width) {
    final palette = theme.palette;
    final wide = width > 1040;
    final phone = width <= 620;
    final pad = phone ? 18.0 : 22.0;
    GlowCard card(Widget child) =>
        GlowCard(palette: palette, padding: pad, child: child);

    final now = card(
      _NowPlaying(speaker: speaker, state: s, palette: palette, phone: phone),
    );
    final volume = card(
      _Volume(speaker: speaker, state: s, palette: palette, tools: tools),
    );
    final sound = card(SoundCard(palette: palette, link: link, phone: phone));
    final speakerCard = card(
      SpeakerCard(palette: palette, link: link, name: s.name),
    );
    final mega = megaphone;
    final megaCard = mega == null
        ? null
        : card(
            MegaphoneCard(
              megaphone: mega,
              accent: palette.accent,
              connected: s.connected,
            ),
          );
    final toolCards = [
      card(SleepCard(tools: tools, accent: palette.accent)),
      card(CapCard(tools: tools, accent: palette.accent)),
      card(AlarmCard(tools: tools, accent: palette.accent)),
      card(NightCard(tools: tools, accent: palette.accent)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(state: s, link: link, theme: theme),
        const SizedBox(height: 20),
        if (!s.mediaAccess) ...[
          card(_AccessBanner(onAllow: speaker.requestMediaAccess)),
          const SizedBox(height: 16),
        ],
        if (wide) ...[
          _CardRow([(7, now), (5, volume)]),
          _CardRow([(8, sound), (4, speakerCard)]),
          _CardRow([for (final c in toolCards) (3, c)]),
          if (megaCard != null) _CardRow([(12, megaCard)]),
        ] else ...[
          for (final c in [now, volume, ?megaCard, sound, speakerCard])
            _CardRow([(12, c)]),
          if (phone)
            for (final c in toolCards) _CardRow([(12, c)])
          else ...[
            _CardRow([(6, toolCards[0]), (6, toolCards[1])]),
            _CardRow([(6, toolCards[2]), (6, toolCards[3])]),
          ],
        ],
      ],
    );
  }
}

/// Cards side by side, each as tall as the tallest. The numbers are columns
/// out of twelve, with the 16 px gaps taken into account.
class _CardRow extends StatelessWidget {
  const _CardRow(this.cells);
  final List<(int, Widget)> cells;

  @override
  Widget build(BuildContext context) {
    const gap = 16.0;
    return Padding(
      padding: const EdgeInsets.only(bottom: gap),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, (span, child)) in cells.indexed) ...[
              if (i > 0) const SizedBox(width: gap),
              Expanded(flex: span, child: child),
            ],
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.state, required this.link, required this.theme});

  final SpeakerState state;
  final SpeakerLink? link;
  final ThemeController theme;

  @override
  Widget build(BuildContext context) {
    final accent = theme.palette.accent;
    final out = outputLabel(state.name);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 12,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              link?.name ?? state.name,
              key: const Key('speaker-name'),
              style: inter(30, weight: 600, tracking: -0.04, height: 1.05),
            ),
            const SizedBox(height: 6),
            Text('Eggel', style: dimText),
          ],
        ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [
            Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 15),
              decoration: BoxDecoration(
                color: eggelWell,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: state.connected ? accent : eggelDim,
                      boxShadow: [
                        if (state.connected)
                          BoxShadow(color: accent, blurRadius: 10),
                      ],
                    ),
                  ),
                  Text(
                    state.connected ? 'Connected' : 'Not connected',
                    key: const Key('status'),
                    style: inter(14),
                  ),
                  if (state.connected && out.isNotEmpty)
                    Text(out, style: dimText),
                ],
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final p in allPalettes)
                  _ThemeDot(theme: theme, palette: p),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _ThemeDot extends StatelessWidget {
  const _ThemeDot({required this.theme, required this.palette});

  final ThemeController theme;
  final EggelPalette palette;

  @override
  Widget build(BuildContext context) {
    final on = theme.palette == palette;
    return Pressable(
      key: Key('theme-${palette.name.toLowerCase()}'),
      label: palette.name,
      tooltip: true,
      selected: on,
      onTap: () => theme.select(palette),
      child: SizedBox(
        width: 34,
        height: 44,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: on ? 28 : 18,
            height: on ? 28 : 18,
            padding: EdgeInsets.all(on ? 5 : 0),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                width: on ? 2 : 0,
                color: on ? eggelInk : palette.accent,
                style: on ? BorderStyle.solid : BorderStyle.none,
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: palette.accent,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AccessBanner extends StatelessWidget {
  const _AccessBanner({required this.onAllow});
  final VoidCallback onAllow;

  @override
  Widget build(BuildContext context) => Row(
    key: const Key('access-banner'),
    spacing: 16,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Show what\'s playing', style: inter(15)),
            const SizedBox(height: 2),
            Text(
              'Allow access so the app can read the track and control playback.',
              style: dimText,
            ),
          ],
        ),
      ),
      InkButton(label: 'Allow', onTap: onAllow),
    ],
  );
}

class _NowPlaying extends StatelessWidget {
  const _NowPlaying({
    required this.speaker,
    required this.state,
    required this.palette,
    required this.phone,
  });

  final Speaker speaker;
  final SpeakerState state;
  final EggelPalette palette;
  final bool phone;

  @override
  Widget build(BuildContext context) {
    final on = state.connected;
    final playing = state.playing;
    final align = phone ? TextAlign.center : TextAlign.start;
    final orb = Orb(palette: palette, active: on && playing);
    final info = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: phone
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Text(playing ? 'Now playing' : 'Paused', style: dimText),
        const SizedBox(height: 8),
        ShinyText(
          state.title.isEmpty ? 'Nothing playing' : state.title,
          align: align,
          style: inter(
            phone ? 32 : 38,
            weight: 600,
            tracking: -0.045,
            height: 1.12,
          ),
        ),
        if (state.artist.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            state.artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: inter(16, weight: 400, color: eggelDim),
          ),
        ],
        const SizedBox(height: 22),
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 14,
          children: [
            _round(
              Icons.skip_previous,
              'Previous',
              on ? speaker.previous : null,
            ),
            _round(
              playing ? Icons.pause : Icons.play_arrow,
              playing ? 'Pause' : 'Play',
              !on ? null : (playing ? speaker.pause : speaker.play),
              big: true,
            ),
            _round(Icons.skip_next, 'Next', on ? speaker.next : null),
          ],
        ),
      ],
    );
    return phone
        ? Column(children: [orb, const SizedBox(height: 18), info])
        : Row(
            children: [
              orb,
              const SizedBox(width: 30),
              Expanded(child: info),
            ],
          );
  }

  Widget _round(
    IconData icon,
    String label,
    VoidCallback? onTap, {
    bool big = false,
  }) => Opacity(
    opacity: onTap == null ? 0.4 : 1,
    child: Pressable(
      label: label,
      tooltip: true,
      radius: 99,
      scale: 0.9,
      onTap: onTap,
      child: Container(
        width: big ? 72 : 52,
        height: big ? 72 : 52,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: big ? eggelInk : eggelWell2,
        ),
        child: Icon(
          icon,
          size: big ? 36 : 28,
          color: big ? eggelOnInk : eggelInk,
        ),
      ),
    ),
  );
}

class _Volume extends StatelessWidget {
  const _Volume({
    required this.speaker,
    required this.state,
    required this.palette,
    required this.tools,
  });

  final Speaker speaker;
  final SpeakerState state;
  final EggelPalette palette;
  final ToolsController tools;

  @override
  Widget build(BuildContext context) {
    final cap = tools.effectiveCap;
    return Column(
      children: [
        CardTitle(
          'Volume',
          trailing: Text(
            cap == null ? 'No cap' : 'Capped at $cap',
            style: dimText,
          ),
        ),
        const SizedBox(height: 18),
        Opacity(
          opacity: state.connected ? 1 : 0.5,
          child: StudioKnob(
            key: const Key('volume'),
            value: state.volume,
            cap: cap ?? 100,
            accent: palette.accent,
            enabled: state.connected,
            onChanged: (v) => speaker.setVolume(v.toDouble()),
          ),
        ),
      ],
    );
  }
}
