import 'package:flutter/material.dart';

import '../services/headlights.dart';
import '../services/sense_bridge.dart';
import '../services/settings.dart';

/// Learns which of the head unit's values follows the headlights, by asking
/// the driver to switch them off and on twice.
class HeadlightsSetup extends StatefulWidget {
  const HeadlightsSetup({super.key});

  @override
  State<HeadlightsSetup> createState() => _HeadlightsSetupState();
}

class _HeadlightsSetupState extends State<HeadlightsSetup> {
  final _readings = <Map<String, String>>[];
  bool _busy = false;
  bool _failed = false;
  LightSignal? _found;

  Future<void> _next() async {
    setState(() => _busy = true);
    // Some units react to the lights only after a moment.
    await Future<void>.delayed(const Duration(seconds: 2));
    Map<String, String> r;
    try {
      r = await Sense.signals();
    } catch (_) {
      r = {};
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _readings.add(r);
      if (_readings.length < 4) return;
      _found = findLightSignal(_readings);
      _failed = _found == null;
      if (_found != null) AppSettings.instance.lightSignal = _found;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final step = _readings.length;
    final wantOn = step.isOdd;
    final done = step >= 4;
    return AlertDialog(
      title: Text(
        _failed
            ? 'No signal found'
            : done
            ? 'Found it'
            : 'Step ${step + 1} of 4',
      ),
      scrollable: true,
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_failed)
              const Text(
                'Nothing this head unit shares with apps followed the lights. '
                'On many units the illumination wire isn\'t connected, or the '
                'maker keeps it private. The dusk reminder still works by the '
                'time of sunset.',
              )
            else if (done) ...[
              const Text(
                'The launcher can now tell when the headlights are on.',
              ),
              const SizedBox(height: 8),
              Text(
                '${_found!.key}: ${_found!.on} on, ${_found!.off} off',
                style: t.bodySmall?.copyWith(fontFamily: 'monospace'),
              ),
            ] else ...[
              Text(
                wantOn
                    ? 'Switch the headlights ON'
                    : 'Switch the headlights OFF',
                style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const Text(
                'Do this parked, with the ignition on. Use the low beam, not '
                '"auto", and don\'t touch anything else in between.',
              ),
            ],
            if (_busy)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: LinearProgressIndicator(),
              ),
          ],
        ),
      ),
      actions: [
        if (!done)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        if (_failed)
          TextButton(
            onPressed: () => setState(() {
              _readings.clear();
              _failed = false;
            }),
            child: const Text('Try again'),
          ),
        FilledButton(
          onPressed: _busy
              ? null
              : done
              ? () => Navigator.pop(context)
              : _next,
          child: Text(
            done
                ? 'Done'
                : wantOn
                ? 'They\'re on'
                : 'They\'re off',
          ),
        ),
      ],
    );
  }
}
