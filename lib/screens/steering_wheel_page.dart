import 'dart:async';

import 'package:flutter/material.dart';

import '../services/native_bridge.dart';
import '../services/settings.dart';
import '../services/wheel_bridge.dart';
import '../services/wheel_buttons.dart';
import '../widgets/dash_card.dart';
import 'apps_screen.dart';
import 'head_unit_log_screen.dart';
import 'settings_screen.dart';

const _bold = TextStyle(fontSize: 18, fontWeight: FontWeight.w600);

/// Settings → Steering wheel: press a button, choose what it does.
class SteeringWheelPage extends StatefulWidget {
  const SteeringWheelPage({super.key});

  @override
  State<SteeringWheelPage> createState() => _SteeringWheelPageState();
}

class _SteeringWheelPageState extends State<SteeringWheelPage>
    with WidgetsBindingObserver {
  /// Null until Android has answered.
  bool? _enabled;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from Android's settings: the permission may be on now.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final on = await WheelBridge.enabled();
    if (mounted) setState(() => _enabled = on);
  }

  Future<void> _add() async {
    final key = await showDialog<(String, String)>(
      context: context,
      builder: (_) => const _PressDialog(),
    );
    if (key == null || !mounted) return;
    final known = AppSettings.instance.wheelButtons
        .where((b) => b.id == key.$1)
        .firstOrNull;
    await _edit(known ?? WheelButton(key.$1, key.$2), received: true);
  }

  Future<void> _edit(WheelButton button, {bool received = false}) async {
    final saved = await showDialog<WheelButton>(
      context: context,
      builder: (_) => _ActionDialog(button, received: received),
    );
    if (saved == null) return;
    final list = AppSettings.instance.wheelButtons;
    final i = list.indexWhere((b) => b.id == saved.id);
    i < 0 ? list.add(saved) : list[i] = saved;
    AppSettings.instance.wheelButtons = list;
  }

  void _remove(WheelButton button) => AppSettings.instance.wheelButtons = [
    for (final b in AppSettings.instance.wheelButtons)
      if (b.id != button.id) b,
  ];

  @override
  Widget build(BuildContext context) {
    final buttons = AppSettings.instance.wheelButtons;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_enabled == false)
          SettingsGroup('Other apps', [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.info_outline_rounded, color: accent),
              title: const Text(
                'Buttons only work on the launcher screens',
                style: _bold,
              ),
              subtitle: const Text(
                'Turn on the permission to use them over Maps and other apps',
              ),
              trailing: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: accent),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const _PermissionDialog(),
                ),
                child: const Text('Turn on'),
              ),
            ),
          ]),
        SettingsGroup('Your buttons', [
          if (buttons.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(
                'No buttons yet. Every steering wheel button works as it '
                'normally does until you add it here.',
                style: TextStyle(fontSize: 17, color: muted),
              ),
            )
          else ...[
            _row(
              Text('Button', style: TextStyle(color: muted)),
              Text('Press', style: TextStyle(color: muted)),
              Text('Hold', style: TextStyle(color: muted)),
              null,
            ),
            for (final b in buttons)
              InkWell(
                onTap: () => _edit(b),
                child: _row(
                  Text(b.name, style: _bold),
                  Text(
                    wheelActionLabel(b.press),
                    style: const TextStyle(fontSize: 17),
                  ),
                  Text(
                    wheelActionLabel(b.hold),
                    style: const TextStyle(fontSize: 17),
                  ),
                  IconButton(
                    tooltip: 'Remove ${b.name}',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => _remove(b),
                  ),
                ),
              ),
          ],
        ]),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: accent,
            padding: const EdgeInsets.all(18),
          ),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add button', style: TextStyle(fontSize: 17)),
          onPressed: _add,
        ),
        const SizedBox(height: 20),
        SettingsLink(
          Icons.receipt_long_outlined,
          'Head unit log',
          'A button does nothing? See what reaches the launcher when you press it',
          () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const HeadUnitLogScreen()),
          ),
        ),
      ],
    );
  }

  Widget _row(Widget name, Widget press, Widget hold, Widget? end) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(flex: 4, child: name),
        Expanded(flex: 5, child: press),
        Expanded(flex: 5, child: hold),
        SizedBox(width: 48, child: end),
      ],
    ),
  );
}

/// Waits for a steering wheel button. Returns its id and name.
class _PressDialog extends StatefulWidget {
  const _PressDialog();

  @override
  State<_PressDialog> createState() => _PressDialogState();
}

class _PressDialogState extends State<_PressDialog> {
  Timer? _giveUp;
  bool _nothing = false;

  @override
  void initState() {
    super.initState();
    _wait();
  }

  void _wait() {
    _nothing = false;
    _giveUp = Timer(const Duration(seconds: 10), () {
      WheelBridge.stopLearning();
      setState(() => _nothing = true);
    });
    WheelBridge.learn((id, name) {
      // Once only: a second press must not close the next screen.
      WheelBridge.stopLearning();
      _giveUp?.cancel();
      if (mounted) Navigator.pop(context, (id, name));
    });
  }

  @override
  void dispose() {
    _giveUp?.cancel();
    // However the dialog closes, buttons go back to normal.
    WheelBridge.stopLearning();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      _nothing ? 'No button received' : 'Press a button on the steering wheel',
    ),
    content: SizedBox(
      width: 480,
      child: _nothing
          ? const Text(
              'Your car player may be handling the steering wheel itself. '
              'Open its "Steering wheel" or "Key learning" app, set the '
              'button there, then try again.',
              style: TextStyle(fontSize: 17),
            )
          : const Row(
              children: [
                SizedBox.square(
                  dimension: 28,
                  child: CircularProgressIndicator(),
                ),
                SizedBox(width: 18),
                Text('Waiting for a press…', style: TextStyle(fontSize: 17)),
              ],
            ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(_nothing ? 'Close' : 'Cancel'),
      ),
      if (_nothing)
        FilledButton(
          onPressed: () => setState(_wait),
          child: const Text('Try again'),
        ),
    ],
  );
}

/// Chooses what a press and a hold do. Returns the changed button.
class _ActionDialog extends StatefulWidget {
  const _ActionDialog(this.button, {required this.received});

  final WheelButton button;

  /// Just pressed, so say that the launcher noticed it.
  final bool received;

  @override
  State<_ActionDialog> createState() => _ActionDialogState();
}

class _ActionDialogState extends State<_ActionDialog> {
  late String? _press = widget.button.press;
  late String? _hold = widget.button.hold;
  bool _onHold = false;

  String? get _current => _onHold ? _hold : _press;

  /// Choosing the same action again clears it.
  void _choose(String action) => setState(() {
    final v = _current == action ? null : action;
    _onHold ? _hold = v : _press = v;
  });

  Future<void> _chooseApp() async {
    final package = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const AppsScreen(pickMode: true)),
    );
    if (package == null || !mounted) return;
    final label = NativeBridge.findApp(package)?.label ?? package;
    setState(() {
      final v = wheelAppAction(package, label);
      _onHold ? _hold = v : _press = v;
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = wheelApp(_current);
    final groups = <String, List<WheelAction>>{};
    for (final a in WheelAction.values) {
      (groups[a.group] ??= []).add(a);
    }
    final name = widget.button.name;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 12),
      title: Text(widget.received ? 'Button received: $name' : name),
      content: SizedBox(
        width: 720,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _slot('Press', _press, !_onHold, false),
                const SizedBox(width: 10),
                _slot('Hold (optional)', _hold, _onHold, true),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final MapEntry(key: group, value: actions)
                        in groups.entries) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 14, bottom: 8),
                        child: CardLabel(group),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final a in actions)
                            _chip(
                              a.label,
                              a.icon,
                              _current == a.name,
                              () => _choose(a.name),
                            ),
                          if (group == 'Go to')
                            _chip(
                              app == null ? 'Choose an app…' : app.$2,
                              Icons.apps_rounded,
                              app != null,
                              _chooseApp,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _press == null && _hold == null
              ? null
              : () => Navigator.pop(
                  context,
                  WheelButton(
                    widget.button.id,
                    name,
                    press: _press,
                    hold: _hold,
                  ),
                ),
          child: const Text('Save'),
        ),
      ],
    );
  }

  Widget _slot(String title, String? action, bool active, bool hold) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Material(
        color: cs.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: active ? accent : Colors.transparent,
            width: 2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => _onHold = hold),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: _bold),
                Text(
                  action == null ? 'Nothing chosen' : wheelActionLabel(action),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _chip(String label, IconData icon, bool on, VoidCallback onTap) =>
      ChoiceChip(
        showCheckmark: false,
        avatar: Icon(icon, size: 20, color: on ? Colors.black : null),
        label: Text(
          label,
          style: TextStyle(fontSize: 16, color: on ? Colors.black : null),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        selectedColor: accent,
        selected: on,
        onSelected: (_) => onTap(),
      );
}

class _PermissionDialog extends StatelessWidget {
  const _PermissionDialog();

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Use wheel buttons in every app'),
    content: const SizedBox(
      width: 560,
      child: Text(
        'Android calls this an accessibility permission. The launcher uses it '
        'only to notice button presses. It doesn\'t read what\'s on your '
        'screen.\n\n'
        'On the next page, open "Car Launcher steering wheel buttons" and '
        'turn it on.\n\n'
        'If Android won\'t let you (Android 13 or later), open App info, tap '
        'the menu in the corner and choose "Allow restricted settings" first.',
        style: TextStyle(fontSize: 17),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => NativeBridge.appInfo('lk.codezync.car_launcher'),
        child: const Text('App info'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Not now'),
      ),
      FilledButton(
        onPressed: () async {
          final messenger = ScaffoldMessenger.maybeOf(context);
          Navigator.pop(context);
          if (await WheelBridge.openSettings()) return;
          messenger?.showSnackBar(
            const SnackBar(
              content: Text(
                'This car player has no accessibility settings',
                style: TextStyle(fontSize: 18),
              ),
            ),
          );
        },
        child: const Text('Open Android settings'),
      ),
    ],
  );
}
