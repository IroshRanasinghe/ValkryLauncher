import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../services/drive_tracker.dart';
import '../services/more_bridge.dart';
import '../services/nearby.dart';
import '../services/settings.dart';
import '../services/units.dart';
import '../widgets/dash_card.dart';

/// Places around the car, nearest first; a tap starts navigation.
class NearbyScreen extends StatefulWidget {
  const NearbyScreen({super.key, this.kind = PlaceKind.fuel});

  final PlaceKind kind;

  /// Tests put their own answer here.
  static Future<List<NearbyPlace>> Function(PlaceKind, double, double) find =
      findNearby;

  @override
  State<NearbyScreen> createState() => _NearbyScreenState();
}

class _NearbyScreenState extends State<NearbyScreen> {
  late PlaceKind _kind = widget.kind;
  List<NearbyPlace>? _places;
  bool _failed = false;
  int _asked = 0;

  Position? get _here => DriveTracker.instance.lastPosition;

  @override
  void initState() {
    super.initState();
    if (_here == null) {
      DriveTracker.instance.addListener(_firstFix);
    } else {
      _search();
    }
  }

  @override
  void dispose() {
    DriveTracker.instance.removeListener(_firstFix);
    super.dispose();
  }

  void _firstFix() {
    if (_here == null) return;
    DriveTracker.instance.removeListener(_firstFix);
    _search();
  }

  Future<void> _search() async {
    final p = _here;
    setState(() {
      _places = null;
      _failed = false;
    });
    if (p == null) return;
    final ask = ++_asked;
    List<NearbyPlace>? found;
    try {
      found = await NearbyScreen.find(_kind, p.latitude, p.longitude);
    } catch (_) {}
    if (!mounted || ask != _asked) return; // another kind was chosen
    setState(() {
      _places = found;
      _failed = found == null;
    });
  }

  Future<void> _navigate(String query) async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = AppSettings.instance.dockApp('nav');
    final ok = await More.navigate(
      query,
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
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    iconSize: 30,
                    tooltip: 'Back',
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Nearby',
                      style: t.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('Search in maps app'),
                    onPressed: () => _navigate(_kind.search),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final k in PlaceKind.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: ChoiceChip(
                          showCheckmark: false,
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.all(8),
                          selectedColor: accent,
                          selected: k == _kind,
                          onSelected: (_) {
                            _kind = k;
                            _search();
                          },
                          label: Text(
                            k.label,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: k == _kind ? Colors.white : null,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Expanded(child: _list(t)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list(TextTheme t) {
    final places = _places;
    Widget note(String text, {bool retry = false}) => Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, style: t.titleMedium, textAlign: TextAlign.center),
          if (retry) ...[
            const SizedBox(height: 14),
            FilledButton(onPressed: _search, child: const Text('Try again')),
          ],
        ],
      ),
    );
    if (_here == null) return note('Waiting for the GPS position…');
    if (_failed) {
      return note(
        'The list needs internet, or the map server is busy.',
        retry: true,
      );
    }
    if (places == null) return const Center(child: CircularProgressIndicator());
    if (places.isEmpty) {
      return note('None on the map within ${Units.distance(30, digits: 0)}');
    }
    return GridView.builder(
      key: ValueKey(_kind),
      padding: const EdgeInsets.only(bottom: 14),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 520,
        mainAxisExtent: 84,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
      ),
      itemCount: places.length,
      itemBuilder: (_, i) => _PlaceCard(
        places[i],
        onTap: () => _navigate('${places[i].lat},${places[i].lng}'),
      ),
    );
  }
}

class _PlaceCard extends StatelessWidget {
  const _PlaceCard(this.place, {required this.onTap});

  final NearbyPlace place;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return DashCard(
      onTap: onTap,
      padding: 14,
      child: ListenableBuilder(
        listenable: DriveTracker.instance,
        builder: (context, _) {
          final d = DriveTracker.instance, p = d.lastPosition;
          final heading = d.headingDeg;
          var km = place.meters / 1000;
          double? turn;
          if (p != null) {
            km =
                Geolocator.distanceBetween(
                  p.latitude,
                  p.longitude,
                  place.lat,
                  place.lng,
                ) /
                1000;
            // The arrow points the way as seen from the driver's seat.
            if (heading != null) {
              turn =
                  Geolocator.bearingBetween(
                    p.latitude,
                    p.longitude,
                    place.lat,
                    place.lng,
                  ) -
                  heading;
            }
          }
          return Row(
            children: [
              turn == null
                  ? Icon(Icons.place_rounded, color: accent, size: 30)
                  : Transform.rotate(
                      angle: turn * math.pi / 180,
                      child: Icon(
                        Icons.navigation_rounded,
                        color: accent,
                        size: 30,
                      ),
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
                      style: t.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (place.detail.isNotEmpty)
                      Text(
                        place.detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodyLarge?.copyWith(color: muted),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                Units.distance(km, digits: km < 10 ? 1 : 0),
                style: t.titleMedium?.copyWith(color: muted),
              ),
            ],
          );
        },
      ),
    );
  }
}
