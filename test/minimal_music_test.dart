// Minimal's music when nothing is playing.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_helpers.dart';

void main() {
  setUpAll(loadFonts);

  for (final (name, size) in [
    ('minimal_idle', null),
    ('minimal_idle_800', const Size(800, 480)),
  ]) {
    testWidgets('$name only offers to play music', (t) async {
      await shoot(
        t,
        name,
        prefs: {'layout': 'minimal', 'carPhoto': 'grey'},
        size: size,
        before: () async {
          t.binding.defaultBinaryMessenger.setMockStreamHandler(
            const EventChannel('car_launcher/media'),
            MockStreamHandler.inline(
              onListen: (_, sink) =>
                  sink.success({'access': true, 'active': false}),
            ),
          );
        },
        check: () {
          expect(find.text('Play music'), findsOneWidget);
          expect(find.text('Nothing playing'), findsNothing);
          expect(find.byTooltip('Next'), findsNothing);
        },
      );
    });
  }

  testWidgets('Play music carries on with the last song', (t) async {
    final sent = <Object?>[];
    await shoot(
      t,
      'minimal_idle_tapped',
      prefs: {'layout': 'minimal', 'lastPlayer': 'com.spotify.music'},
      before: () async {
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('car_launcher/system'),
          (call) async {
            if (call.method != 'mediaCommand') return null;
            sent.add((call.arguments as Map)['command']);
            return true;
          },
        );
      },
      check: () async {
        await t.tap(find.text('Play music'));
        await t.pump();
      },
    );
    expect(sent, ['play']);
  });
}
