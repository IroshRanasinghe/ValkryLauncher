import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../services/extra_bridge.dart';
import '../services/more_bridge.dart';
import '../services/wheel_bridge.dart';
import '../widgets/dash_card.dart';

/// Settings → Help → Head unit log. Shows, as it happens, which steering
/// wheel buttons and unit messages reach the launcher, and what each camera
/// does when the launcher opens it. While it is open the wheel buttons only
/// show here: they don't do their usual job.
class HeadUnitLogScreen extends StatefulWidget {
  const HeadUnitLogScreen({super.key});

  @override
  State<HeadUnitLogScreen> createState() => _HeadUnitLogScreenState();
}

class _HeadUnitLogScreenState extends State<HeadUnitLogScreen> {
  /// Newest first.
  List<String> _lines = const [];
  String? _unit;
  bool _testing = false;
  StreamSubscription<String>? _live;

  @override
  void initState() {
    super.initState();
    // Every wheel press comes here instead of doing its job.
    WheelBridge.learn((_, _) {});
    _live = Extra.unitLog.listen(_add, onError: (Object _) {});
    _load();
  }

  @override
  void dispose() {
    _live?.cancel();
    WheelBridge.stopLearning();
    super.dispose();
  }

  Future<void> _load() async {
    final heard = await Extra.unitHeard();
    final unit = await Extra.unitReport().catchError((Object _) => null);
    if (!mounted) return;
    setState(() {
      _lines = heard.reversed.toList();
      _unit = unit ?? 'Unreadable on this unit';
    });
  }

  /// A line counted up (×2, ×3) takes the place of the one before it.
  void _add(String line) {
    if (!mounted) return;
    setState(() {
      final same = _lines.isNotEmpty && _what(_lines.first) == _what(line);
      _lines = [line, ...same ? _lines.skip(1) : _lines];
    });
  }

  /// [line] without its time ("12-18 10:00:00 ") and count.
  static String _what(String line) => line
      .replaceFirst(RegExp(r'^\S+ \S+ '), '')
      .replaceFirst(RegExp(r' ×\d+$'), '');

  Future<void> _testCameras() async {
    setState(() => _testing = true);
    // What the camera screens use, next to what Android has.
    String seen;
    try {
      final cams = await availableCameras();
      seen = cams.isEmpty
          ? 'none'
          : cams.map((c) => '${c.name} (${c.lensDirection.name})').join(', ');
    } catch (e) {
      seen = 'unreadable ($e)';
    }
    await Extra.unitNote(
      'camera test: the launcher\'s camera screens see $seen',
    );
    await Extra.unitCameraTest();
    if (mounted) setState(() => _testing = false);
  }

  Future<void> _clear() async {
    await Extra.unitClear();
    if (mounted) setState(() => _lines = const []);
  }

  Future<void> _share() async {
    final messenger = ScaffoldMessenger.of(context);
    final text = [
      'Car Launcher head unit log',
      '',
      ..._lines.reversed,
      '',
      'This unit:',
      _unit ?? '',
    ].join('\n');
    if (!await More.share(text)) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No app here can send it')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    const mono = TextStyle(fontFamily: 'monospace', fontSize: 16, height: 1.4);
    // A wheel Back button is for testing here too: only the arrow on the
    // screen leaves. (Newer Android sends Back past the key handling.)
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconButton(
                      iconSize: 30,
                      tooltip: 'Back',
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Head unit log',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const Spacer(),
                    FilledButton.icon(
                      icon: _testing
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.videocam_outlined),
                      label: const Text('Test cameras'),
                      onPressed: _testing ? null : _testCameras,
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      onPressed: _clear,
                      child: const Text('Clear'),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.send_rounded),
                      label: const Text('Share'),
                      onPressed: _share,
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 12),
                  child: Text(
                    'Press each steering wheel button: whatever reaches the '
                    'launcher shows here, and the button does nothing else '
                    'while this page is open. A button that shows nothing never '
                    'reaches Android apps. Car on and off messages show here too.',
                    style: TextStyle(color: muted, fontSize: 16),
                  ),
                ),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 3,
                        child: DashCard(
                          child: _lines.isEmpty
                              ? Center(
                                  child: Text(
                                    'Nothing yet',
                                    style: TextStyle(
                                      color: muted,
                                      fontSize: 18,
                                    ),
                                  ),
                                )
                              : ListView.builder(
                                  itemCount: _lines.length,
                                  itemBuilder: (_, i) =>
                                      SelectableText(_lines[i], style: mono),
                                ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        flex: 2,
                        child: DashCard(
                          child: SingleChildScrollView(
                            child: SelectableText(
                              _unit ?? 'Reading…',
                              style: mono.copyWith(fontSize: 14, color: muted),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
