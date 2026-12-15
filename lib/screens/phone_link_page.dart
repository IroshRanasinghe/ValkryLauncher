import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/native_bridge.dart';
import '../services/phone_link.dart';
import '../services/settings.dart';
import '../widgets/dash_card.dart';
import 'settings_screen.dart';

/// Settings → CarPlay & Android Auto: pick the unit's phone-link app and
/// open it automatically when the phone connects.
class PhoneLinkPage extends StatefulWidget {
  const PhoneLinkPage({super.key});

  @override
  State<PhoneLinkPage> createState() => _PhoneLinkPageState();
}

class _PhoneLinkPageState extends State<PhoneLinkPage> {
  List<AppInfo>? _apps;

  @override
  void initState() {
    super.initState();
    PhoneLink.available(refresh: true).then((a) {
      if (mounted) setState(() => _apps = a);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final apps = _apps;
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final chosen = apps == null
        ? null
        : (apps.any((a) => a.package == s.projectionApp)
              ? s.projectionApp
              : apps.firstOrNull?.package);
    return Column(
      children: [
        SettingsGroup('Phone link app', [
          if (apps == null)
            const Center(child: CircularProgressIndicator())
          else if (apps.isEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No CarPlay or Android Auto app found on this unit',
                  style: t.titleLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Text(
                  'CarPlay and Android Auto come from a separate app on the head '
                  'unit. Many units have ZLink built in. With a Carlinkit '
                  'wireless dongle, install AutoKit. For Android Auto only, '
                  'Headunit Reloaded works on most units. Once one is installed '
                  'it shows up here.',
                  style: t.bodyLarge?.copyWith(color: muted),
                ),
              ],
            )
          else
            for (final a in apps)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: _icon(a.icon),
                title: Text(
                  a.label,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(projectionApps[a.package] ?? a.package),
                trailing: Icon(
                  a.package == chosen
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: a.package == chosen ? accent : null,
                ),
                onTap: () => s.projectionApp = a.package,
              ),
        ]),
        SettingsGroup('Automatic', [
          SettingsSwitch(
            title: 'Open when the phone connects',
            subtitle:
                'Opens the app above when your phone joins over Bluetooth '
                'or a USB cable / dongle is plugged in',
            value: s.autoProjection,
            onChanged: (v) => s.autoProjection = v,
          ),
          if (chosen != null)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  padding: const EdgeInsets.all(18),
                ),
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text(
                  'Open it now',
                  style: TextStyle(fontSize: 17),
                ),
                onPressed: () => NativeBridge.launch(chosen),
              ),
            ),
        ]),
      ],
    );
  }

  Widget _icon(Uint8List bytes) => ClipRRect(
    borderRadius: BorderRadius.circular(10),
    child: bytes.isEmpty
        ? const Icon(Icons.phone_iphone_rounded, size: 40)
        : Image.memory(bytes, width: 44, height: 44),
  );
}
