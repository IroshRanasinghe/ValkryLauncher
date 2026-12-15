import 'package:flutter/material.dart';

import '../services/radio_service.dart';
import '../services/settings.dart';
import '../widgets/dash_card.dart';

/// Internet radio: favourites, then search the station directory.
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
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await RadioService.search(
        name: _search.text.trim(),
        country: _country,
      );
      if (mounted) setState(() => _results = r);
    } catch (e) {
      if (mounted) {
        setState(
          () => _error =
              'Could not load stations. Check the internet connection.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) {
        final favs = RadioService.favourites;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 330,
              child: DashCard(
                padding: 10,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(8, 4, 8, 8),
                      child: CardLabel('Favourites'),
                    ),
                    Expanded(
                      child: favs.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.all(8),
                              child: Text(
                                'Tap the star next to a station to keep it here. '
                                'Next / previous on the steering wheel step '
                                'through your favourites.',
                              ),
                            )
                          : ListView(
                              children: [for (final s in favs) _tile(s)],
                            ),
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
                          controller: _search,
                          style: const TextStyle(fontSize: 18),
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
                          onSubmitted: (_) => _run(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      DropdownButton<String>(
                        value: _country,
                        borderRadius: BorderRadius.circular(16),
                        items: [
                          for (final e in _countries.entries)
                            DropdownMenuItem(
                              value: e.key,
                              child: Text(e.value),
                            ),
                        ],
                        onChanged: (v) {
                          setState(() => _country = v ?? '');
                          _run();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: _loading
                        ? const Center(child: CircularProgressIndicator())
                        : _error != null
                        ? Center(child: Text(_error!, style: t.titleMedium))
                        : (_results ?? []).isEmpty
                        ? Center(
                            child: Text(
                              'No stations found',
                              style: t.titleMedium,
                            ),
                          )
                        : ListView(
                            children: [for (final s in _results!) _tile(s)],
                          ),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Stations from radio-browser.info. Uses mobile data or Wi-Fi.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _tile(Station s) {
    final fav = RadioService.isFavourite(s);
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 44,
          height: 44,
          child: s.favicon.startsWith('http')
              ? Image.network(
                  s.favicon,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _placeholder(),
                )
              : _placeholder(),
        ),
      ),
      title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          s.country,
          s.tags.split(',').take(3).join(', '),
        ].where((x) => x.isNotEmpty).join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: IconButton(
        icon: Icon(fav ? Icons.star_rounded : Icons.star_outline_rounded),
        color: fav ? accent : null,
        onPressed: () => RadioService.toggleFavourite(s),
      ),
      onTap: () => RadioService.play(s),
    );
  }

  Widget _placeholder() => ColoredBox(
    color: accent.withValues(alpha: 0.2),
    child: Icon(Icons.radio_rounded, color: accent),
  );
}
