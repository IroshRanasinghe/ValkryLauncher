import 'package:car_launcher/services/drive_tracker.dart';
import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/widgets/youtube_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakePage implements YoutubePage {
  bool closed = false;
  @override
  final ValueNotifier<bool> failed = ValueNotifier(false);
  @override
  Widget get view => const Text('VIDEO');
  @override
  Future<void> back() async {}
  @override
  Future<String?> close() async {
    closed = true;
    return 'https://m.youtube.com/watch?v=abc&t=42s';
  }
}

void main() {
  late List<String> opened;
  late List<_FakePage> pages;

  Future<void> show(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.load();
    DriveTracker.instance.setObdSpeed(0);
    opened = [];
    pages = [];
    YoutubeCard.opener = (url) async {
      opened.add(url);
      pages.add(_FakePage());
      return pages.last;
    };
    await t.pumpWidget(const MaterialApp(home: YoutubeCard()));
  }

  testWidgets('loads only when tapped, and the close button closes it', (
    t,
  ) async {
    await show(t);
    expect(opened, isEmpty);
    await t.tap(find.text('YouTube'));
    await t.pump();
    expect(opened, [youtubeHome]);
    expect(find.text('VIDEO'), findsOneWidget);
    expect(YoutubeCard.isOpen, isTrue);

    await t.tap(find.byTooltip('Close YouTube'));
    await t.pump();
    expect(pages.single.closed, isTrue);
    expect(YoutubeCard.isOpen, isFalse);
    await t.tap(find.text('YouTube'));
    await t.pump();
    expect(opened.last, youtubeHome);
  });

  testWidgets('driving off closes the video; it carries on when parked', (
    t,
  ) async {
    await show(t);
    await t.tap(find.text('YouTube'));
    await t.pump();
    DriveTracker.instance.setObdSpeed(20);
    await t.pump();
    expect(find.text('VIDEO'), findsNothing);
    expect(find.text('Video is off while driving'), findsOneWidget);
    expect(pages.single.closed, isTrue);

    DriveTracker.instance.setObdSpeed(0);
    await t.pump();
    expect(opened, hasLength(1)); // never starts by itself
    await t.tap(find.text('Tap to carry on watching'));
    await t.pump();
    expect(opened.last, contains('t=42s'));
  });

  testWidgets('another app or another layout closes it', (t) async {
    await show(t);
    await t.tap(find.text('YouTube'));
    await t.pump();
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    expect(pages.single.closed, isTrue);
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await t.pump();
    await t.tap(find.text('YouTube'));
    await t.pump();
    await t.pumpWidget(const SizedBox());
    expect(pages.last.closed, isTrue);
    expect(YoutubeCard.isOpen, isFalse);
  });

  testWidgets('says so when the head unit has no WebView', (t) async {
    await show(t);
    YoutubeCard.opener = (_) => Future.error('no WebView');
    await t.tap(find.text('YouTube'));
    await t.pump();
    expect(find.text('YouTube can\'t open here'), findsOneWidget);
    expect(YoutubeCard.isOpen, isFalse);
  });

  test('only YouTube and Google pages open', () {
    expect(youtubeAllows('https://m.youtube.com/watch?v=a'), isTrue);
    expect(youtubeAllows('https://consent.youtube.com/'), isTrue);
    expect(youtubeAllows('https://notyoutube.com/'), isFalse);
    expect(youtubeAllows('https://youtube.com.evil.io/'), isFalse);
    expect(youtubeAllows('intent://www.youtube.com/#Intent;end'), isFalse);
    expect(youtubeAllows('vnd.youtube:abc'), isFalse);
  });

  test('resume keeps the video and adds the time', () {
    expect(
      youtubeResume('https://m.youtube.com/watch?v=a', 65.4),
      'https://m.youtube.com/watch?v=a&t=65s',
    );
    expect(youtubeResume(youtubeHome, 65), youtubeHome);
  });
}
