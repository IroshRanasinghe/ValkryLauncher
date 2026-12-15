import 'package:flutter/material.dart';

import '../services/extra_bridge.dart';
import '../services/native_bridge.dart';
import '../widgets/dash_card.dart';
import '../widgets/home_cards.dart';
import 'equalizer_panel.dart';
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
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    _tab.label,
                    style: t.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  for (final tab in MediaTab.values)
                    Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: ChoiceChip(
                        showCheckmark: false,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 8,
                        ),
                        selectedColor: accent,
                        avatar: Icon(
                          tab.icon,
                          color: tab == _tab ? Colors.white : null,
                        ),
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
                    ),
                  const SizedBox(width: 16),
                  IconButton.filledTonal(
                    iconSize: 30,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Expanded(
                child: switch (_tab) {
                  MediaTab.music => const _MusicTab(),
                  MediaTab.radio => const RadioTab(),
                  MediaTab.eq => const SingleChildScrollView(
                    child: EqualizerPanel(),
                  ),
                },
              ),
              if (_tab != MediaTab.eq) ...[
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
      return DashCard(
        padding: 12,
        child: Row(
          children: [
            Icon(Icons.graphic_eq_rounded, color: accent, size: 30),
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

class _MusicTab extends StatefulWidget {
  const _MusicTab();

  @override
  State<_MusicTab> createState() => _MusicTabState();
}

class _MusicTabState extends State<_MusicTab> {
  List<Track>? _tracks;
  bool _permission = true;
  String _query = '';
  String? _folder; // null = all songs

  @override
  void initState() {
    super.initState();
    _load(ask: false);
  }

  Future<void> _load({required bool ask}) async {
    final ok = ask
        ? await Extra.musicPermission()
        : await Extra.hasMusicPermission();
    if (!ok) {
      if (mounted) setState(() => _permission = false);
      return;
    }
    final t = await Extra.musicLibrary();
    if (mounted) {
      setState(() {
        _permission = true;
        _tracks = t;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    if (!_permission) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.folder_open_rounded, size: 64, color: accent),
            const SizedBox(height: 12),
            Text(
              'Play music from USB, SD card or storage',
              style: t.titleLarge,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.lock_open_rounded),
              label: const Text('Allow access to music files'),
              onPressed: () => _load(ask: true),
            ),
          ],
        ),
      );
    }
    final tracks = _tracks;
    if (tracks == null) return const Center(child: CircularProgressIndicator());
    if (tracks.isEmpty) {
      return Center(
        child: Text(
          'No music files found.\nPlug in a USB drive or SD card with songs.',
          textAlign: TextAlign.center,
          style: t.titleLarge?.copyWith(color: muted),
        ),
      );
    }
    final folders = <String, int>{};
    for (final tr in tracks) {
      folders[tr.folder] = (folders[tr.folder] ?? 0) + 1;
    }
    final q = _query.toLowerCase();
    final shown = tracks.where((tr) {
      if (_folder != null && tr.folder != _folder) return false;
      if (q.isEmpty) return true;
      return tr.title.toLowerCase().contains(q) ||
          tr.artist.toLowerCase().contains(q) ||
          tr.album.toLowerCase().contains(q);
    }).toList();

    void play(List<Track> list, int i) => Extra.playQueue([
      for (final x in list) PlayItem(x.title, x.artist, x.uri),
    ], i);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 260,
          child: DashCard(
            padding: 8,
            child: ListView(
              children: [
                _folderTile(
                  'All songs',
                  tracks.length,
                  _folder == null,
                  () => setState(() => _folder = null),
                ),
                for (final e in folders.entries)
                  _folderTile(
                    e.key.isEmpty ? 'Other' : e.key,
                    e.value,
                    _folder == e.key,
                    () => setState(() => _folder = e.key),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      style: const TextStyle(fontSize: 18),
                      decoration: InputDecoration(
                        hintText: 'Search songs, artists, albums',
                        prefixIcon: const Icon(Icons.search_rounded),
                        filled: true,
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(30),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    icon: const Icon(Icons.shuffle_rounded),
                    label: const Text('Shuffle'),
                    onPressed: shown.isEmpty
                        ? null
                        : () => play([...shown]..shuffle(), 0),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ListView.builder(
                  itemCount: shown.length,
                  itemBuilder: (context, i) {
                    final tr = shown[i];
                    return ListTile(
                      leading: Icon(
                        tr.removable
                            ? Icons.usb_rounded
                            : Icons.music_note_rounded,
                        color: accent,
                      ),
                      title: Text(
                        tr.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        [
                          tr.artist,
                          tr.album,
                        ].where((s) => s.isNotEmpty).join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Text(_fmt(tr.duration)),
                      onTap: () => play(shown, i),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _folderTile(String name, int n, bool selected, VoidCallback onTap) =>
      ListTile(
        selected: selected,
        selectedTileColor: accent.withValues(alpha: 0.18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        leading: Icon(selected ? Icons.folder_rounded : Icons.folder_outlined),
        title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: Text('$n'),
        onTap: onTap,
      );

  static String _fmt(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
}
