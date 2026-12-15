import 'package:flutter/material.dart';

import '../services/native_bridge.dart';
import '../services/radio_service.dart';

/// The cover for what's playing: the app's artwork, else the internet radio
/// station's logo, else null (the caller shows its own placeholder).
Widget? songArt(NowPlaying np) {
  if (np.art != null) {
    return Image.memory(np.art!, fit: BoxFit.cover, gaplessPlayback: true);
  }
  final logo = np.active ? RadioService.logoFor(np.title) : null;
  if (logo == null) return null;
  return ColoredBox(
    color: Colors.white,
    child: Image.network(
      logo,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    ),
  );
}
