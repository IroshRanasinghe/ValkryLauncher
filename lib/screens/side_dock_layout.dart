// Side dock: Skyline's pieces around a much bigger car, with the dock standing
// on the left and the speed on the right, by the driver.
part of 'cockpit_layouts.dart';

class SideDockBody extends StatelessWidget {
  const SideDockBody({super.key, required this.night, this.pill});

  final bool night;

  /// The "Finish setup" reminder.
  final Widget? pill;

  @override
  Widget build(BuildContext context) => _Canvas(
    look: CockpitLook.of(HomeLayout.sideDock, night: night),
    builder: (context, w, h) => Stack(
      children: [
        // The car stands just above the music, also on taller screens.
        Positioned(
          left: 112,
          right: 258,
          top: 62,
          bottom: 128,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: math.min(w * 0.58, 640),
              child: const _Car(floor: true),
            ),
          ),
        ),
        const Positioned(left: 0, right: 0, top: 0, child: _TopBar()),
        const Positioned(
          left: 16,
          width: 82,
          top: 61,
          bottom: 15,
          child: _SkylineDock(vertical: true),
        ),
        const Positioned(
          right: 16,
          width: 228,
          top: 61,
          bottom: 129,
          child: _SegmentSpeed(),
        ),
        const Positioned(
          left: 110,
          right: 229,
          bottom: 15,
          height: 102,
          child: _SkylineMusic(),
        ),
        const Positioned(
          right: 16,
          width: 201,
          bottom: 15,
          height: 102,
          child: _SkylineWeather(),
        ),
        const Positioned(left: 112, top: 62, child: CarStatusStrip()),
        if (pill != null)
          Positioned(
            left: 112,
            bottom: 125,
            height: 30,
            child: FittedBox(child: pill),
          ),
      ],
    ),
  );
}
