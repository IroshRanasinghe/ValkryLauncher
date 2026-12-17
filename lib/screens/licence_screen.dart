import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/app_nav.dart';
import '../services/buyer_car.dart';
import '../services/car_list.dart';
import '../services/drive_notices.dart';
import '../services/extra_bridge.dart';
import '../services/licence.dart';
import '../services/licence_code.dart';
import '../services/native_bridge.dart';
import '../widgets/dash_card.dart';
import 'apps_screen.dart';
import 'settings_screen.dart';

String _days(int n) => n == 1 ? '1 day' : '$n days';

/// The unit's code and the box for its licence key. Opened from Settings
/// during the trial, and shown in place of the home screen after it. The
/// way to other apps always stays open, so nobody is stuck on it.
class LicenceScreen extends StatefulWidget {
  const LicenceScreen({super.key});

  static Future<void> open() async {
    await appNavigator.currentState?.push(
      MaterialPageRoute<void>(builder: (_) => const LicenceScreen()),
    );
  }

  /// A note on the home screen in the last two days of the trial.
  static void remind() {
    final l = Licence.instance;
    if (!l.enforced || l.licensed || l.locked || l.daysLeft > 2) return;
    DriveNotices.instance.show(
      Notice(
        id: 'trial',
        icon: Icons.key_rounded,
        title: l.trialOver
            ? 'The free trial is over'
            : 'Free trial: ${_days(l.daysLeft)} left',
        text: 'A licence key keeps the launcher on this unit.',
        action: ('Enter key', open),
      ),
    );
  }

  @override
  State<LicenceScreen> createState() => _LicenceScreenState();
}

class _LicenceScreenState extends State<LicenceScreen> {
  final _key = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  /// [car]: the buyer's car, when the key came with one.
  Future<void> _unlock([BuyerCar? car]) async {
    if (_busy) return;
    final typed = cleanCode(_key.text);
    if (typed.length != licenceKeyLength) {
      setState(
        () => _error =
            'That key doesn\'t fit: it has $licenceKeyLength characters, and '
            'this has ${typed.length}',
      );
      return;
    }
    _busy = true;
    final ok = await Licence.instance.enter(typed);
    // Before anything else: the key may already have closed this screen.
    if (ok && car != null) {
      try {
        await useBuyerCar(car);
      } catch (_) {} // only a picture: the key still counts
    }
    _busy = false;
    if (!mounted) return;
    if (!ok) {
      setState(
        () => _error =
            'That key doesn\'t fit this unit. Check each character, and that '
            'it was made for the code shown here.',
      );
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    // After the trial this screen is the home screen, which is now back.
    if (Navigator.canPop(context)) Navigator.pop(context);
  }

  /// Keys are long, so most come from a file or the clipboard. Puts one in
  /// the box and tries it.
  Future<void> _use(Future<String?> source) async {
    final text = await source;
    if (!mounted || text == null) return;
    final file = LicenceFile.read(text);
    final typed = cleanCode(file.key);
    // No more than the box can hold: this may be any file at all.
    _key.text = typed.length == licenceKeyLength ? groupCode(typed) : '';
    if (typed.length != licenceKeyLength) {
      setState(
        () => _error = 'That doesn\'t fit: there is no licence key in it',
      );
      return;
    }
    setState(() => _error = null);
    await _unlock(file.car);
  }

  Future<String?> _clipboard() async =>
      (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';

  @override
  Widget build(BuildContext context) {
    final l = Licence.instance;
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final back = !l.locked && Navigator.canPop(context);
    final title = t.headlineMedium?.copyWith(fontWeight: FontWeight.w700);
    const contact = Licence.contact;

    final code = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CardLabel('This unit\'s code'),
        const SizedBox(height: 4),
        FittedBox(
          child: Text(
            groupCode(l.unitCode),
            style: TextStyle(
              fontSize: 52,
              height: 1.15,
              fontWeight: FontWeight.w700,
              color: accent,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          contact.isEmpty
              ? 'Send this code to us on WhatsApp to buy a key for this unit.'
              : 'Send this code on WhatsApp to $contact to buy a key for '
                    'this unit.',
          style: t.bodyLarge?.copyWith(color: muted),
        ),
      ],
    );

    final entry = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CardLabel('Licence key'),
        const SizedBox(height: 10),
        Text(
          'Open the key file we sent you, from a USB stick or Downloads. You '
          'can also paste the key or type it.',
          style: t.bodyLarge?.copyWith(color: muted),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
              icon: const Icon(Icons.folder_open_rounded),
              label: const Text('Open key file'),
              onPressed: () => _use(Extra.openDocument()),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
              icon: const Icon(Icons.content_paste_rounded),
              label: const Text('Paste'),
              onPressed: () => _use(_clipboard()),
            ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _key,
          minLines: 2,
          maxLines: 5,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.done,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [_KeyFormat()],
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            hintText: 'XXXX-XXXX-XXXX-…',
            hintStyle: TextStyle(color: muted.withValues(alpha: 0.4)),
            errorText: _error,
            errorMaxLines: 3,
          ),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          onSubmitted: (_) => _unlock(),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(160, 52)),
          icon: const Icon(Icons.key_rounded),
          label: const Text('Unlock', style: TextStyle(fontSize: 18)),
          onPressed: _unlock,
        ),
      ],
    );

    // Under the code, where there is room for it even on a 480-high screen.
    final waysOut = Wrap(
      spacing: 12,
      runSpacing: 10,
      children: [
        for (final (icon, label, onTap) in <(IconData, String, VoidCallback)>[
          (
            Icons.apps_rounded,
            'All apps',
            () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const AppsScreen()),
            ),
          ),
          (
            Icons.home_outlined,
            'Use another home screen',
            NativeBridge.openHomeSettings,
          ),
          (
            Icons.settings_outlined,
            'Android settings',
            NativeBridge.openSystemSettings,
          ),
        ])
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
            icon: Icon(icon),
            label: Text(label),
            onPressed: onTap,
          ),
      ],
    );

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (back) ...[
                    IconButton(
                      iconSize: 30,
                      tooltip: 'Back',
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      l.trialOver
                          ? 'Your free trial is over'
                          : 'Free trial: ${_days(l.daysLeft)} left',
                      style: title,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Your settings and trips are kept. Enter a licence key to '
                'carry on with the launcher.',
                style: t.bodyLarge?.copyWith(color: muted),
              ),
              const SizedBox(height: 16),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!l.locked)
                            Expanded(child: DashCard(child: code))
                          else ...[
                            DashCard(child: code),
                            const SizedBox(height: 16),
                            waysOut,
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(child: DashCard(child: entry)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Capital letters in groups of four while typing.
class _KeyFormat extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue v) {
    var c = cleanCode(v.text);
    if (c.length > licenceKeyLength) c = c.substring(0, licenceKeyLength);
    final text = groupCode(c);
    // Keep the cursor behind the same character.
    final end = v.selection.end.clamp(0, v.text.length);
    final before = cleanCode(
      v.text.substring(0, end),
    ).length.clamp(0, c.length);
    final at = before + (before == 0 ? 0 : (before - 1) ~/ 4);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: at.clamp(0, text.length)),
    );
  }
}

/// Settings → App → Licence.
class LicenceSection extends StatelessWidget {
  const LicenceSection({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Licence.instance,
    builder: (context, _) {
      final l = Licence.instance;
      if (!l.enforced) return const SizedBox.shrink();
      return SettingsGroup('Licence', [
        if (l.licensed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.verified_rounded, color: accent),
            title: const Text(
              'Licensed',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            subtitle: Text('Unit code ${groupCode(l.unitCode)}'),
          )
        else
          SettingsLink(
            Icons.key_rounded,
            l.trialOver
                ? 'The free trial is over'
                : 'Free trial: ${_days(l.daysLeft)} left',
            'Enter a licence key. Unit code ${groupCode(l.unitCode)}',
            () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const LicenceScreen()),
            ),
          ),
      ]);
    },
  );
}
