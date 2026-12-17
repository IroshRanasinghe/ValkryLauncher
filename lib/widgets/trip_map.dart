import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as g;
import 'package:latlong2/latlong.dart';

import '../services/drive_tracker.dart';
import '../services/extra_bridge.dart';
import '../services/map_style.dart';
import '../services/route_path.dart';
import '../services/route_store.dart';
import '../services/settings.dart';
import '../services/trip_log.dart';
import 'dash_card.dart';
import 'live_map.dart';

/// One drive ready to draw.
class TripLine {
  const TripLine(this.points, {required this.recorded, required this.hasEnd});

  final List<LatLng> points;

  /// The road really driven. Otherwise only the start and end are known.
  final bool recorded;
  final bool hasEnd;

  static Future<TripLine> of(Trip t) async {
    final live = TripLog.instance.current == t;
    final route = live
        ? TripLog.instance.currentRoute
        : decodeRoute(await RouteStore.route(t.id) ?? '');
    return from(t, route);
  }

  static TripLine from(Trip t, List<GeoPoint> route) {
    final ends = [
      if (t.fromLat != null && t.fromLng != null)
        LatLng(t.fromLat!, t.fromLng!),
      if (t.toLat != null && t.toLng != null) LatLng(t.toLat!, t.toLng!),
    ];
    if (route.length < 2) {
      return TripLine(ends, recorded: false, hasEnd: ends.length == 2);
    }
    return TripLine(
      [
        for (final p in route) LatLng(p.$1, p.$2),
        // The last few metres to the parking spot.
        if (t.toLat != null && t.toLng != null) LatLng(t.toLat!, t.toLng!),
      ],
      recorded: true,
      hasEnd: true,
    );
  }
}

/// The path of a drive from start (green) to end (red), on Google Maps. Units
/// without Google services, and builds without a key, get OpenStreetMap.
class TripMap extends StatefulWidget {
  const TripMap({super.key, required this.trip});

  final Trip trip;

  @override
  State<TripMap> createState() => _TripMapState();
}

class _TripMapState extends State<TripMap> {
  TripLine? _line;
  bool _google = false, _wasLive = false;
  Timer? _live;

  bool get _isLive => widget.trip == TripLog.instance.current;

  @override
  void initState() {
    super.initState();
    TripLog.instance.addListener(_onLog);
    _start();
  }

  @override
  void dispose() {
    TripLog.instance.removeListener(_onLog);
    _live?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    _google = await Extra.googleMaps();
    await _load();
  }

  /// The drive being watched has ended: show its last part too.
  void _onLog() {
    if (_wasLive && !_isLive) _load();
  }

  Future<void> _load() async {
    _live?.cancel();
    _wasLive = _isLive;
    final line = await TripLine.of(widget.trip);
    if (!mounted) return;
    setState(() => _line = line);
    // The line grows while driving.
    if (_isLive) _live = Timer(const Duration(seconds: 5), _load);
  }

  @override
  Widget build(BuildContext context) {
    final line = _line;
    if (line == null) return const Center(child: CircularProgressIndicator());
    final message = line.points.isEmpty
        ? 'No GPS position was saved for this drive'
        : line.recorded
        ? null
        : line.hasEnd
        ? 'Path not recorded: straight line from start to end'
        : 'Only the start of this drive was saved';
    return Stack(
      children: [
        Positioned.fill(child: _google ? _GoogleRoute(line) : _OsmRoute(line)),
        if (message != null)
          Positioned(
            left: 12,
            top: 12,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                child: Text(message),
              ),
            ),
          ),
      ],
    );
  }
}

LatLng _centre(TripLine line) {
  if (line.points.isNotEmpty) return line.points.first;
  final here = DriveTracker.instance.lastPosition;
  return here == null
      ? LiveMap.fallback
      : LatLng(here.latitude, here.longitude);
}

class _GoogleRoute extends StatelessWidget {
  const _GoogleRoute(this.line);

  final TripLine line;

  static g.LatLng _g(LatLng p) => g.LatLng(p.latitude, p.longitude);

  Future<void> _fit(g.GoogleMapController map) async {
    final lats = [for (final p in line.points) p.latitude];
    final lngs = [for (final p in line.points) p.longitude];
    if (lats.length < 2) return;
    // Let the map get its size first.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    try {
      await map.moveCamera(
        g.CameraUpdate.newLatLngBounds(
          g.LatLngBounds(
            southwest: g.LatLng(lats.reduce(min), lngs.reduce(min)),
            northeast: g.LatLng(lats.reduce(max), lngs.reduce(max)),
          ),
          50,
        ),
      );
    } catch (_) {} // closed in the meantime
  }

  @override
  Widget build(BuildContext context) {
    final points = [for (final p in line.points) _g(p)];
    return g.GoogleMap(
      initialCameraPosition: g.CameraPosition(
        target: _g(_centre(line)),
        zoom: 15,
      ),
      onMapCreated: _fit,
      mapToolbarEnabled: false,
      polylines: {
        if (points.length > 1)
          g.Polyline(
            polylineId: const g.PolylineId('route'),
            points: points,
            color: accent,
            width: 7,
            jointType: g.JointType.round,
            startCap: g.Cap.roundCap,
            endCap: g.Cap.roundCap,
            patterns: line.recorded
                ? const []
                : [g.PatternItem.dash(30), g.PatternItem.gap(20)],
          ),
      },
      markers: {
        if (points.isNotEmpty)
          g.Marker(
            markerId: const g.MarkerId('start'),
            position: points.first,
            infoWindow: const g.InfoWindow(title: 'Start'),
            icon: g.BitmapDescriptor.defaultMarkerWithHue(
              g.BitmapDescriptor.hueGreen,
            ),
          ),
        if (line.hasEnd)
          g.Marker(
            markerId: const g.MarkerId('end'),
            position: points.last,
            infoWindow: const g.InfoWindow(title: 'End'),
          ),
      },
    );
  }
}

class _OsmRoute extends StatefulWidget {
  const _OsmRoute(this.line);

  final TripLine line;

  @override
  State<_OsmRoute> createState() => _OsmRouteState();
}

class _OsmRouteState extends State<_OsmRoute> {
  final _map = MapController();

  CameraFit? get _whole => widget.line.points.isEmpty
      ? null
      : CameraFit.coordinates(
          coordinates: widget.line.points,
          padding: const EdgeInsets.fromLTRB(50, 50, 80, 50),
          maxZoom: 17,
        );

  void _fit() {
    final whole = _whole;
    if (whole != null) _map.fitCamera(whole);
  }

  void _zoom(double by) {
    final c = _map.camera;
    _map.move(c.center, (c.zoom + by).clamp(3, 19));
  }

  static Marker _dot(LatLng p, Color c, IconData icon) => Marker(
    point: p,
    width: 34,
    height: 34,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: c,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
      ),
      child: Icon(icon, size: 19, color: Colors.white),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppSettings.instance,
    builder: (context, _) => _build(
      context,
      AppSettings.instance.mapStyle.resolve(Theme.of(context).brightness),
    ),
  );

  Widget _build(BuildContext context, MapStyle style) {
    final line = widget.line, points = line.points;
    final tiles = TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'lk.codezync.car_launcher',
      maxNativeZoom: 19,
    );
    final filter = style.filter;
    return Stack(
      children: [
        Positioned.fill(
          child: FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _centre(line),
              initialZoom: 15,
              // From the start: moving there once the map is ready leaves
              // blank squares until the map is touched.
              initialCameraFit: _whole,
              backgroundColor: style.back,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
            ),
            children: [
              if (LiveMap.loadTiles)
                filter == null
                    ? tiles
                    : ColorFiltered(colorFilter: filter, child: tiles),
              PolylineLayer(
                // Every recorded point, even when zoomed out.
                simplificationTolerance: 0,
                polylines: [
                  if (points.length > 1)
                    Polyline(
                      points: points,
                      strokeWidth: 6,
                      color: style.route ?? accent,
                      borderStrokeWidth: line.recorded ? 2 : 0,
                      borderColor: style.edge,
                      pattern: line.recorded
                          ? const StrokePattern.solid()
                          : StrokePattern.dashed(segments: const [14, 12]),
                    ),
                ],
              ),
              MarkerLayer(
                markers: [
                  if (points.isNotEmpty)
                    _dot(
                      points.first,
                      const Color(0xFF2ECC71),
                      Icons.trip_origin_rounded,
                    ),
                  if (line.hasEnd)
                    _dot(
                      points.last,
                      const Color(0xFFE53935),
                      Icons.flag_rounded,
                    ),
                ],
              ),
            ],
          ),
        ),
        Positioned(
          left: 10,
          bottom: 6,
          child: Text(
            '© OpenStreetMap contributors',
            style: TextStyle(
              fontSize: 11,
              color: style.dark ? Colors.white60 : Colors.black54,
            ),
          ),
        ),
        Positioned(
          right: 10,
          top: 10,
          child: PopupMenuButton<MapStyle>(
            tooltip: 'Map style',
            initialValue: AppSettings.instance.mapStyle,
            onSelected: (v) => AppSettings.instance.mapStyle = v,
            itemBuilder: (_) => [
              for (final m in MapStyle.values)
                PopupMenuItem(
                  value: m,
                  child: Row(
                    children: [
                      m == MapStyle.auto
                          ? const Icon(Icons.brightness_auto_rounded, size: 28)
                          : _Swatch(m),
                      const SizedBox(width: 14),
                      Text(m.label, style: const TextStyle(fontSize: 17)),
                    ],
                  ),
                ),
            ],
            // Looks like the buttons below; the menu handles the tap.
            child: CircleAvatar(
              radius: 21,
              backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
              child: Icon(
                Icons.palette_rounded,
                color: Theme.of(context).colorScheme.onSecondaryContainer,
              ),
            ),
          ),
        ),
        Positioned(
          right: 10,
          bottom: 10,
          child: Column(
            children: [
              for (final (icon, tip, tap) in [
                (Icons.add_rounded, 'Closer', () => _zoom(1)),
                (Icons.remove_rounded, 'Further', () => _zoom(-1)),
                (Icons.fit_screen_rounded, 'Whole route', _fit),
              ])
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: IconButton.filledTonal(
                    tooltip: tip,
                    icon: Icon(icon, size: 26),
                    onPressed: tap,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The land and route colour of a style.
class _Swatch extends StatelessWidget {
  const _Swatch(this.style);

  final MapStyle style;

  @override
  Widget build(BuildContext context) => Container(
    width: 28,
    height: 28,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: style.back,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.grey),
    ),
    child: CircleAvatar(radius: 7, backgroundColor: style.route ?? accent),
  );
}
