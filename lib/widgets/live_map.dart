// A live map of where the car is, from OpenStreetMap (free, no key needed).
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../services/drive_tracker.dart';
import '../services/native_bridge.dart';
import '../services/settings.dart';
import 'dash_card.dart';

/// Map that follows the car. It does not pan with a finger, so swipes on the
/// home screen keep working and it can't be moved by mistake while driving;
/// + and − change the zoom, and a tap opens the navigation app.
class LiveMap extends StatefulWidget {
  const LiveMap({super.key, required this.night, this.zoomButtons = true});

  final bool night;
  final bool zoomButtons;

  /// Tests turn this off so no map pictures are fetched from the internet.
  static bool loadTiles = true;

  /// Shown until the first GPS fix: Colombo.
  static const fallback = LatLng(6.9271, 79.8612);

  @override
  State<LiveMap> createState() => _LiveMapState();
}

class _LiveMapState extends State<LiveMap> {
  final _map = MapController();
  double _zoom = 16;
  bool _ready = false;

  DriveTracker get _drive => DriveTracker.instance;

  LatLng get _here {
    final p = _drive.lastPosition;
    return p == null ? LiveMap.fallback : LatLng(p.latitude, p.longitude);
  }

  @override
  void initState() {
    super.initState();
    _drive.addListener(_follow);
  }

  @override
  void dispose() {
    _drive.removeListener(_follow);
    super.dispose();
  }

  void _follow() {
    if (_ready) _map.move(_here, _zoom);
  }

  void _setZoom(double z) {
    setState(() => _zoom = z.clamp(11, 18));
    if (_ready) _map.move(_here, _zoom);
  }

  static void _openNav() {
    final pkg = AppSettings.instance.dockApp('nav');
    if (pkg != null) NativeBridge.launch(pkg);
  }

  @override
  Widget build(BuildContext context) {
    final night = widget.night;
    return Stack(
      children: [
        Positioned.fill(
          child: FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _here,
              initialZoom: _zoom,
              backgroundColor: night
                  ? const Color(0xFF1B2230)
                  : const Color(0xFFE8EAED),
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.none,
              ),
              onMapReady: () => _ready = true,
              onTap: (_, _) => _openNav(),
            ),
            children: [
              if (LiveMap.loadTiles)
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'lk.codezync.car_launcher',
                  maxNativeZoom: 19,
                  tileBuilder: night ? darkModeTileBuilder : null,
                ),
              ListenableBuilder(
                listenable: _drive,
                builder: (context, _) => MarkerLayer(
                  markers: [
                    // No arrow until the car's real position is known.
                    if (_drive.lastPosition != null)
                      Marker(
                        point: _here,
                        width: 46,
                        height: 46,
                        child: _CarMarker(heading: _drive.headingDeg ?? 0),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // Until GPS gives a position: say so, or ask for location access.
        ListenableBuilder(
          listenable: _drive,
          builder: (context, _) => _drive.lastPosition != null
              ? const SizedBox()
              : const Align(
                  alignment: Alignment.center,
                  child: _LocationChip(),
                ),
        ),
        // Credit the map data, as OpenStreetMap asks.
        Positioned(
          right: 10,
          top: 6,
          child: Text(
            '© OpenStreetMap contributors',
            style: TextStyle(
              fontSize: 11,
              color: (night ? Colors.white : Colors.black).withValues(
                alpha: 0.55,
              ),
            ),
          ),
        ),
        if (widget.zoomButtons)
          Positioned(
            right: 10,
            bottom: 10,
            child: Column(
              children: [
                _ZoomButton(
                  icon: Icons.add_rounded,
                  onTap: () => _setZoom(_zoom + 1),
                ),
                const SizedBox(height: 8),
                _ZoomButton(
                  icon: Icons.remove_rounded,
                  onTap: () => _setZoom(_zoom - 1),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The car on the map: an accent arrow pointing the way it is going.
class _CarMarker extends StatelessWidget {
  const _CarMarker({required this.heading});

  final double heading;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Colors.white,
      boxShadow: [
        BoxShadow(
          color: accent.withValues(alpha: 0.5),
          blurRadius: 14,
          spreadRadius: 2,
        ),
      ],
    ),
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: DecoratedBox(
        decoration: BoxDecoration(shape: BoxShape.circle, color: accent),
        child: Transform.rotate(
          angle: heading * 3.141592653589793 / 180,
          child: const Icon(
            Icons.navigation_rounded,
            color: Colors.white,
            size: 24,
          ),
        ),
      ),
    ),
  );
}

class _ZoomButton extends StatelessWidget {
  const _ZoomButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(
      context,
    ).colorScheme.surfaceContainerHigh.withValues(alpha: 0.92),
    shape: const CircleBorder(),
    elevation: 3,
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: SizedBox.square(dimension: 48, child: Icon(icon, size: 28)),
    ),
  );
}

/// The live map inside a rounded card edge.
class MapCard extends StatelessWidget {
  const MapCard({super.key, required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(
      AppSettings.instance.flatCards ? 20 : 24,
    ),
    child: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(
          AppSettings.instance.flatCards ? 20 : 24,
        ),
        border: Border.all(
          color: (night ? Colors.white : Colors.black).withValues(alpha: 0.08),
        ),
      ),
      child: LiveMap(night: night),
    ),
  );
}

/// "Finding your location", or a button to allow location when it was refused.
class _LocationChip extends StatelessWidget {
  const _LocationChip();

  Future<void> _allow() async {
    final perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.deniedForever) {
      await Geolocator.openAppSettings();
    } else {
      await DriveTracker.instance.start();
    }
  }

  @override
  Widget build(BuildContext context) {
    final denied = DriveTracker.instance.permissionDenied;
    return Material(
      color: Theme.of(
        context,
      ).colorScheme.surfaceContainerHigh.withValues(alpha: 0.94),
      shape: const StadiumBorder(),
      elevation: 4,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: denied ? _allow : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                denied ? Icons.location_off_rounded : Icons.my_location_rounded,
                color: accent,
              ),
              const SizedBox(width: 10),
              Text(
                denied
                    ? 'Tap to allow location so the map can follow you'
                    : 'Finding your location…',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
