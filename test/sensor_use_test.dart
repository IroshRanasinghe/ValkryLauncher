import 'package:car_launcher/screens/camera_screen.dart';
import 'package:car_launcher/services/extra_bridge.dart';
import 'package:car_launcher/services/reverse_watch.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The motion sensors cost the head unit work all the time they run, also
/// behind other apps, so they only run while something needs them.
void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('car_launcher/sensors');
  final calls = <String>[];

  setUp(() async {
    SharedPreferences.setMockInitialValues({'autoCamera': false});
    await AppSettings.load();
    calls.clear();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async {
      calls.add(c.method);
      return null;
    });
  });

  test('sensors follow the automatic reverse camera switch', () async {
    ReverseCamera.start();
    await pumpEventQueue();
    expect(calls, isEmpty);

    AppSettings.instance.autoCamera = true;
    await pumpEventQueue();
    expect(calls, ['listen']);

    AppSettings.instance.autoCamera = false;
    await pumpEventQueue();
    expect(calls, ['listen', 'cancel']);
  });

  test('one screen closing leaves the sensors on for the others', () async {
    final a = Object(), b = Object();
    ReverseWatch.instance.hold(a);
    ReverseWatch.instance.hold(b);
    final trip = Extra.sensors().listen((_) {});
    await pumpEventQueue();
    expect(calls, ['listen']);

    await trip.cancel();
    ReverseWatch.instance.release(a);
    await pumpEventQueue();
    expect(calls, ['listen']);

    ReverseWatch.instance.release(b);
    await pumpEventQueue();
    expect(calls, ['listen', 'cancel']);
  });
}
