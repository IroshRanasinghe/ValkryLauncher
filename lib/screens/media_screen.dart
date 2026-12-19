import 'package:flutter/material.dart';

import '../services/native_bridge.dart';
import '../widgets/sound_bars.dart';
import '../services/radio_service.dart';
import '../widgets/dash_card.dart';
import '../widgets/home_cards.dart';
import '../widgets/station_logo.dart';
import 'equalizer_panel.dart';
import 'music_tab.dart';
import 'radio_tab.dart';

enum MediaTab {
  music('Music files', Icons.library_music_outlined),
  radio('Internet radio', Icons.radio_outlined),
  eq('Equaliser', Icons.equalizer_rounded);

  const MediaTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// The launcher's own media centre: music files (USB / SD / phone storage),
/// internet radio and the equaliser.
class MediaScreen extends StatefulWidget {
  const MediaScreen({super.key, this.tab = MediaTab.music});

  final MediaTab tab;

  @override
  State<MediaScreen> createState() => _MediaScreenState();
}

class _MediaScreenState extends State<MediaScreen> {
  late MediaTab _tab = widget.tab;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    // A portrait head unit is too narrow for the title, the chips and the
    // close button on one line, so the chips get a line of their own.
    final portrait = MediaQuery.orientationOf(context) == Orientation.portrait;
    final chips = [
      for (final tab in MediaTab.values)
        ChoiceChip(
          showCheckmark: false,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          selectedColor: accent,
          avatar: Icon(tab.icon, color: tab == _tab ? Colors.white : null),
          label: Text(
            tab.label,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: tab == _tab ? Colors.white : null,
            ),
          ),
          selected: tab == _tab,
          onSelected: (_) => setState(() => _tab = tab),
        ),
    ];
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  // The title repeats the selected chip, so if space runs
                  // short it is the part that gives way.
                  Expanded(
                    child: Text(
                      _tab.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (!portrait)
                    for (final chip in chips) ...[
                      const SizedBox(width: 10),
                      chip,
                    ],
                  const SizedBox(width: 16),
                  IconButton.filledTonal(
                    iconSize: 30,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              if (portrait) ...[
                const SizedBox(height: 12),
                Wrap(spacing: 10, runSpacing: 10, children: chips),
              ],
              const SizedBox(height: 14),
              Expanded(
                child: switch (_tab) {
                  MediaTab.music => const MusicTab(),
                  MediaTab.radio => const RadioTab(),
                  MediaTab.eq => const SingleChildScrollView(
                    child: EqualizerPanel(),
                  ),
                },
              ),
              // Typing a station's name leaves little room on a low screen.
              if (_tab != MediaTab.eq &&
                  !(_tab == MediaTab.radio &&
                      MediaQuery.viewInsetsOf(context).bottom > 0)) ...[
                const SizedBox(height: 12),
                const _NowPlayingBar(),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Song and controls of whatever is playing (any app).
class _NowPlayingBar extends StatelessWidget {
  const _NowPlayingBar();

  @override
  Widget build(BuildContext context) => StreamBuilder<NowPlaying>(
    stream: NativeBridge.nowPlaying,
    builder: (context, snap) {
      final np = snap.data;
      if (np == null || !np.active) return const SizedBox.shrink();
      final logo =
          RadioService.logoFor(np.title) ??
          (np.artist == RadioService.artist ? '' : null); // its initials
      return DashCard(
        padding: 12,
        child: Row(
          children: [
            if (logo != null) ...[
              StationLogo(np.title, logo, size: 48),
              const SizedBox(width: 12),
            ],
            const SoundBars.small(),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    np.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(np.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (np.duration > Duration.zero) MediaProgress(np: np),
                ],
              ),
            ),
            IconButton(
              iconSize: 34,
              icon: const Icon(Icons.skip_previous_rounded),
              onPressed: () => NativeBridge.mediaCommand('previous'),
            ),
            IconButton.filled(
              iconSize: 38,
              icon: Icon(
                np.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              ),
              onPressed: () =>
                  NativeBridge.mediaCommand(np.playing ? 'pause' : 'play'),
            ),
            IconButton(
              iconSize: 34,
              icon: const Icon(Icons.skip_next_rounded),
              onPressed: () => NativeBridge.mediaCommand('next'),
            ),
          ],
        ),
      );
    },
  );
}
