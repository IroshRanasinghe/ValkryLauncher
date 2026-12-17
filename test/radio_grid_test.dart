import 'dart:convert';

import 'package:car_launcher/screens/media_screen.dart';
import 'package:car_launcher/services/radio_service.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_helpers.dart';

void main() {
  setUpAll(loadFonts);

  final played = <List<String>>[];
  final asked = <Map<String, String>>[];

  Future<void> open(
    WidgetTester t, {
    List<String> favourites = const [],
    Size size = const Size(1029, 480),
    int stations = 23,
  }) async {
    played.clear();
    asked.clear();
    SharedPreferences.setMockInitialValues({});
    await AppSettings.load();
    AppSettings.instance.radioFavourites = [
      for (final n in favourites)
        Station(name: n, url: 'http://x/$n').toSaved(),
    ];
    RadioService.client = MockClient((r) async {
      asked.add(r.url.queryParameters);
      return http.Response(
        jsonEncode([
          for (var i = 1; i <= stations; i++)
            {'name': 'Station $i', 'url': 'http://x/Station $i'},
        ]),
        200,
      );
    });
    final m = t.binding.defaultBinaryMessenger;
    m.setMockMethodCallHandler(const MethodChannel('car_launcher/extra'), (
      c,
    ) async {
      if (c.method == 'playQueue') {
        final a = c.arguments as Map;
        played.add([
          for (final i in (a.values.whereType<List>().first))
            (i as Map)['title'] as String,
        ]);
      }
      return null;
    });
    m.setMockStreamHandler(
      const EventChannel('car_launcher/media'),
      MockStreamHandler.inline(
        onListen: (_, sink) => sink.success({
          'access': true,
          'active': true,
          'title': 'Station 2',
          'artist': 'Internet radio',
          'playing': true,
        }),
      ),
    );
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          fontFamily: 'Roboto',
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF0B0F17),
        ),
        home: const MediaScreen(tab: MediaTab.radio),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('ten stations a page, the arrows turn it', (t) async {
    await open(t);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/media_radio.png'),
    );
    expect(find.text('Station 1'), findsOneWidget);
    expect(find.text('Station 10'), findsOneWidget);
    expect(find.text('Station 11'), findsNothing);
    await t.tap(find.byTooltip('Next page'));
    await t.pumpAndSettle();
    expect(find.text('Station 10'), findsNothing);
    expect(find.text('Station 11'), findsOneWidget);
    await t.drag(find.byType(PageView), const Offset(-600, 0));
    await t.pumpAndSettle();
    expect(find.text('Station 23'), findsOneWidget);
    await t.tap(find.byTooltip('Next page')); // the last page: nothing
    await t.pumpAndSettle();
    expect(find.text('Station 23'), findsOneWidget);
    await t.tap(find.byTooltip('Previous page'));
    await t.pumpAndSettle();
    expect(find.text('Station 11'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('opens on favourites, the country is one tap away', (t) async {
    await open(t, favourites: ['Mine', 'Yours']);
    expect(find.text('Mine'), findsOneWidget);
    expect(find.text('Station 1'), findsNothing);
    await t.tap(find.text('Mine'));
    expect(played.single, ['Mine', 'Yours']);
    await t.tap(find.text('Sri Lanka'));
    await t.pumpAndSettle();
    expect(find.text('Station 1'), findsOneWidget);
    await t.tap(find.text('Sri Lanka'));
    await t.pumpAndSettle();
    await t.tap(find.text('India'));
    await t.pumpAndSettle();
    expect(asked.last['countrycode'], 'IN');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the star keeps a station, without playing it', (t) async {
    await open(t);
    await t.tap(find.byTooltip('Add to favourites').first);
    await t.pumpAndSettle();
    expect(RadioService.favourites.single.name, 'Station 1');
    expect(played, isEmpty);
    await t.tap(find.text('Favourites'));
    await t.pumpAndSettle();
    expect(find.text('Station 1'), findsOneWidget);
    await t.tap(find.byTooltip('Remove from favourites'));
    await t.pumpAndSettle();
    expect(find.textContaining('Tap the star'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a search from favourites shows what it found', (t) async {
    await open(t, favourites: ['Mine']);
    await t.enterText(find.byType(TextField), 'hiru');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    expect(asked.last['name'], 'hiru');
    expect(find.text('Station 1'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('only the playing station is marked', (t) async {
    await open(t);
    expect(
      find.descendant(
        of: find.byType(PageView),
        matching: find.byIcon(Icons.graphic_eq_rounded),
      ),
      findsOneWidget,
    );
    await t.pumpWidget(const SizedBox());
  });

  for (final size in const [
    Size(1280, 720),
    Size(1024, 600),
    Size(800, 480),
    Size(800, 1280),
  ]) {
    testWidgets('fits $size, also with the keyboard open', (t) async {
      await open(t, size: size, stations: 80);
      expect(t.takeException(), isNull);
      expect(find.text('Station 1'), findsOneWidget);
      t.view.viewInsets = FakeViewPadding(bottom: size.height * 0.5);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}
