import 'dart:async';

import 'package:flutter/material.dart';

import '../services/extra_bridge.dart';
import '../services/playlists.dart';
import '../services/settings.dart';
import '../widgets/dash_card.dart';

enum _Kind { all, most, playlist, folder }

/// Music files: folders, playlists, most played and search.
class MusicTab extends StatefulWidget {
  const MusicTab({super.key});

  @override
  State<MusicTab> createState() => _MusicTabState();
}

class _MusicTabState extends State<MusicTab> {
  List<Track>? _tracks;
  Map<String, int> _counts = {};
  bool _permission = true;
  String _query = '';
  (_Kind, String) _view = (_Kind.all, '');
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    _load(ask: false);
    _refresh = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _loadCounts(),
    );
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  Future<void> _loadCounts() async {
    final c = await Extra.playCounts();
    if (mounted) setState(() => _counts = c);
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
    await _loadCounts();
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Asks for a playlist name and runs [save]; null when cancelled or taken.
  Future<String?> _name(
    String title,
    String value,
    bool Function(String) save,
  ) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(title, value),
    );
    if (name == null || name.isEmpty || name == value || !mounted) return null;
    if (save(name)) return name;
    _say('There is already a playlist "$name"');
    return null;
  }

  Future<void> _newPlaylist() async {
    final name = await _name('New playlist', '', Playlists.create);
    if (name != null) setState(() => _view = (_Kind.playlist, name));
  }

  Future<void> _addTo(List<Track> songs) async {
    const create = '\u0000new';
    var name = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(
          songs.length == 1
              ? 'Add "${songs.first.title}" to'
              : 'Add ${songs.length} songs to',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        children: [
          for (final p in Playlists.all)
            ListTile(
              leading: Icon(Icons.queue_music_rounded, color: accent),
              title: Text(p.name, style: const TextStyle(fontSize: 18)),
              trailing: Text('${p.songs.length}'),
              onTap: () => Navigator.pop(c, p.name),
            ),
          ListTile(
            leading: const Icon(Icons.add_rounded),
            title: const Text('New playlist', style: TextStyle(fontSize: 18)),
            onTap: () => Navigator.pop(c, create),
          ),
        ],
      ),
    );
    if (name == create && mounted) {
      name = await _name('New playlist', '', Playlists.create);
    }
    if (name == null || !mounted) return;
    final n = Playlists.add(name, songs);
    _say(
      n == 0
          ? 'Already in $name'
          : 'Added ${n == 1 ? '1 song' : '$n songs'} to $name',
    );
  }

  Future<void> _deletePlaylist(String name) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Delete "$name"?'),
        content: const Text('The songs themselves stay on the drive.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    Playlists.delete(name);
    setState(() => _view = (_Kind.all, ''));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppSettings.instance, // playlists
    builder: (context, _) => _content(context),
  );

  Widget _content(BuildContext context) {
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
    final (kind, name) = _view;
    final top = mostPlayed(tracks, _counts);
    final playlist = kind == _Kind.playlist ? Playlists.find(name) : null;
    final list = switch (kind) {
      _Kind.all => tracks,
      _Kind.most => top,
      _Kind.playlist => playlist?.tracks(tracks) ?? const <Track>[],
      _Kind.folder => [
        for (final tr in tracks)
          if (tr.folder == name) tr,
      ],
    };
    final missing = (playlist?.songs.length ?? list.length) - list.length;
    final q = _query.toLowerCase();
    final shown = q.isEmpty
        ? list
        : [
            for (final tr in list)
              if (tr.title.toLowerCase().contains(q) ||
                  tr.artist.toLowerCase().contains(q) ||
                  tr.album.toLowerCase().contains(q))
                tr,
          ];

    void play(List<Track> songs, int i) =>
        Extra.playQueue([for (final x in songs) x.playItem], i);

    Widget tile(_Kind k, String id, String label, IconData icon, int n) =>
        ListTile(
          selected: _view == (k, id),
          selectedTileColor: accent.withValues(alpha: 0.18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          leading: Icon(icon),
          title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: Text('$n'),
          onTap: () => setState(() => _view = (k, id)),
        );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 260,
          child: DashCard(
            padding: 8,
            child: Material(
              type: MaterialType.transparency,
              child: ListView(
                children: [
                  tile(
                    _Kind.all,
                    '',
                    'All songs',
                    Icons.library_music_rounded,
                    tracks.length,
                  ),
                  tile(
                    _Kind.most,
                    '',
                    'Most played',
                    Icons.trending_up_rounded,
                    top.length,
                  ),
                  for (final p in Playlists.all)
                    tile(
                      _Kind.playlist,
                      p.name,
                      p.name,
                      Icons.queue_music_rounded,
                      p.songs.length,
                    ),
                  ListTile(
                    leading: Icon(Icons.add_rounded, color: accent),
                    title: const Text('New playlist'),
                    onTap: _newPlaylist,
                  ),
                  const Divider(),
                  for (final e in folders.entries)
                    tile(
                      _Kind.folder,
                      e.key,
                      e.key.isEmpty ? 'Other' : e.key,
                      Icons.folder_outlined,
                      e.value,
                    ),
                ],
              ),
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
                  PopupMenuButton<VoidCallback>(
                    iconSize: 30,
                    onSelected: (f) => f(),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        enabled: shown.isNotEmpty,
                        value: () => _addTo(shown),
                        child: const Text('Add all shown to a playlist'),
                      ),
                      if (playlist != null) ...[
                        PopupMenuItem(
                          value: () async {
                            final n = await _name(
                              'Rename playlist',
                              name,
                              (to) => Playlists.rename(name, to),
                            );
                            if (n != null) {
                              setState(() => _view = (_Kind.playlist, n));
                            }
                          },
                          child: const Text('Rename playlist'),
                        ),
                        PopupMenuItem(
                          value: () => _deletePlaylist(name),
                          child: const Text('Delete playlist'),
                        ),
                      ],
                      if (kind == _Kind.most)
                        PopupMenuItem(
                          value: () async {
                            await Extra.clearPlayCounts();
                            await _loadCounts();
                          },
                          child: const Text('Start counting again'),
                        ),
                    ],
                  ),
                ],
              ),
              if (missing > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '${missing == 1 ? '1 song isn\'t' : '$missing songs aren\'t'} '
                    'here now. Plug in the drive they are on.',
                    style: TextStyle(color: muted),
                  ),
                ),
              const SizedBox(height: 10),
              Expanded(
                child: shown.isEmpty
                    ? Center(
                        child: Text(
                          q.isNotEmpty
                              ? 'Nothing found'
                              : kind == _Kind.most
                              ? 'Songs you play here show up in this list'
                              : kind == _Kind.playlist && missing == 0
                              ? 'Empty so far. Add songs with the menu next '
                                    'to each one.'
                              : '',
                          style: t.titleMedium?.copyWith(color: muted),
                        ),
                      )
                    : ListView.builder(
                        itemCount: shown.length,
                        itemBuilder: (context, i) =>
                            _song(shown[i], playlist, () => play(shown, i)),
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _song(Track tr, Playlist? playlist, VoidCallback onTap) {
    final n = _counts[tr.key] ?? 0;
    return ListTile(
      leading: Icon(
        tr.removable ? Icons.usb_rounded : Icons.music_note_rounded,
        color: accent,
      ),
      title: Text(tr.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          tr.artist,
          tr.album,
          if (_view.$1 == _Kind.most) '$n ${n == 1 ? 'play' : 'plays'}',
        ].where((s) => s.isNotEmpty).join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_fmt(tr.duration)),
          PopupMenuButton<VoidCallback>(
            onSelected: (f) => f(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: () => _addTo([tr]),
                child: const Text('Add to a playlist'),
              ),
              if (playlist != null)
                PopupMenuItem(
                  value: () => Playlists.remove(playlist.name, tr),
                  child: const Text('Remove from this playlist'),
                ),
            ],
          ),
        ],
      ),
      onTap: onTap,
    );
  }

  static String _fmt(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
}

class _NameDialog extends StatefulWidget {
  const _NameDialog(this.title, this.value);

  final String title, value;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _c = TextEditingController(text: widget.value);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: SizedBox(
      width: 420,
      child: TextField(
        controller: _c,
        autofocus: true,
        maxLength: 40,
        textCapitalization: TextCapitalization.sentences,
        style: const TextStyle(fontSize: 20),
        decoration: const InputDecoration(hintText: 'Name'),
        onSubmitted: (v) => Navigator.pop(context, v.trim()),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _c.text.trim()),
        child: const Text('Save'),
      ),
    ],
  );
}
