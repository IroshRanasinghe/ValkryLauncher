// Closing the hybrid screen turns the car-link simulation off. That happens
// in dispose(), while the framework has the widget tree locked, so the
// screens underneath that listen to the car link must not be told then.
import 'package:car_launcher/screens/hybrid_screen.dart';
import 'package:car_launcher/services/car_link.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _setUp(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({
    'flutter.setupSeen': true,
    'flutter.carLinkSource': 'simulate',
  });
  await AppSettings.load();
  final m = tester.binding.defaultBinaryMessenger;
  for (final ch in ['car_launcher/car', 'car_launcher/sensors']) {
    m.setMockStreamHandler(
      EventChannel(ch),
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
  }
  for (final ch in ['car_launcher/system', 'car_launcher/extra']) {
    m.setMockMethodCallHandler(MethodChannel(ch), (_) async => null);
  }
  await CarLink.instance.restart();
  tester.view.physicalSize = const Size(3088, 1440);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Stands in for the home screen's car-link widgets.
class _RpmLabel extends StatelessWidget {
  const _RpmLabel();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: CarLink.instance,
    builder: (context, _) => Text('rpm ${CarLink.instance.rpm}'),
  );
}

void main() {
  testWidgets('closing the hybrid screen does not throw', (tester) async {
    await _setUp(tester);
    await tester.pumpWidget(const MaterialApp(home: HybridScreen()));
    await tester.pump(const Duration(seconds: 3));

    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('screens underneath hear the simulation stop', (tester) async {
    await _setUp(tester);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        home: const Scaffold(body: _RpmLabel()),
      ),
    );
    nav.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const HybridScreen()),
    );
    // The flow animation repeats forever, so no pumpAndSettle.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }

    nav.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(tester.takeException(), isNull);
    await tester.pump(); // the frame the stop notice asked for
    expect(find.text('rpm 850.0'), findsOneWidget);
  });
}
