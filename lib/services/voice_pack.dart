import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'settings.dart';
import 'welcome_voice.dart';

/// One voice as offered for download (voice.json).
class OfferedPack {
  const OfferedPack(this.file, this.bytes, this.sha256);

  final String file;
  final int bytes;
  final String sha256;
}

/// What voice.json lists: a version, and a download per voice.
class PackList {
  const PackList(this.version, this.packs);

  final int version;
  final Map<String, OfferedPack> packs;

  static PackList? parse(String body) {
    try {
      final m = jsonDecode(body) as Map<String, dynamic>;
      final packs = <String, OfferedPack>{};
      for (final e in (m['packs'] as Map<String, dynamic>).entries) {
        final p = e.value as Map<String, dynamic>;
        packs[e.key] = OfferedPack(
          p['file'] as String,
          (p['bytes'] as num).toInt(),
          p['sha256'] as String,
        );
      }
      return PackList((m['version'] as num).toInt(), packs);
    } catch (_) {
      return null;
    }
  }
}

/// The welcome voice's recordings, downloaded once per voice and kept on the
/// player, so the welcome works without internet afterwards.
///
/// They are published as a GitHub release of the launcher's repository,
/// tagged "voice" (tool/voice/publish_voice.sh). That release is a
/// pre-release, so it never becomes the "latest" the app updates come from.
class VoicePack {
  VoicePack._();

  static const listUrl =
      'https://github.com/IroshRanasinghe/ValkryLauncher/releases/download/'
      'voice/voice.json';

  static const _channel = MethodChannel('car_launcher/voice');

  /// 0–1 while a download runs (null inside: size not known yet).
  static final progress = ValueNotifier<double?>(null);

  /// The voice being downloaded, or null.
  static final downloading = ValueNotifier<WelcomeSpeaker?>(null);
  static bool get busy => _running != null;

  /// What went wrong last time, or a note that it is up to date.
  static final note = ValueNotifier<String?>(null);

  static Future<bool>? _running;
  static String? _dir;

  @visibleForTesting
  static http.Client Function() client = http.Client.new;

  /// The folder the voices are unpacked into.
  static Future<String?> dir() async {
    if (_dir != null) return _dir;
    try {
      _dir = await _channel.invokeMethod<String>('voiceDir');
    } on MissingPluginException {
      return null;
    }
    return _dir;
  }

  /// The version of [speaker] on this player, or null when not downloaded.
  static int? installed(WelcomeSpeaker speaker) =>
      AppSettings.instance.voicePackVersion(speaker.name);

  /// Bytes of [speaker] on this player.
  static int? size(WelcomeSpeaker speaker) =>
      AppSettings.instance.voicePackBytes(speaker.name);

  /// The voice to play, when it is on this player.
  static Future<String?> folder(WelcomeSpeaker speaker) async {
    if (installed(speaker) == null) return null;
    final d = await dir();
    return d == null ? null : '$d/${speaker.name}';
  }

  /// The voices on this player.
  static List<WelcomeSpeaker> get onPlayer => [
    for (final v in WelcomeSpeaker.values)
      if (installed(v) != null) v,
  ];

  /// Downloads the chosen voice the first time there is internet, so a car
  /// whose settings were never opened still speaks. Only once: a driver who
  /// removed the voices doesn't get them back unasked.
  static Future<void> ensure() async {
    final s = AppSettings.instance;
    if (!s.welcomeVoice && !s.spokenReminders) return;
    if (s.voiceAutoDone || onPlayer.isNotEmpty) return;
    await download(s.welcomeSpeaker);
  }

  /// Looks for newer recordings of the voices on this player and downloads
  /// them. True when each is up to date or now updated.
  static Future<bool> check() async {
    var ok = true;
    var updated = false;
    for (final v in onPlayer) {
      final before = installed(v);
      ok = await download(v, onlyIfNewer: true) && ok;
      updated = updated || installed(v) != before;
    }
    if (ok) note.value = updated ? 'Updated' : 'Up to date';
    return ok;
  }

  /// Downloads [speaker], checks it and unpacks it. One download at a time:
  /// another waits for the one running.
  static Future<bool> download(
    WelcomeSpeaker speaker, {
    bool onlyIfNewer = false,
  }) {
    final before = _running ?? Future<bool>.value(true);
    late final Future<bool> mine;
    mine = before.then((_) => _download(speaker, onlyIfNewer)).whenComplete(() {
      if (identical(_running, mine)) _running = null;
      progress.value = null;
      downloading.value = null;
    });
    return _running = mine;
  }

  /// Deletes [speaker] from this player. When it was the voice in use,
  /// another downloaded voice takes over.
  static Future<void> remove(WelcomeSpeaker speaker) async {
    final s = AppSettings.instance;
    try {
      await _channel.invokeMethod<bool>('removePack', {
        'speaker': speaker.name,
      });
    } on MissingPluginException {
      // Tests and other platforms.
    }
    s.setVoicePack(speaker.name, null, null);
    WelcomeVoice.forgetLengths();
    final left = onPlayer;
    if (s.welcomeSpeaker == speaker && left.isNotEmpty) {
      s.welcomeSpeaker = left.first;
    }
  }

  static Future<bool> _download(
    WelcomeSpeaker speaker,
    bool onlyIfNewer,
  ) async {
    final s = AppSettings.instance;
    final c = client();
    final folder = await dir();
    if (folder == null) return false;
    note.value = null;
    progress.value = 0;
    downloading.value = speaker;
    final zip = File('$folder/${speaker.name}.zip');
    try {
      final listed = await c.get(Uri.parse(listUrl));
      if (listed.statusCode != 200) {
        throw HttpException('The voice list answered ${listed.statusCode}');
      }
      final list = PackList.parse(listed.body);
      final pack = list?.packs[speaker.name];
      if (list == null || pack == null) {
        throw const FormatException('This voice is not offered');
      }
      final have = installed(speaker);
      if (onlyIfNewer && have != null && have >= list.version) return true;
      final r = await c.send(
        http.Request('GET', Uri.parse(listUrl).resolve(pack.file)),
      );
      if (r.statusCode != 200) {
        throw HttpException('The download answered ${r.statusCode}');
      }
      await zip.parent.create(recursive: true);
      final sink = zip.openWrite();
      final hash = AccumulatorSink<Digest>();
      final hasher = sha256.startChunkedConversion(hash);
      var got = 0;
      try {
        await for (final chunk in r.stream) {
          sink.add(chunk);
          hasher.add(chunk);
          got += chunk.length;
          progress.value = pack.bytes > 0 ? got / pack.bytes : null;
        }
      } finally {
        await sink.close();
        hasher.close();
      }
      if ('${hash.events.single}' != pack.sha256) {
        throw const FormatException('The download was damaged');
      }
      final ok = await _channel.invokeMethod<bool>('installPack', {
        'zip': zip.path,
        'speaker': speaker.name,
      });
      if (ok != true) throw const FormatException('Could not unpack it');
      s.setVoicePack(speaker.name, list.version, pack.bytes);
      s.voiceAutoDone = true;
      WelcomeVoice.forgetLengths();
      return true;
    } on SocketException {
      note.value = 'No internet: try again when online';
    } on http.ClientException {
      note.value = 'No internet: try again when online';
    } on Exception catch (e) {
      note.value = 'Could not download: $e';
    } finally {
      c.close();
      if (zip.existsSync()) zip.deleteSync();
    }
    return false;
  }
}

/// Collects what a chunked conversion produces (here: the one digest).
class AccumulatorSink<T> implements Sink<T> {
  final events = <T>[];

  @override
  void add(T event) => events.add(event);

  @override
  void close() {}
}
