import 'dart:convert';
import 'dart:io';

import 'package:car_launcher/services/settings.dart';
import 'package:car_launcher/services/voice_pack.dart';
import 'package:car_launcher/services/welcome_voice.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('car_launcher/voice');
  late Directory dir;
  late List<MethodCall> calls;

  final zip = utf8.encode('pretend zip');
  String list({String? sum, int version = 7}) => jsonEncode({
    'version': version,
    'packs': {
      'woman': {
        'file': 'voice-woman.zip',
        'bytes': zip.length,
        'sha256': sum ?? '${sha256.convert(zip)}',
      },
    },
  });

  void serve(String voiceJson, {bool offline = false}) {
    VoicePack.client = () => MockClient((r) async {
      if (offline) throw http.ClientException('offline');
      if (r.url.path.endsWith('voice.json')) {
        return http.Response(voiceJson, 200);
      }
      if (r.url.path.endsWith('voice-woman.zip')) {
        return http.Response.bytes(zip, 200);
      }
      return http.Response('', 404);
    });
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.load();
    dir = Directory.systemTemp.createTempSync('voice');
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return switch (call.method) {
            'voiceDir' => dir.path,
            'installPack' => true,
            'removePack' => true,
            _ => null,
          };
        });
  });

  tearDown(() => dir.deleteSync(recursive: true));

  test('the list of downloads', () {
    final l = PackList.parse(list())!;
    expect(l.version, 7);
    expect(l.packs['woman']!.file, 'voice-woman.zip');
    expect(PackList.parse('not json'), isNull);
  });

  test('downloads, checks and unpacks the voice', () async {
    serve(list());
    expect(VoicePack.installed(WelcomeSpeaker.woman), isNull);
    expect(await VoicePack.download(WelcomeSpeaker.woman), isTrue);
    expect(VoicePack.installed(WelcomeSpeaker.woman), 7);
    final install = calls.firstWhere((c) => c.method == 'installPack');
    expect(install.arguments['speaker'], 'woman');
    expect(await VoicePack.folder(WelcomeSpeaker.woman), '${dir.path}/woman');
  });

  test('a damaged download is not kept', () async {
    serve(list(sum: 'abc'));
    expect(await VoicePack.download(WelcomeSpeaker.woman), isFalse);
    expect(VoicePack.installed(WelcomeSpeaker.woman), isNull);
    expect(VoicePack.note.value, contains('damaged'));
    expect(calls.any((c) => c.method == 'installPack'), isFalse);
    expect(File('${dir.path}/woman.zip').existsSync(), isFalse);
  });

  test('no internet: says so, nothing changes', () async {
    serve(list(), offline: true);
    expect(await VoicePack.download(WelcomeSpeaker.woman), isFalse);
    expect(VoicePack.note.value, contains('No internet'));
  });

  test('checking again only downloads a newer recording', () async {
    serve(list());
    await VoicePack.download(WelcomeSpeaker.woman);
    calls.clear();
    expect(await VoicePack.check(), isTrue);
    expect(VoicePack.note.value, 'Up to date');
    expect(calls.any((c) => c.method == 'installPack'), isFalse);
    serve(list(version: 8));
    expect(await VoicePack.check(), isTrue);
    expect(VoicePack.installed(WelcomeSpeaker.woman), 8);
  });

  test('both voices can stay on the player', () async {
    AppSettings.instance.setVoicePack('man', 3, 100);
    serve(list());
    await VoicePack.download(WelcomeSpeaker.woman);
    expect(VoicePack.onPlayer, [WelcomeSpeaker.woman, WelcomeSpeaker.man]);
    expect(calls.any((c) => c.method == 'removePack'), isFalse);
  });

  test('removing a voice deletes it; the other takes over', () async {
    final s = AppSettings.instance;
    s.setVoicePack('woman', 7, 100);
    s.setVoicePack('man', 7, 100);
    s.welcomeSpeaker = WelcomeSpeaker.woman;
    await VoicePack.remove(WelcomeSpeaker.woman);
    expect(
      calls.where((c) => c.method == 'removePack').single.arguments['speaker'],
      'woman',
    );
    expect(VoicePack.onPlayer, [WelcomeSpeaker.man]);
    expect(s.welcomeSpeaker, WelcomeSpeaker.man);
    // The last one: nothing left to speak with, the choice stays.
    await VoicePack.remove(WelcomeSpeaker.man);
    expect(VoicePack.onPlayer, isEmpty);
    expect(s.welcomeSpeaker, WelcomeSpeaker.man);
  });

  test('downloaded by itself only once, never after a removal', () async {
    serve(list());
    await VoicePack.ensure();
    expect(VoicePack.onPlayer, [WelcomeSpeaker.woman]);
    await VoicePack.remove(WelcomeSpeaker.woman);
    calls.clear();
    await VoicePack.ensure();
    expect(VoicePack.onPlayer, isEmpty);
    expect(calls.any((c) => c.method == 'installPack'), isFalse);
  });

  test('two downloads at once run one after the other', () async {
    serve(list());
    final a = VoicePack.download(WelcomeSpeaker.woman);
    final b = VoicePack.download(WelcomeSpeaker.woman, onlyIfNewer: true);
    expect(await a, isTrue);
    expect(await b, isTrue);
    expect(calls.where((c) => c.method == 'installPack'), hasLength(1));
    expect(VoicePack.busy, isFalse);
  });

  test('without the voice nothing plays, not even the chime', () async {
    serve(list(), offline: true);
    expect(await WelcomeVoice.speak(['g_hello']), 'missing');
    expect(calls.any((c) => c.method == 'speak'), isFalse);
  });
}
