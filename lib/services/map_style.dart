import 'package:flutter/material.dart';

/// Colours for the trip map. All but [classic] recolour the same map pictures,
/// so no other map service is needed.
enum MapStyle {
  auto('Auto'),
  classic('Classic'),
  silver('Silver'),
  cream('Cream'),
  mint('Mint'),
  carbon('Carbon', dark: true),
  midnight('Midnight blue', dark: true),
  neon('Neon purple', dark: true),
  forest('Forest night', dark: true);

  const MapStyle(this.label, {this.dark = false});

  final String label;
  final bool dark;

  /// The style to draw: [auto] is light by day and dark at night.
  MapStyle resolve(Brightness b) => this != auto
      ? this
      : b == Brightness.dark
      ? carbon
      : silver;

  /// The route's colour, or null for the accent colour.
  Color? get route => switch (this) {
    auto || classic || carbon => null,
    silver => const Color(0xFF2F7BFF),
    cream => const Color(0xFFD9480F),
    mint => const Color(0xFF0B7A55),
    midnight => const Color(0xFF35C8FF),
    neon => const Color(0xFFD65CFF),
    forest => const Color(0xFFFFD43B),
  };

  /// Around the route, so it stands out from the roads.
  Color get edge => dark ? Colors.black : Colors.white;

  /// Shown until the map pictures are there.
  Color get back => switch (this) {
    auto || classic => const Color(0xFFE8EAED),
    silver => const Color(0xFFEEEEEE),
    cream => const Color(0xFFF3E9D2),
    mint => const Color(0xFFDDF0E6),
    carbon => const Color(0xFF17181B),
    midnight => const Color(0xFF071528),
    neon => const Color(0xFF140A22),
    forest => const Color(0xFF07170F),
  };

  /// Recolours the map pictures; null leaves them as they are.
  ColorFilter? get filter => switch (this) {
    auto || classic => null,
    silver => _light(const Color(0xFF303338), const Color(0xFFFAFAFB)),
    cream => _light(const Color(0xFF4A3420), const Color(0xFFFBF1DC)),
    mint => _light(const Color(0xFF12392D), const Color(0xFFE9F8F0)),
    carbon => _night(const Color(0xFF131416), const Color(0xFFC9CCD2), 1.5),
    midnight => _night(const Color(0xFF061224), const Color(0xFF8DB8F2)),
    neon => _night(const Color(0xFF10081C), const Color(0xFFC09AF5)),
    forest => _night(const Color(0xFF06150E), const Color(0xFF8FD6B0)),
  };

  /// Dark parts of the map become [ink], light parts [paper].
  static ColorFilter _light(Color ink, Color paper) =>
      _between(paper, ink, 1.1);

  /// Turned round: light parts of the map become [paper], writing [ink].
  static ColorFilter _night(Color paper, Color ink, [double contrast = 1.6]) =>
      _between(paper, ink, contrast);

  /// White becomes [white]; the darker a spot, the closer it gets to [black].
  static ColorFilter _between(Color white, Color black, double contrast) {
    List<double> row(double w, double b) {
      final d = (b - w) * contrast;
      return [-d * 0.2126, -d * 0.7152, -d * 0.0722, 0, (w + d) * 255];
    }

    return ColorFilter.matrix([
      ...row(white.r, black.r),
      ...row(white.g, black.g),
      ...row(white.b, black.b),
      0, 0, 0, 1, 0, //
    ]);
  }
}
