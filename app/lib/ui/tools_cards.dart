import 'package:flutter/material.dart';

import '../tools/tools_controller.dart';
import 'theme/palette.dart';
import 'widgets/control_area.dart';
import 'widgets/glow_toggle.dart';
import 'widgets/tool_controls.dart';

/// The four tools that run in the app itself. The dashboard rebuilds them when
/// [ToolsController] changes.

class SleepCard extends StatefulWidget {
  const SleepCard({super.key, required this.tools, required this.accent});

  final ToolsController tools;
  final Color accent;

  @override
  State<SleepCard> createState() => _SleepCardState();
}

class _SleepCardState extends State<SleepCard> {
  /// What the ruler shows while the timer is off, or while it is being moved.
  int _minutes = 30;
  bool _moving = false;

  @override
  Widget build(BuildContext context) {
    final tools = widget.tools;
    final left = tools.sleepRemaining;
    final running = left != null && !_moving;
    final minutes = running
        ? (left.inSeconds / 60).ceil().clamp(1, MinuteRuler.max)
        : _minutes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CardTitle(
          'Sleep timer',
          trailing: GlowToggle(
            key: const Key('sleep-switch'),
            label: 'Sleep timer',
            value: left != null,
            accent: widget.accent,
            onChanged: (on) => on
                ? tools.startSleep(Duration(minutes: _minutes))
                : tools.cancelSleep(),
          ),
        ),
        const SizedBox(height: 18),
        running
            ? BigNumber(
                key: const Key('sleep-remaining'),
                _countdown(left),
                unit: ' left',
              )
            : BigNumber('$minutes', unit: ' min'),
        const SizedBox(height: 18),
        const Spacer(),
        MinuteRuler(
          key: const Key('sleep-ruler'),
          minutes: minutes,
          accent: widget.accent,
          onChanged: (m) => setState(() {
            _minutes = m;
            _moving = true;
          }),
          onSettled: (m) {
            setState(() {
              _minutes = m;
              _moving = false;
            });
            // A running timer starts over with the new time.
            if (tools.sleepRemaining != null) {
              tools.startSleep(Duration(minutes: m));
            }
          },
        ),
      ],
    );
  }

  static String _countdown(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
}

class CapCard extends StatefulWidget {
  const CapCard({super.key, required this.tools, required this.accent});

  final ToolsController tools;
  final Color accent;

  @override
  State<CapCard> createState() => _CapCardState();
}

class _CapCardState extends State<CapCard> {
  /// The cap to go back to when it is switched on again.
  late int _last = widget.tools.volumeCap ?? 80;

  @override
  Widget build(BuildContext context) {
    final tools = widget.tools;
    final on = tools.volumeCap != null;
    final cap = tools.volumeCap ?? _last;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CardTitle(
          'Volume cap',
          trailing: GlowToggle(
            key: const Key('cap-switch'),
            label: 'Volume cap',
            value: on,
            accent: widget.accent,
            onChanged: (v) => tools.setVolumeCap(v ? _last : null),
          ),
        ),
        const SizedBox(height: 18),
        BigNumber('$cap', unit: ' max', faded: !on),
        const SizedBox(height: 18),
        const Spacer(),
        Opacity(
          opacity: on ? 1 : 0.5,
          child: WaveSlider(
            key: const Key('cap-slider'),
            label: 'Volume cap',
            value: cap,
            onChanged: (v) {
              setState(() => _last = v);
              if (on) tools.setVolumeCap(v);
            },
          ),
        ),
      ],
    );
  }
}

class AlarmCard extends StatelessWidget {
  const AlarmCard({super.key, required this.tools, required this.accent});

  final ToolsController tools;
  final Color accent;

  static const _days = [
    ('M', 'Monday'),
    ('T', 'Tuesday'),
    ('W', 'Wednesday'),
    ('T', 'Thursday'),
    ('F', 'Friday'),
    ('S', 'Saturday'),
    ('S', 'Sunday'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CardTitle(
          'Alarm',
          trailing: GlowToggle(
            key: const Key('alarm-switch'),
            label: 'Alarm',
            value: tools.alarmOn,
            accent: accent,
            onChanged: (v) => tools.configure(() => tools.alarmOn = v),
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: DayRing(
            key: const Key('alarm-ring'),
            minutes: tools.alarmMinutes,
            accent: accent,
            onChanged: (m) => tools.configure(() => tools.alarmMinutes = m),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            for (final (i, (letter, name)) in _days.indexed)
              Expanded(child: _day(i + 1, letter, name)),
          ],
        ),
        const SizedBox(height: 8),
        LevelStepper(
          text: tools.alarmDays.isEmpty
              ? 'Rings once at volume ${tools.alarmVolume}, while the app is open'
              : 'Rings at volume ${tools.alarmVolume}, while the app is open',
          label: 'Alarm volume',
          value: tools.alarmVolume,
          onChanged: (v) => tools.configure(() => tools.alarmVolume = v),
        ),
      ],
    );
  }

  Widget _day(int day, String letter, String name) {
    final on = tools.alarmDays.contains(day);
    return Pressable(
      key: Key('alarm-day-$day'),
      label: name,
      selected: on,
      radius: 99,
      onTap: () => tools.configure(
        () => on ? tools.alarmDays.remove(day) : tools.alarmDays.add(day),
      ),
      child: SizedBox(
        height: 40,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: on ? eggelInk : eggelWell2,
            ),
            child: Text(
              letter,
              style: inter(13, height: 1, color: on ? eggelOnInk : eggelDim),
            ),
          ),
        ),
      ),
    );
  }
}

class NightCard extends StatelessWidget {
  const NightCard({super.key, required this.tools, required this.accent});

  final ToolsController tools;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CardTitle(
          'Night volume',
          trailing: GlowToggle(
            key: const Key('night-switch'),
            label: 'Night volume',
            value: tools.nightOn,
            accent: accent,
            onChanged: (v) => tools.configure(() => tools.nightOn = v),
          ),
        ),
        const SizedBox(height: 18),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text.rich(
            TextSpan(
              text: clockText(tools.nightStart),
              children: [
                TextSpan(
                  text: ' to ',
                  style: inter(16, color: eggelDim, height: 1),
                ),
                TextSpan(text: clockText(tools.nightEnd)),
              ],
            ),
            style: inter(28, tracking: -0.05, height: 1),
          ),
        ),
        const SizedBox(height: 8),
        LevelStepper(
          text: 'Stays at ${tools.nightCap} or lower',
          label: 'Night volume limit',
          value: tools.nightCap,
          onChanged: (v) => tools.configure(() => tools.nightCap = v),
        ),
        const SizedBox(height: 18),
        const Spacer(),
        NightRange(
          key: const Key('night-range'),
          start: tools.nightStart,
          end: tools.nightEnd,
          accent: accent,
          onChanged: (start, end) => tools.configure(() {
            tools.nightStart = start;
            tools.nightEnd = end;
          }),
        ),
      ],
    );
  }
}

// ---- Shared bits -----------------------------------------------------------

class CardTitle extends StatelessWidget {
  const CardTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 34),
    child: Row(
      children: [
        Text(title, style: inter(15)),
        const SizedBox(width: 16),
        Expanded(
          child: Align(alignment: Alignment.centerRight, child: trailing),
        ),
      ],
    ),
  );
}

/// A large number with a small gray unit.
class BigNumber extends StatelessWidget {
  const BigNumber(this.value, {super.key, this.unit = '', this.faded = false});

  final String value;
  final String unit;
  final bool faded;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      text: value,
      children: [
        TextSpan(
          text: unit,
          style: inter(16, color: eggelDim, height: 1),
        ),
      ],
    ),
    style: inter(
      34,
      tracking: -0.05,
      height: 1,
      color: faded ? eggelDim : eggelInk,
    ),
  );
}

/// A line of text with small minus and plus buttons, in steps of 5.
class LevelStepper extends StatelessWidget {
  const LevelStepper({
    super.key,
    required this.text,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String text;
  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(text, style: dimText)),
      _button(Icons.remove, 'lower', value - 5),
      _button(Icons.add, 'higher', value + 5),
    ],
  );

  Widget _button(IconData icon, String way, int to) => Pressable(
    label: '$label $way',
    radius: 99,
    scale: 0.9,
    onTap: to < 5 || to > 100 ? null : () => onChanged(to),
    child: Padding(
      padding: const EdgeInsets.all(5),
      child: Container(
        width: 30,
        height: 30,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: eggelWell2,
        ),
        child: Icon(icon, size: 16, color: eggelInk),
      ),
    ),
  );
}

/// A small off-white button.
class InkButton extends StatelessWidget {
  const InkButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    label: label,
    radius: 12,
    onTap: onTap,
    child: Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(
        color: eggelInk,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        widthFactor: 1,
        child: Text(label, style: inter(14, color: eggelOnInk)),
      ),
    ),
  );
}
