import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/settings.dart';
import '../services/voice_pack.dart';
import '../services/welcome_voice.dart';
import '../widgets/dash_card.dart';
import 'settings_screen.dart';

/// Settings for the voice that welcomes the driver when the car starts.
class WelcomeVoiceSettings extends StatelessWidget {
  const WelcomeVoiceSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final car = WelcomeScript.carFor(s.carBrand, s.carModelName);
    final carName = car?.name ?? 'car';
    return Column(
      children: [
        SettingsGroup('Welcome voice', [
          SettingsSwitch(
            title: 'Welcome voice',
            subtitle:
                'Speaks after the welcome screen when the car starts. Never '
                'over music, the radio or a call; a tap stops it',
            value: s.welcomeVoice,
            onChanged: (v) => s.welcomeVoice = v,
          ),
          // ignore: prefer_const_constructors
          _HearIt(),
          // ignore: prefer_const_constructors
          _Voices(),
          SettingsRow(
            title: 'Chime first',
            subtitle:
                'A short tune as the welcome screen shows, before the voice',
            child: SettingsPills<WelcomeChime>(
              values: WelcomeChime.values,
              selected: s.welcomeChime,
              label: (v) => v.label,
              onSelect: (v) => s.welcomeChime = v,
            ),
          ),
          SettingsRow(
            title: 'Volume',
            subtitle: '${s.welcomeVolume}% of the music volume',
            child: Slider(
              activeColor: accent,
              min: 10,
              max: 100,
              divisions: 9,
              value: s.welcomeVolume.toDouble(),
              onChanged: (v) => s.welcomeVolume = v.round(),
            ),
          ),
        ]),
        SettingsGroup('What it says', [
          SettingsRow(
            title: 'Greeting',
            subtitle:
                'Good morning, afternoon or evening. Says Hello when the '
                "player's clock is wrong",
            child: SettingsPills<WelcomeGreeting>(
              values: WelcomeGreeting.values,
              selected: s.welcomeGreeting,
              label: (v) => v.label,
              onSelect: (v) => s.welcomeGreeting = v,
            ),
          ),
          SettingsRow(
            title: 'Your car',
            subtitle: car != null
                ? 'Says the name: $carName'
                : (s.carName.isEmpty
                      ? 'Set your car in Car to hear its name'
                      : 'Says "your car": ${s.carName} has no recording yet'),
            child: SettingsPills<WelcomeCarLine>(
              values: WelcomeCarLine.values,
              selected: s.welcomeCarLine,
              label: (v) => switch (v) {
                WelcomeCarLine.welcome => 'Welcome to your $carName',
                WelcomeCarLine.welcomeBack => 'Welcome back to your $carName',
                WelcomeCarLine.none => 'None',
              },
              onSelect: (v) => s.welcomeCarLine = v,
            ),
          ),
          // ignore: prefer_const_constructors
          _Checks(),
          SettingsRow(
            title: 'Ending',
            child: SettingsPills<WelcomeEnding>(
              values: WelcomeEnding.values,
              selected: s.welcomeEnding,
              label: (v) => v.label,
              onSelect: (v) => s.welcomeEnding = v,
            ),
          ),
        ]),
        SettingsGroup('Expiry reminders · tap one to hear it', [
          SettingsSwitch(
            title: 'Spoken reminders',
            subtitle:
                'Says when a paper is about to expire, in the welcome. Set '
                'the dates in Service',
            value: s.spokenReminders,
            onChanged: (v) => s.spokenReminders = v,
          ),
          if (s.spokenReminders) ...[
            for (final p in papers)
              // ignore: prefer_const_constructors
              _PaperReminder(p),
            SettingsRow(
              title: 'How often',
              subtitle: s.reminderOften.help,
              child: SettingsPills<ReminderOften>(
                values: ReminderOften.values,
                selected: s.reminderOften,
                label: (v) => v.label,
                onSelect: (v) => s.reminderOften = v,
              ),
            ),
          ],
        ]),
      ],
    );
  }
}

/// The sentence as it would sound now, its length, and a button to hear it.
class _HearIt extends StatelessWidget {
  const _HearIt();

  Future<void> _play(BuildContext context) async {
    // The tap that pressed "Stop" has already stopped it (see main.dart).
    if (WelcomeVoice.justStopped) return;
    if (WelcomeVoice.speaking.value) return WelcomeVoice.stop();
    final r = await WelcomeVoice.play(preview: true);
    if (!context.mounted) return;
    final why = switch (r) {
      'busy' => 'Pause the music or radio to hear the welcome',
      'missing' => 'Download a voice first: see Voices, below',
      _ => null,
    };
    if (why != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(why)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final clips = WelcomeVoice.clipsNow();
    final text = WelcomeScript.text(clips);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          ValueListenableBuilder<bool>(
            valueListenable: WelcomeVoice.speaking,
            builder: (context, on, _) => FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: accent,
                padding: const EdgeInsets.all(16),
              ),
              icon: Icon(on ? Icons.stop_rounded : Icons.play_arrow_rounded),
              label: Text(
                on ? 'Stop' : 'Hear it',
                style: const TextStyle(fontSize: 17),
              ),
              onPressed: () => _play(context),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FutureBuilder<Duration>(
                  // Keyed by the clips so it is worked out again on a change.
                  key: ValueKey(clips.join(',')),
                  future: WelcomeVoice.length(),
                  builder: (context, snap) => Text(
                    snap.hasData && snap.data!.inSeconds > 0
                        ? 'About ${snap.data!.inSeconds} seconds'
                        : 'As it would sound now',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  text.isEmpty ? 'Only the chime' : text,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Before we set off": a quick start, then each check on or off.
class _Checks extends StatelessWidget {
  const _Checks();

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final on = s.welcomeChecks;
    String? preset;
    for (final e in WelcomeScript.presets.entries) {
      if (e.value.length == on.length && e.value.containsAll(on)) {
        preset = e.key;
      }
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Before we set off',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          Text(
            'Choose as many as you like, or start from a ready-made set',
            style: TextStyle(
              fontSize: 14,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final name in [...WelcomeScript.presets.keys, 'My own'])
                ChoiceChip(
                  label: Text(name, style: const TextStyle(fontSize: 16)),
                  selected: (preset ?? 'My own') == name,
                  selectedColor: accent,
                  onSelected: (_) {
                    final set = WelcomeScript.presets[name];
                    if (set != null) s.welcomeChecks = set;
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (final c in WelcomeScript.checks)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeThumbColor: Colors.white,
              activeTrackColor: accent,
              title: Text(c.label, style: const TextStyle(fontSize: 17)),
              value: on.contains(c.id),
              onChanged: (v) => s.welcomeChecks = {
                for (final id in on)
                  if (id != c.id) id,
                if (v) c.id,
              },
            ),
        ],
      ),
    );
  }
}

/// One paper: its date, when it is first spoken, a switch, and a tap to hear
/// its reminder as it would sound now (or the first one, when not due yet).
class _PaperReminder extends StatelessWidget {
  const _PaperReminder(this.paper);

  final Paper paper;

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final date = s.paperDate(paper);
    final left = s.paperDaysLeft(paper);
    final on = s.paperSpoken(paper);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final String detail;
    if (date == null || left == null) {
      detail = 'No date yet: set it in Service';
    } else {
      final when = left < 0
          ? 'passed ${-left} ${left == -1 ? 'day' : 'days'} ago'
          : left == 0
          ? 'today'
          : 'in $left ${left == 1 ? 'day' : 'days'}';
      detail =
          'Expires ${DateFormat('d MMM y').format(date)} · $when\n'
          '${SpokenReminders.when(left, s.reminderOften)}';
    }
    final clip = left == null
        ? null
        : SpokenReminders.clipFor(paper, left) ??
              SpokenReminders.clipFor(paper, SpokenReminders.window);
    return InkWell(
      onTap: clip == null
          ? null
          : () {
              if (WelcomeVoice.justStopped) return;
              WelcomeVoice.speak([clip]);
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(
              clip == null ? paper.icon : Icons.play_arrow_rounded,
              color: clip == null ? muted : accent,
              size: 28,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    paper.label,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(detail, style: TextStyle(fontSize: 14, color: muted)),
                ],
              ),
            ),
            Switch(
              activeThumbColor: Colors.white,
              activeTrackColor: accent,
              value: on,
              onChanged: (v) => s.setPaperSpoken(paper, v),
            ),
          ],
        ),
      ),
    );
  }
}

/// The voices: which one speaks, and which are on this player. Each is a
/// download of its own (about 4 MB) that works offline once it is here.
class _Voices extends StatelessWidget {
  const _Voices();

  static String _mb(int bytes) => '${(bytes / 1e6).toStringAsFixed(1)} MB';

  Future<void> _remove(BuildContext context, WelcomeSpeaker v) async {
    final s = AppSettings.instance;
    final last = VoicePack.onPlayer.length == 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove the ${v.label.toLowerCase()}\'s voice?'),
        content: Text(
          last && (s.welcomeVoice || s.spokenReminders)
              ? 'The welcome and the reminders stay silent until you download '
                    'a voice again.'
              : 'You can download it again at any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok == true) await VoicePack.remove(v);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return ListenableBuilder(
      listenable: Listenable.merge([
        VoicePack.progress,
        VoicePack.downloading,
        VoicePack.note,
      ]),
      builder: (context, _) {
        final note = VoicePack.note.value;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Voices',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              Text(
                note ??
                    'Downloaded once, then they work without internet. '
                        'Keep one or both',
                style: TextStyle(fontSize: 14, color: muted),
              ),
              const SizedBox(height: 8),
              for (final v in WelcomeSpeaker.values)
                _voice(context, v, s.welcomeSpeaker == v, muted),
              if (VoicePack.onPlayer.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Check for newer recordings'),
                    onPressed: VoicePack.busy ? null : VoicePack.check,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _voice(
    BuildContext context,
    WelcomeSpeaker v,
    bool inUse,
    Color muted,
  ) {
    final s = AppSettings.instance;
    final here = VoicePack.installed(v) != null;
    final loading = VoicePack.downloading.value == v;
    final p = VoicePack.progress.value;
    final size = VoicePack.size(v);
    final String detail;
    if (loading) {
      detail = p == null ? 'Downloading…' : 'Downloading ${(p * 100).round()}%';
    } else if (here) {
      detail = [
        if (inUse) 'In use',
        'On this player',
        if (size != null) _mb(size),
      ].join(' · ');
    } else {
      detail = inUse
          ? 'Chosen, not downloaded yet · about 4 MB'
          : 'Not downloaded · about 4 MB';
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                inUse
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                color: inUse ? accent : muted,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      v.label,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(detail, style: TextStyle(fontSize: 14, color: muted)),
                  ],
                ),
              ),
              if (!here && !loading)
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: accent),
                  icon: const Icon(Icons.download_rounded),
                  label: const Text('Download'),
                  onPressed: () async {
                    // Speaks with it when the chosen voice isn't here.
                    if (await VoicePack.download(v) &&
                        VoicePack.installed(s.welcomeSpeaker) == null) {
                      s.welcomeSpeaker = v;
                    }
                  },
                ),
              if (here && !inUse)
                OutlinedButton(
                  onPressed: () => s.welcomeSpeaker = v,
                  child: const Text('Use'),
                ),
              if (here) ...[
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Remove from this player',
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: loading ? null : () => _remove(context, v),
                ),
              ],
            ],
          ),
          if (loading) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(value: p, color: accent),
          ],
        ],
      ),
    );
  }
}
