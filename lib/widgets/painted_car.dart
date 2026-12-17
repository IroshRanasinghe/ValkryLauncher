import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

/// How a paint looks at every brightness: [red], [green] and [blue] for 17
/// even steps from black to white of the grey photo, two hex digits each.
class PaintCurve {
  const PaintCurve(this.red, this.green, this.blue);
  final String red, green, blue;

  static List<int> steps(String hex) => [
    for (var i = 0; i < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ];
}

/// One photo of a car, painted in another colour on the unit. A paint then
/// costs a few numbers in the app instead of a photo of its own.
@immutable
class PaintedCarImage extends ImageProvider<PaintedCarImage> {
  const PaintedCarImage({
    required this.photo,
    required this.mask,
    required this.paint,
    required this.curve,
  });

  /// The car in grey.
  final String photo;

  /// Same size as [photo]: white where the car is painted, black elsewhere.
  final String mask;

  /// Name of the paint; with [photo] it tells two pictures apart.
  final String paint;
  final PaintCurve curve;

  @override
  Future<PaintedCarImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    PaintedCarImage key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(_load());

  Future<ImageInfo> _load() async {
    final (car, cover) = await (_pixels(photo), _pixels(mask)).wait;
    if (car.width != cover.width || car.height != cover.height) {
      throw StateError('$mask is not the size of $photo');
    }
    final done = await compute(paintCar, (car.rgba, cover.rgba, curve));
    final image = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      done,
      car.width,
      car.height,
      ui.PixelFormat.rgba8888,
      image.complete,
    );
    return ImageInfo(image: await image.future, debugLabel: '$photo in $paint');
  }

  static Future<({Uint8List rgba, int width, int height})> _pixels(
    String asset,
  ) async {
    final data = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(Uint8List.sublistView(data));
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    try {
      final bytes = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      return (
        rgba: Uint8List.sublistView(bytes!),
        width: image.width,
        height: image.height,
      );
    } finally {
      image.dispose();
    }
  }

  @override
  bool operator ==(Object other) =>
      other is PaintedCarImage &&
      other.photo == photo &&
      other.mask == mask &&
      other.paint == paint;

  @override
  int get hashCode => Object.hash(photo, mask, paint);
}

/// Paints the straight RGBA pixels of a car where its mask is white. Returns
/// premultiplied pixels, ready to draw.
@visibleForTesting
Uint8List paintCar((Uint8List car, Uint8List mask, PaintCurve curve) job) {
  final (car, mask, curve) = job;
  final tables = [
    for (final steps in [
      curve.red,
      curve.green,
      curve.blue,
    ].map(PaintCurve.steps))
      Uint8List.fromList([
        for (var v = 0; v < 256; v++) _along(steps, v / 255).round(),
      ]),
  ];
  final out = Uint8List(car.length);
  for (var i = 0; i < car.length; i += 4) {
    final alpha = car[i + 3];
    if (alpha == 0) continue;
    final m = mask[i];
    final light = (car[i] * 299 + car[i + 1] * 587 + car[i + 2] * 114) ~/ 1000;
    for (var c = 0; c < 3; c++) {
      final v = (car[i + c] * (255 - m) + tables[c][light] * m) ~/ 255;
      out[i + c] = v * alpha ~/ 255;
    }
    out[i + 3] = alpha;
  }
  return out;
}

double _along(List<int> steps, double at) {
  final x = at * (steps.length - 1);
  final i = x.floor().clamp(0, steps.length - 2);
  return steps[i] + (steps[i + 1] - steps[i]) * (x - i);
}
