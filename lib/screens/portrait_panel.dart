import 'package:flutter/material.dart';

import '../services/settings.dart';
import '../widgets/scaled_sheet.dart';
import 'new_layouts.dart';

/// The home screen on a portrait (upright) head unit: the chosen layout as
/// on a landscape screen, across the top, and below it a panel that fills
/// the rest of the screen.
class PortraitHome extends StatelessWidget {
  const PortraitHome({
    super.key,
    required this.layout,
    required this.night,
    required this.child,
  });

  final HomeLayout layout;
  final bool night;

  /// The layout, as on a landscape screen.
  final Widget child;

  /// Shape of the layout across the top (16:10).
  static const shape = 1.6;

  /// Whether a space of [box] is upright enough to use this.
  static bool fits(BoxConstraints box) =>
      box.hasBoundedHeight && box.maxHeight > box.maxWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Column(
      children: [
        SizedBox(height: box.maxWidth / shape, child: child),
        Expanded(
          child: ScaledSheet(
            builder: (context, _, _) => Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
              child: PortraitPanel(layout: layout, night: night),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Below the layout on a portrait screen: the map with music and weather,
/// or, when the layout shows the map already, big music and weather.
class PortraitPanel extends StatelessWidget {
  const PortraitPanel({super.key, required this.layout, required this.night});

  final HomeLayout layout;
  final bool night;

  static const _gap = SizedBox(width: 12, height: 12);

  @override
  Widget build(BuildContext context) => layout.hasMap
      ? const Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: BigMusicCard()),
            _gap,
            SizedBox(height: 140, child: WeatherTile()),
          ],
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: MapWithTurn(night: night)),
            _gap,
            const SizedBox(
              height: 140,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 2, child: WeatherTile()),
                  _gap,
                  Expanded(flex: 3, child: MiniMusicCard()),
                ],
              ),
            ),
          ],
        );
}
