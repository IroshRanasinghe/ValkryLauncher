// Settings → Help → Head unit log: what reaches the launcher, as it happens.
import 'package:car_launcher/screens/head_unit_log_screen.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const extra = MethodChannel('car_launcher/extra');
  const wheel = MethodChannel('car_launcher/wheel');
  const log = EventChannel('car_launcher/unitLog');
  late List<MethodCall> calls;
  late List<bool> learning;
  MockStreamHandlerEventSink? live;

  Future<void> open(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.load();
    calls = [];
    learning = [];
    final m = t.binding.defaultBinaryMessenger;
    m.setMockMethodCallHandler(extra, (c) async {
      calls.add(c);
      return switch (c.method) {
        'unitHeard' => [
          '12-18 10:00:00 key KEYCODE_MEDIA_NEXT',
          '12-18 10:00:05 signal com.fyt.boot.ACCON',
        ],
        'unitReport' => 'Platform: Test unit',
        _ => true,
      };
    });
    m.setMockMethodCallHandler(wheel, (c) async {
      if (c.method == 'learn') learning.add((c.arguments as Map)['on'] as bool);
      return null;
    });
    m.setMockStreamHandler(
      log,
      MockStreamHandler.inline(
        onListen: (_, sink) {
          live = sink;
        },
      ),
    );
    await t.binding.setSurfaceSize(const Size(1600, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () => Navigator.push(
              c,
              MaterialPageRoute<void>(
                builder: (_) => const HeadUnitLogScreen(),
              ),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
  }

  testWidgets('shows what was heard, newest first, and the unit', (t) async {
    await open(t);
    final acc = t.getTopLeft(find.textContaining('ACCON'));
    final next = t.getTopLeft(find.textContaining('MEDIA_NEXT'));
    expect(acc.dy, lessThan(next.dy));
    expect(find.text('Platform: Test unit'), findsOneWidget);
  });

  testWidgets('new presses show as they come, repeats count up', (t) async {
    await open(t);
    live!.success('12-18 10:01:00 key KEYCODE_VOLUME_UP');
    await t.pumpAndSettle();
    expect(find.text('12-18 10:01:00 key KEYCODE_VOLUME_UP'), findsOneWidget);
    live!.success('12-18 10:01:01 key KEYCODE_VOLUME_UP ×2');
    await t.pumpAndSettle();
    expect(find.textContaining('VOLUME_UP'), findsOneWidget);
    expect(
      find.text('12-18 10:01:01 key KEYCODE_VOLUME_UP ×2'),
      findsOneWidget,
    );
  });

  testWidgets('wheel buttons only show here while it is open', (t) async {
    await open(t);
    expect(learning, [true]);
    // A wheel Back button that Android sends as its own back action.
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(HeadUnitLogScreen), findsOneWidget);
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
    expect(learning, [true, false]);
  });

  testWidgets('testing the cameras notes what the camera screens see', (
    t,
  ) async {
    await open(t);
    await t.tap(find.text('Test cameras'));
    // The camera plugin answers in real time, not the test's.
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await t.pump();
    final names = calls.map((c) => c.method).toList();
    expect(names, containsAllInOrder(['unitNote', 'unitCameraTest']));
    final note = calls.firstWhere((c) => c.method == 'unitNote');
    expect((note.arguments as Map)['text'], contains('camera screens see'));
    // Ready for another go.
    final button = t.widget<ButtonStyleButton>(
      find.ancestor(
        of: find.text('Test cameras'),
        matching: find.bySubtype<ButtonStyleButton>(),
      ),
    );
    expect(button.onPressed, isNotNull);
  });

  testWidgets('clear empties the log', (t) async {
    await open(t);
    await t.tap(find.text('Clear'));
    await t.pumpAndSettle();
    expect(calls.map((c) => c.method), contains('unitClear'));
    expect(find.text('Nothing yet'), findsOneWidget);
  });
}
