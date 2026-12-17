// One grey photo, painted in every other colour.
import 'dart:async';
import 'dart:typed_data';

import 'package:car_launcher/widgets/car_view.dart';
import 'package:car_launcher/widgets/painted_car.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final ramp = [
    for (var i = 0; i < 17; i++)
      (i * 255 / 16).round().toRadixString(16).padLeft(2, '0'),
  ].join();
  final none = '00' * 17;

  test('only the masked part is painted', () {
    final car = Uint8List.fromList([100, 100, 100, 255, 100, 100, 100, 255]);
    final mask = Uint8List.fromList([255, 255, 255, 255, 0, 0, 0, 255]);
    final out = paintCar((car, mask, PaintCurve(ramp, none, none)));
    expect(out.sublist(0, 4), [100, 0, 0, 255]);
    expect(out.sublist(4), [100, 100, 100, 255]);
  });

  test('see-through pixels come out premultiplied', () {
    final car = Uint8List.fromList([200, 200, 200, 51, 9, 9, 9, 0]);
    final out = paintCar((car, Uint8List(8), PaintCurve(ramp, ramp, ramp)));
    expect(out, [40, 40, 40, 51, 0, 0, 0, 0]);
  });

  test('every paint has full curves and its own picture', () {
    final images = <ImageProvider>{};
    for (final p in aquaPaints) {
      images.add(p.imageFor(CarSide.right));
      final c = p.curve;
      expect(c == null, p.name == 'grey');
      if (c == null) continue;
      expect([c.red.length, c.green.length, c.blue.length], [34, 34, 34]);
    }
    expect(images, hasLength(aquaPaints.length));
  });

  testWidgets('a painted picture loads and has the paint on its door', (
    t,
  ) async {
    await t.runAsync(() async {
      final done = aquaPaint(
        'red',
      )!.imageFor(CarSide.right).resolve(ImageConfiguration.empty);
      final info = await _first(done);
      expect((info.image.width, info.image.height), (1200, 474));
      final px = (await info.image.toByteData())!;
      final at = (300 * 1200 + 450) * 4; // middle of the rear door
      expect(px.getUint8(at), greaterThan(150));
      expect(px.getUint8(at + 1), lessThan(90));
      expect(px.getUint8(at + 3), 255);
    });
  });
}

Future<ImageInfo> _first(ImageStream stream) {
  final done = Completer<ImageInfo>();
  stream.addListener(
    ImageStreamListener(
      (info, _) => done.complete(info),
      onError: done.completeError,
    ),
  );
  return done.future;
}
