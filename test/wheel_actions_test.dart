import 'package:car_launcher/screens/camera_screen.dart';
import 'package:car_launcher/services/app_nav.dart';
import 'package:car_launcher/services/more_bridge.dart';
import 'package:car_launcher/services/radio_service.dart';
import 'package:car_launcher/services/reverse_watch.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/services/wheel_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final calls = <MethodCall>[];
  var volume = 7;
  var playing = true;

  List<MethodCall> named(String m) =>
      calls.where((c) => c.method == m).toList();

  Future<void> setUpApp(
    WidgetTester t, [
    Map<String, Object> prefs = const {},
  ]) async {
    SharedPreferences.setMockInitialValues(prefs);
    await AppSettings.load();
    calls.clear();
    volume = 7;
    playing = true;
    final m = t.binding.defaultBinaryMessenger;
    for (final ch in ['system', 'extra', 'more']) {
      m.setMockMethodCallHandler(MethodChannel('car_launcher/$ch'), (c) async {
        calls.add(c);
        switch (c.method) {
          case 'volume':
            return {'value': volume, 'max': 15};
          case 'setVolume':
            volume = (c.arguments as Map)['value'] as int;
            return null;
          case 'mediaCommand':
            return playing;
          case 'launch':
            return (c.arguments as Map)['package'] != 'gone.app';
          case 'callAction' || 'navigate':
            return true;
        }
        return null;
      });
    }
    builtinApps['builtin:radio'] = ('Radio', '', (_) => const Text('RADIO'));
    await t.pumpWidget(
      MaterialApp(navigatorKey: appNavigator, home: const Text('DASH')),
    );
  }

  testWidgets('radio twice leaves one radio screen', (t) async {
    await setUpApp(t);
    await WheelActions.run('radio');
    await t.pumpAndSettle();
    await WheelActions.run('radio');
    await t.pumpAndSettle();
    expect(find.text('RADIO', skipOffstage: false), findsOneWidget);
    expect(named('bringToFront'), hasLength(2));
    await WheelActions.run('dashboard');
    await t.pumpAndSettle();
    expect(find.text('DASH'), findsOneWidget);
  });

  testWidgets('the radio button opens the dock\'s radio app', (t) async {
    await setUpApp(t, {'flutter.dock_radio': 'fm.app'});
    await WheelActions.run('radio');
    expect((named('launch').single.arguments as Map)['package'], 'fm.app');
  });

  testWidgets('home keeps the camera only while reversing', (t) async {
    await setUpApp(t);
    appNavigator.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const CameraScreen(previewForTest: SizedBox()),
      ),
    );
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(ReverseCamera.isOpen, isTrue);
    ReverseWatch.instance.reversing = true;
    expect(goToDashboard(), isFalse);
    ReverseWatch.instance.reversing = false;
    expect(goToDashboard(), isTrue);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(CameraScreen), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('volume and mute', (t) async {
    await setUpApp(t);
    await WheelActions.run('volumeUp');
    expect(volume, 8);
    await WheelActions.run('mute');
    expect(volume, 0);
    await WheelActions.run('volumeDown');
    expect(volume, 0);
    await WheelActions.run('mute');
    expect(volume, 8);
  });

  testWidgets('media keys', (t) async {
    await setUpApp(t);
    expect(await WheelActions.run('playPause'), isNull);
    expect(
      (named('mediaCommand').single.arguments as Map)['command'],
      'toggle',
    );
    playing = false;
    expect(await WheelActions.run('next'), 'Nothing is playing');
  });

  testWidgets('answer and hang up press the dialer\'s buttons', (t) async {
    await setUpApp(t);
    expect(await WheelActions.run('answer'), 'No call to answer');
    WheelActions.onCallEvent({
      'key': 'c1',
      'actions': ['Send message', 'Decline', 'Answer'],
    });
    await WheelActions.run('answer');
    await WheelActions.run('hangUp');
    expect(named('callAction').map((c) => (c.arguments as Map)['index']), [
      2,
      1,
    ]);
    WheelActions.onCallEvent({'key': 'c1', 'removed': true});
    expect(await WheelActions.run('hangUp'), 'No call to hang up');
  });

  test('"Send" is not "end"', () {
    final c = PhoneCall.fromMap({
      'key': 'k',
      'actions': ['Send message'],
    });
    expect(c.hangUpIndex, -1);
  });

  testWidgets('apps, including one that was removed', (t) async {
    await setUpApp(t);
    expect(await WheelActions.run('app:a.b|Maps'), isNull);
    expect(
      await WheelActions.run('app:gone.app|Waze'),
      'Waze isn\'t installed any more',
    );
    expect(await WheelActions.run('unknown'), isNull);
  });

  testWidgets('navigate home', (t) async {
    await setUpApp(t);
    expect(await WheelActions.run('goHome'), contains('home address'));
    AppSettings.instance.homeAddress = 'Kandy';
    expect(await WheelActions.run('goHome'), isNull);
    expect((named('navigate').single.arguments as Map)['query'], 'Kandy');
  });

  testWidgets('day / night follows what is showing', (t) async {
    await setUpApp(t);
    await WheelActions.run('theme');
    expect(AppSettings.instance.theme, ThemeChoice.night);
  });

  testWidgets('any station can step into the favourites', (t) async {
    await setUpApp(t);
    const a = Station(name: 'A', url: 'http://a');
    AppSettings.instance.radioFavourites = [a.toSaved()];
    await RadioService.play(const Station(name: 'X', url: 'http://x'));
    final args = named('playQueue').single.arguments as Map;
    expect(args['index'], 0);
    expect(
      (args.values.whereType<List<dynamic>>().single).map((i) => i['title']),
      ['X', 'A'],
    );
  });
}
