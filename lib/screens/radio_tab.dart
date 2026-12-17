import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/native_bridge.dart';
import '../services/radio_service.dart';
import '../services/settings.dart';
import '../widgets/dash_card.dart';
import '../widgets/station_logo.dart';

/// Internet radio: favourites or the station directory, as pages of big tiles
/// so nothing needs scrolling on the road.
class RadioTab extends StatefulWidget {
  const RadioTab({super.key});

  @override
  State<RadioTab> createState() => _RadioTabState();
}

class _RadioTabState extends State<RadioTab> {
  final _search = TextEditingController();
  String _country = 'LK';
  List<Station>? _results;
  String? _error;
  bool _loading = false;
  late bool _showFavourites = RadioService.favourites.isNotEmpty;

  /// Counts the searches: a slow answer to an older one is dropped.
  int _asked = 0;

  static const _countries = {
    'LK': 'Sri Lanka',
    'IN': 'India',
    'GB': 'UK',
    'US': 'USA',
    'AU': 'Australia',
    '': 'Everywhere',
  };

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final ask = ++_asked;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await RadioService.search(
        name: _search.text.trim(),
        country: _country,
      );
      if (mounted && ask == _asked) setState(() => _results = r);
    } catch (e) {
      if (mounted && ask == _asked) {
        setState(
          () => _error =
              'Could not load stations. Check the internet connection.',
        );
      }
    } finally {
      if (mounted && ask == _asked) setState(() => _loading = false);
    }
  }

  void _find() {
    setState(() => _showFavourites = false);
    _run();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppSettings.instance, // favourites
    builder: (context, _) => Column(
      children: [
        Row(
          children: [
            _Pill(
              icon: Icons.star_rounded,
              label: 'Favourites',
              selected: _showFavourites,
              onTap: () => setState(() => _showFavourites = true),
            ),
            const SizedBox(width: 10),
            MenuAnchor(
              menuChildren: [
                for (final e in _countries.entries)
                  MenuItemButton(
                    style: MenuItemButton.styleFrom(
                      minimumSize: const Size(200, 52),
                      textStyle: const TextStyle(fontSize: 18),
                    ),
                    onPressed: () {
                      _country = e.key;
                      _find();
                    },
                    child: Text(e.value),
                  ),
              ],
              builder: (context, menu, _) => _Pill(
                label: _countries[_country]!,
                trailing: Icons.arrow_drop_down_rounded,
                selected: !_showFavourites,
                onTap: () {
                  if (_showFavourites) {
                    setState(() => _showFavourites = false);
                  } else {
                    menu.isOpen ? menu.close() : menu.open();
                  }
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _search,
                style: const TextStyle(fontSize: 18),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search stations',
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(30),
                    borderSide: BorderSide.none,
                  ),
                ),
                onSubmitted: (_) => _find(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(child: _content()),
      ],
    ),
  );

  Widget _content() {
    if (_showFavourites) {
      final favs = RadioService.favourites;
      return favs.isEmpty
          ? const _Message(
              'Tap the star on a station to keep it here. Next / previous on '
              'the steering wheel step through your favourites.',
            )
          : _StationPages(favs, key: const ValueKey('favourites'));
    }
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return _Message(_error!);
    final found = _results ?? const <Station>[];
    return found.isEmpty
        ? const _Message('No stations found')
        // New results start at the first page.
        : _StationPages(found, key: ObjectKey(found));
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleMedium,
      ),
    ),
  );
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.trailing,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon, trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = selected ? Colors.white : scheme.onSurface;
    return Material(
      color: selected ? accent : Colors.transparent,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? accent : scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, color: selected ? Colors.white : accent),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: ink,
                ),
              ),
              if (trailing != null) Icon(trailing, color: ink),
            ],
          ),
        ),
      ),
    );
  }
}

/// Stations as pages of tiles, as many on each as fit.
class _StationPages extends StatefulWidget {
  const _StationPages(this.stations, {super.key});

  final List<Station> stations;

  @override
  State<_StationPages> createState() => _StationPagesState();
}

class _StationPagesState extends State<_StationPages> {
  static const _gap = 10.0, _arrow = 48.0;

  PageController _pages = PageController();
  int _page = 0;
  int _perPage = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  /// Another number of tiles fits (the keyboard, the now-playing bar): stay
  /// at the stations that were showing.
  void _fit(int perPage) {
    if (perPage == _perPage) return;
    final old = _pages;
    _page = _page * _perPage ~/ perPage;
    _perPage = perPage;
    _pages = PageController(initialPage: _page);
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void _turn(int by) => _pages.animateToPage(
    _page + by,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOut,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final footer = box.maxHeight > 110;
      final w = box.maxWidth - 2 * (_arrow + _gap);
      final h = box.maxHeight - (footer ? 24 : 0);
      final columns = math.max(1, (w + _gap) ~/ (160 + _gap));
      final rows = math.max(1, (h + _gap) ~/ (90 + _gap));
      _fit(columns * rows);
      final all = widget.stations;
      final count = (all.length / _perPage).ceil();
      // The last page goes when its only favourite does.
      final page = math.min(_page, count - 1);
      return Column(
        children: [
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Arrow(
                  Icons.chevron_left_rounded,
                  'Previous page',
                  page > 0 ? () => _turn(-1) : null,
                ),
                const SizedBox(width: _gap),
                Expanded(
                  child: StreamBuilder<NowPlaying>(
                    stream: NativeBridge.nowPlaying,
                    builder: (context, snap) => PageView.builder(
                      key: ValueKey(_perPage),
                      controller: _pages,
                      itemCount: count,
                      onPageChanged: (p) => setState(() => _page = p),
                      itemBuilder: (context, p) =>
                          _grid(p, columns, rows, snap.data),
                    ),
                  ),
                ),
                const SizedBox(width: _gap),
                _Arrow(
                  Icons.chevron_right_rounded,
                  'Next page',
                  page < count - 1 ? () => _turn(1) : null,
                ),
              ],
            ),
          ),
          if (footer) SizedBox(height: 24, child: _footer(page, count)),
        ],
      );
    },
  );

  Widget _grid(int page, int columns, int rows, NowPlaying? np) {
    final all = widget.stations;
    return Column(
      children: [
        for (var r = 0; r < rows; r++) ...[
          if (r > 0) const SizedBox(height: _gap),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var c = 0; c < columns; c++) ...[
                  if (c > 0) const SizedBox(width: _gap),
                  Expanded(
                    child: switch (page * _perPage + r * columns + c) {
                      final i when i < all.length => _StationTile(
                        all[i],
                        playing: RadioService.isCurrent(all[i], np),
                      ),
                      _ => const SizedBox.shrink(),
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _footer(int page, int count) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      children: [
        Expanded(
          child: Text(
            'Uses mobile data or Wi-Fi',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: muted),
          ),
        ),
        if (count > 12)
          Text('${page + 1} / $count')
        else if (count > 1)
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == page ? 22 : 8,
              height: 8,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                color: i == page ? accent : muted.withValues(alpha: 0.35),
              ),
            ),
        Expanded(
          child: Text(
            'Stations from radio-browser.info',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: TextStyle(fontSize: 12, color: muted),
          ),
        ),
      ],
    );
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow(this.icon, this.tooltip, this.onTap);

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: ink.withValues(alpha: onTap == null ? 0.02 : 0.07),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: _StationPagesState._arrow,
            child: Icon(
              icon,
              size: 38,
              color: ink.withValues(alpha: onTap == null ? 0.25 : 1),
            ),
          ),
        ),
      ),
    );
  }
}

class _StationTile extends StatelessWidget {
  const _StationTile(this.station, {required this.playing});

  final Station station;
  final bool playing;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    final fav = RadioService.isFavourite(station);
    return Material(
      color: playing
          ? accent.withValues(alpha: 0.18)
          : ink.withValues(alpha: 0.055),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: playing ? accent : ink.withValues(alpha: 0.08),
          width: playing ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => RadioService.play(station),
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      StationLogo(
                        station.name,
                        station.favicon,
                        size: (box.maxHeight * 0.46).clamp(0, 96),
                      ),
                      SizedBox(height: box.maxHeight * 0.05),
                      Flexible(
                        child: Text(
                          station.name,
                          maxLines: box.maxHeight < 110 ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 16,
                            height: 1.2,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (playing)
                Positioned(
                  left: 10,
                  top: 10,
                  child: Icon(
                    Icons.graphic_eq_rounded,
                    color: accent,
                    semanticLabel: 'Playing now',
                  ),
                ),
              Positioned(
                right: 0,
                top: 0,
                child: IconButton(
                  iconSize: 28,
                  tooltip: fav ? 'Remove from favourites' : 'Add to favourites',
                  icon: Icon(
                    fav ? Icons.star_rounded : Icons.star_outline_rounded,
                  ),
                  color: fav ? accent : null,
                  onPressed: () => RadioService.toggleFavourite(station),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
