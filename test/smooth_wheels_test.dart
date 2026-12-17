// The wheels speed up and slow down without jumps between GPS readings.
import 'package:car_launcher/widgets/car_view.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const dt = 1 / 60;

  test('a jump in GPS speed never jumps the wheels', () {
    final speed = SmoothSpeed(0);
    var last = wheelTurnRate(0);
    for (final target in [4.0, 9.0, 14.0, 6.0, 0.0]) {
      for (var i = 0; i < 60; i++) {
        speed.step(target, dt);
        final rate = wheelTurnRate(speed.value);
        // Old behaviour: up to 9 rad/s in a single frame.
        expect((rate - last).abs(), lessThan(0.3));
        expect(speed.value, greaterThanOrEqualTo(0));
        last = rate;
      }
    }
  });

  test('reaches a steady speed, then rolls to a full stop', () {
    final speed = SmoothSpeed(0);
    for (var i = 0; i < 240; i++) {
      speed.step(14, dt);
    }
    expect(speed.value, closeTo(14, 0.05));
    // Not at once, but within a few seconds.
    speed.step(0, dt);
    expect(speed.isStopped, isFalse);
    for (var i = 0; i < 240; i++) {
      speed.step(0, dt);
    }
    expect(speed.isStopped, isTrue);
  });

  test('GPS noise while parked does not turn the wheels', () {
    final speed = SmoothSpeed(0);
    for (var i = 0; i < 120; i++) {
      speed.step(0.25, dt);
    }
    expect(speed.isStopped, isTrue);
  });

  test('stays steady on a slow screen', () {
    final speed = SmoothSpeed(0);
    for (var i = 0; i < 60; i++) {
      speed.step(14, 0.1);
      expect(speed.value, inInclusiveRange(0, 14.5));
    }
    expect(speed.value, closeTo(14, 0.05));
  });

  test('wheels turn truly at a crawl and stay under the flicker limit', () {
    expect(wheelTurnRate(0), 0);
    expect(wheelTurnRate(0.3), closeTo(1, 0.1));
    expect(wheelTurnRate(8), greaterThan(wheelTurnRate(4)));
    expect(wheelTurnRate(60), lessThanOrEqualTo(9));
  });
}
