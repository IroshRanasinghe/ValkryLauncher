import 'dart:async';

import 'package:flutter/material.dart';

import '../services/extra_bridge.dart';
import '../services/settings.dart';
import '../services/units.dart';
import '../widgets/dash_card.dart';
import '../widgets/sound_bars.dart';

/// Equaliser bands, presets, bass boost, loudness and speed volume.
class EqualizerPanel extends StatefulWidget {
  const EqualizerPanel({super.key});

  @override
  State<EqualizerPanel> createState() => _EqualizerPanelState();
}

class _EqualizerPanelState extends State<EqualizerPanel> {
  Map<String, dynamic>? _info;
  bool _enabled = false;
  List<int> _levels = [];
  int _bass = 0, _loud = 0;
  Timer? _save;

  @override
  void initState() {
    super.initState();
    Extra.eqInfo().then((i) {
      if (!mounted) return;
      setState(() {
        _info = i;
        _enabled = i['enabled'] == true;
        _levels = ((i['levels'] as List?) ?? []).cast<int>();
        _bass = i['bass'] as int? ?? 0;
        _loud = i['loud'] as int? ?? 0;
      });
    });
  }

  @override
  void dispose() {
    _save?.cancel();
    _apply();
    super.dispose();
  }

  void _apply() =>
      Extra.eqSet(enabled: _enabled, levels: _levels, bass: _bass, loud: _loud);

  /// Sends changes shortly after the finger stops moving.
  void _changed() {
    setState(() {});
    _save?.cancel();
    _save = Timer(const Duration(milliseconds: 150), _apply);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final info = _info;
    final s = AppSettings.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const DashCard(padding: 20, child: SoundBars()),
        const SizedBox(height: 16),
        DashCard(
          padding: 20,
          child: info == null
              ? const SizedBox(
                  height: 120,
                  child: Center(child: CircularProgressIndicator()),
                )
              : info['available'] != true
              ? Text(
                  'This head unit does not offer an equaliser to apps. Use the '
                  'sound settings of the head unit instead.',
                  style: t.titleMedium,
                )
              : _eq(context, info),
        ),
        const SizedBox(height: 16),
        ListenableBuilder(
          listenable: s,
          builder: (context, _) => DashCard(
            padding: 20,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Volume rises with speed',
                  style: t.titleLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  'Turns the music up a step at a time above ${Units.speed(40)} to '
                  'beat road and wind noise, and back down as you slow.',
                  style: t.bodyMedium,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  children: [
                    for (final (v, label) in const [
                      (0, 'Off'),
                      (1, 'Gentle'),
                      (2, 'Normal'),
                      (3, 'Strong'),
                    ])
                      ChoiceChip(
                        showCheckmark: false,
                        shape: const StadiumBorder(),
                        selectedColor: accent,
                        label: Text(
                          label,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: s.speedVolume == v ? Colors.white : null,
                          ),
                        ),
                        selected: s.speedVolume == v,
                        onSelected: (_) => s.speedVolume = v,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _eq(BuildContext context, Map<String, dynamic> info) {
    final t = Theme.of(context).textTheme;
    final min = (info['min'] as int).toDouble();
    final max = (info['max'] as int).toDouble();
    final freqs = (info['freqs'] as List).cast<int>();
    final presets = (info['presets'] as List).cast<String>();
    String hz(int f) => f >= 1000
        ? '${(f / 1000).toStringAsFixed(f % 1000 == 0 ? 0 : 1)}k'
        : '$f';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Equaliser',
                style: t.titleLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            Switch(
              activeTrackColor: accent,
              value: _enabled,
              onChanged: (v) {
                _enabled = v;
                _changed();
              },
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(
              label: const Text('Flat'),
              onPressed: () {
                _levels = List.filled(freqs.length, 0);
                _enabled = true;
                _changed();
              },
            ),
            for (var i = 0; i < presets.length; i++)
              ActionChip(
                label: Text(presets[i]),
                onPressed: () async {
                  final l = await Extra.eqPreset(i);
                  if (l.isEmpty) return;
                  _levels = l;
                  _enabled = true;
                  _changed();
                },
              ),
          ],
        ),
        const SizedBox(height: 16),
        Opacity(
          opacity: _enabled ? 1 : 0.4,
          child: SizedBox(
            height: 230,
            child: Row(
              children: [
                for (var i = 0; i < freqs.length; i++)
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          '${(_levels[i] / 100).round()} dB',
                          style: const TextStyle(fontSize: 13),
                        ),
                        Expanded(
                          child: RotatedBox(
                            quarterTurns: 3,
                            child: Slider(
                              activeColor: accent,
                              min: min,
                              max: max,
                              value: _levels[i].toDouble().clamp(min, max),
                              onChanged: _enabled
                                  ? (v) {
                                      _levels[i] = v.round();
                                      _changed();
                                    }
                                  : null,
                            ),
                          ),
                        ),
                        Text(
                          '${hz(freqs[i])}Hz',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(width: 24),
                SizedBox(
                  width: 300,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (info['bassAvailable'] == true) ...[
                        Text('Bass boost', style: t.titleMedium),
                        Slider(
                          activeColor: accent,
                          max: 1000,
                          value: _bass.toDouble(),
                          onChanged: _enabled
                              ? (v) {
                                  _bass = v.round();
                                  _changed();
                                }
                              : null,
                        ),
                      ],
                      Text('Loudness', style: t.titleMedium),
                      Slider(
                        activeColor: accent,
                        max: 1500,
                        value: _loud.toDouble(),
                        onChanged: _enabled
                            ? (v) {
                                _loud = v.round();
                                _changed();
                              }
                            : null,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Works with the built-in player and with apps that share their sound '
          'with equalisers (most music apps).',
          style: t.bodySmall,
        ),
      ],
    );
  }
}
