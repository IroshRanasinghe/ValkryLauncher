import 'package:flutter/material.dart';

import '../services/drive_tracker.dart';
import '../services/expressways.dart';
import '../services/more_bridge.dart';
import '../services/settings.dart';
import '../services/units.dart';
import '../widgets/dash_card.dart';

/// Every place to get on or off Sri Lanka's expressways. A tap starts
/// navigation to it.
class ExpresswaysScreen extends StatefulWidget {
  const ExpresswaysScreen({super.key});

  @override
  State<ExpresswaysScreen> createState() => _ExpresswaysScreenState();
}

class _ExpresswaysScreenState extends State<ExpresswaysScreen> {
  /// Where the distances are measured from. Kept still while the page is open
  /// so the list doesn't reorder under the driver's finger.
  (double, double)? _from;

  /// Null shows the nearest entrances of all expressways.
  Expressway? _road;

  @override
  void initState() {
    super.initState();
    _locate();
    if (_from == null) {
      _road = expressways.first;
      DriveTracker.instance.addListener(_firstFix);
    }
  }

  @override
  void dispose() {
    DriveTracker.instance.removeListener(_firstFix);
    super.dispose();
  }

  void _locate() {
    final p = DriveTracker.instance.lastPosition;
    if (p != null) _from = (p.latitude, p.longitude);
  }

  void _firstFix() {
    if (DriveTracker.instance.lastPosition == null) return;
    DriveTracker.instance.removeListener(_firstFix);
    setState(_locate);
  }

  Future<void> _go(Interchange i) async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = AppSettings.instance.dockApp('nav');
    final ok = await More.navigate(
      i.query,
      package: nav == null || nav.startsWith('builtin:') ? null : nav,
    );
    if (!ok) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No navigation app could be opened')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final road = _road;
    final from = _from;
    final List<(Interchange, double?)> places = road == null
        ? nearestInterchanges(from!.$1, from.$2)
        : [
            for (final i in road.interchanges)
              (
                i,
                from == null || !i.canNavigate
                    ? null
                    : i.kmFrom(from.$1, from.$2),
              ),
          ];
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton.filledTonal(
                    tooltip: 'Back',
                    iconSize: 28,
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      road == null
                          ? 'Nearest entrances'
                          : '${road.interchanges.first.name} – '
                                '${road.interchanges.last.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    if (from != null) _chip('Nearest', null),
                    for (final e in expressways)
                      _chip('${e.code}  ${e.name}', e),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: GridView.builder(
                  key: ValueKey(road?.code),
                  padding: const EdgeInsets.only(bottom: 14),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 520,
                    mainAxisExtent: 84,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                  ),
                  itemCount: places.length,
                  itemBuilder: (context, n) => _PlaceTile(
                    place: places[n].$1,
                    km: places[n].$2,
                    tag: road == null
                        ? expresswayCodes(places[n].$1)
                        : n == 0
                        ? 'Start'
                        : n == places.length - 1
                        ? 'End'
                        : null,
                    onTap: () => _go(places[n].$1),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(String label, Expressway? e) => Padding(
    padding: const EdgeInsets.only(right: 10),
    child: ChoiceChip(
      showCheckmark: false,
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      selectedColor: accent,
      selected: _road == e,
      onSelected: (_) => setState(() {
        _road = e;
        _locate();
      }),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: _road == e ? Colors.white : null,
        ),
      ),
    ),
  );
}

class _PlaceTile extends StatelessWidget {
  const _PlaceTile({
    required this.place,
    required this.km,
    required this.tag,
    required this.onTap,
  });

  final Interchange place;
  final double? km;

  /// "Start" or "End" of the expressway, or its number in the Nearest list.
  final String? tag;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final sub = [?tag, ?place.near, ?place.note].join('  ·  ');
    final km = this.km;
    return DashCard(
      onTap: place.canNavigate ? onTap : null,
      padding: 14,
      child: Row(
        children: [
          Icon(
            place.canNavigate
                ? Icons.navigation_rounded
                : Icons.merge_type_rounded,
            color: place.canNavigate ? accent : muted,
            size: 28,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  place.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                if (sub.isNotEmpty)
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.bodyLarge?.copyWith(color: muted),
                  ),
              ],
            ),
          ),
          if (km != null) ...[
            const SizedBox(width: 10),
            Text(
              Units.distance(km, digits: km < 10 ? 1 : 0),
              style: t.titleMedium?.copyWith(color: muted),
            ),
          ],
        ],
      ),
    );
  }
}
