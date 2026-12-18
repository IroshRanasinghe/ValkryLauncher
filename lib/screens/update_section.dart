import 'dart:async';

import 'package:flutter/material.dart';

import '../services/app_update.dart';
import '../services/settings.dart';
import '../widgets/dash_card.dart';
import 'settings_screen.dart';

/// Shows "Install from file" and "Update link" in Settings. Off: customers
/// get updates through the link built in by tool/release.sh.
const _showManualUpdate = false;

/// Settings → App → Updates: this version and check online. Install from a
/// file and the update link are behind [_showManualUpdate].
class UpdateSection extends StatefulWidget {
  const UpdateSection({super.key});

  @override
  State<UpdateSection> createState() => _UpdateSectionState();
}

class _UpdateSectionState extends State<UpdateSection> {
  InstalledApp? _app;
  StreamSubscription<(bool, String?)>? _results;

  @override
  void initState() {
    super.initState();
    AppUpdate.installed().then((a) {
      if (mounted) setState(() => _app = a);
    }, onError: (_) {});
    _results = AppUpdate.installResults.listen((r) {
      if (!mounted || r.$1) return;
      _say(
        r.$2 == null || r.$2!.isEmpty
            ? 'The update wasn\'t installed'
            : 'The update wasn\'t installed: ${r.$2}',
      );
    });
    // Opened from the home screen's "Update to …" pill.
    if (UpdateWatch.installRequested) {
      UpdateWatch.installRequested = false;
      final link = AppSettings.instance.updateUrl;
      if (link.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _check(link);
        });
      }
    }
  }

  @override
  void dispose() {
    _results?.cancel();
    super.dispose();
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final link = s.updateUrl;
    return SettingsGroup('Updates', [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.info_outline_rounded, color: accent),
        title: const Text(
          'This version',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        trailing: Text(
          _app?.label ?? '…',
          style: TextStyle(fontSize: 17, color: accent),
        ),
      ),
      SettingsLink(
        Icons.system_update_rounded,
        'Check for updates',
        link.isEmpty
            ? (_showManualUpdate
                  ? 'Add the update link below first'
                  : 'Not set up in this copy')
            : UpdateWatch.available.value != null
            ? 'Version ${UpdateWatch.available.value!.versionName} is ready'
            : 'Downloads and installs a newer version',
        () {
          if (link.isNotEmpty) {
            _check(link);
          } else if (_showManualUpdate) {
            _editLink();
          } else {
            _say('Online updates aren\'t set up in this copy');
          }
        },
      ),
      if (_showManualUpdate)
        SettingsLink(
          Icons.usb_rounded,
          'Install from file',
          'Pick a Car Launcher APK on a USB drive or this unit',
          _fromFile,
        ),
      if (link.isNotEmpty)
        SettingsSwitch(
          title: 'Check automatically',
          subtitle: 'Looks once a day and tells you on the home screen',
          value: s.autoUpdateCheck,
          onChanged: (v) => s.autoUpdateCheck = v,
        ),
      // The link is built into copies made with tool/release.sh; it can only
      // be typed in on copies without one.
      if (_showManualUpdate && AppSettings.builtInUpdateUrl.isEmpty)
        SettingsLink(
          Icons.link_rounded,
          'Update link',
          link.isEmpty ? 'Not set' : link,
          _editLink,
        ),
    ]);
  }

  Future<void> _editLink() async {
    final c = TextEditingController(text: AppSettings.instance.updateUrl);
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Update link'),
        content: SizedBox(
          width: 560,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'The address of update.json, the file made with each new '
                'release. For a GitHub release use '
                'https://github.com/<you>/<repo>/releases/latest/download/update.json',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: c,
                autofocus: true,
                keyboardType: TextInputType.url,
                style: const TextStyle(fontSize: 18),
                decoration: const InputDecoration(
                  hintText: 'https://…/update.json',
                ),
                onSubmitted: (v) => Navigator.pop(d, v),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, c.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (v == null) return;
    final t = v.trim();
    final uri = Uri.tryParse(t);
    if (t.isNotEmpty &&
        (uri == null || !uri.isScheme('https') && !uri.isScheme('http'))) {
      _say('That isn\'t a web link');
      return;
    }
    AppSettings.instance.updateUrl = t;
  }

  Future<void> _check(String link) async {
    final checking = _busy('Checking for updates…');
    AvailableUpdate? u;
    try {
      u = await AppUpdate.check(link, app: _app);
    } catch (e) {
      checking();
      _say('Couldn\'t check for updates. Check the internet and try again.');
      return;
    }
    checking();
    if (!mounted) return;
    if (u == null) {
      _say('You have the latest version (${_app?.label ?? ''})');
      return;
    }
    final go = await _confirm(
      'Version ${u.versionName} is ready',
      [
        'You have ${_app?.label ?? 'an older version'}.',
        if (u.notes.isNotEmpty) u.notes,
        'Car Launcher restarts after updating. Your settings stay.',
      ].join('\n\n'),
      'Download and install',
    );
    if (go != true || !await _allow()) return;

    final progress = ValueNotifier<double?>(null);
    final close = _busy('Downloading…', progress: progress);
    String path;
    try {
      path = await AppUpdate.download(u, (p) => progress.value = p, app: _app);
    } catch (e) {
      close();
      _say('The download didn\'t finish. Try again.');
      return;
    }
    close();
    await _installChecked(path);
  }

  Future<void> _fromFile() async {
    final path = await AppUpdate.pickApk();
    if (path == null || !mounted) return;
    final apk = await AppUpdate.read(path);
    if (!mounted) return;
    if (apk == null || apk.packageName != AppUpdate.packageName) {
      _say('That file isn\'t a Car Launcher APK');
      await AppUpdate.deleteFile(path);
      return;
    }
    final now = _app?.build ?? 0;
    final older = apk.build < now;
    final go = await _confirm(
      'Install version ${apk.versionName} (build ${apk.build})?',
      [
        'You have ${_app?.label ?? 'this launcher'}.',
        if (older)
          'This file is older than what you have. Android won\'t install '
              'an older version over a newer one.',
        if (apk.build == now) 'This is the same build you have.',
        'Car Launcher restarts after installing. Your settings stay.',
      ].join('\n\n'),
      'Install',
    );
    if (go != true || !await _allow()) {
      await AppUpdate.deleteFile(path);
      return;
    }
    await _installChecked(path);
  }

  Future<void> _installChecked(String path) async {
    final apk = await AppUpdate.read(path);
    if (apk == null || apk.packageName != AppUpdate.packageName) {
      _say('The downloaded file isn\'t a Car Launcher APK');
      await AppUpdate.deleteFile(path);
      return;
    }
    try {
      await AppUpdate.install(path);
    } catch (e) {
      _say('Android couldn\'t start the install');
    }
  }

  /// Android needs "Install unknown apps" switched on for the launcher.
  Future<bool> _allow() async {
    final app = _app ?? await AppUpdate.installed();
    if (app.canInstall) return true;
    if (!mounted) return false;
    final go = await _confirm(
      'Allow installing updates',
      'Android asks once before Car Launcher can install its own updates. '
          'On the next screen, turn on "Allow from this source", then come back.',
      'Open Android settings',
    );
    if (go != true) return false;
    final ok = await AppUpdate.allowInstalls();
    _app = await AppUpdate.installed();
    if (!ok) _say('Installing updates is still off');
    return ok;
  }

  Future<bool?> _confirm(String title, String body, String action) =>
      showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(title),
          content: SizedBox(width: 520, child: Text(body)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Not now'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: Text(action),
            ),
          ],
        ),
      );

  /// A small progress dialog; call the returned function to close it.
  VoidCallback _busy(String text, {ValueNotifier<double?>? progress}) {
    final nav = Navigator.of(context);
    var open = true;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: SizedBox(
            width: 420,
            child: ValueListenableBuilder<double?>(
              valueListenable: progress ?? ValueNotifier(null),
              builder: (_, p, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p == null ? text : '$text ${(p * 100).round()}%',
                    style: const TextStyle(fontSize: 18),
                  ),
                  const SizedBox(height: 16),
                  LinearProgressIndicator(value: p),
                ],
              ),
            ),
          ),
        ),
      ),
    ).whenComplete(() => open = false);
    return () {
      if (open) nav.pop();
      open = false;
    };
  }
}
