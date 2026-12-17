import 'package:flutter/material.dart';

import '../services/car_link.dart';
import '../services/fault_codes.dart';
import '../services/headlights.dart';
import '../services/more_bridge.dart';
import '../services/native_bridge.dart';
import '../services/sense_bridge.dart';
import '../services/settings.dart';
import '../services/units.dart';
import '../widgets/dash_card.dart';
import '../widgets/door_status.dart';
import 'headlights_setup.dart';
import 'hybrid_screen.dart';
import 'settings_screen.dart';
import 'usb_picker.dart';

/// Settings → Doors & car data.
class CarLinkPage extends StatelessWidget {
  const CarLinkPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final link = CarLink.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([link, Headlights.instance]),
      builder: (context, _) {
        final source = s.carLinkSource;
        final bt =
            source == CarLinkSource.obd || source == CarLinkSource.module;
        return Column(
          children: [
            SettingsGroup('Connection', [
              SettingsRow(
                title: 'Where door status comes from',
                subtitle: switch (source) {
                  CarLinkSource.off => 'Door alerts are off',
                  CarLinkSource.obd =>
                    'A Bluetooth, Wi-Fi or USB OBD-II adapter (ELM327 type) in the port under '
                        'the dashboard. Gives engine data straight away; doors '
                        'need a door query for your car (below).',
                  CarLinkSource.module =>
                    'A small Bluetooth board wired to the door switches. It '
                        'sends lines like "FL=1 FR=0 RL=0 RR=0 BT=0" (1 = open).',
                  CarLinkSource.simulate =>
                    'Pretend data for trying the screens out. Tap a door on '
                        'the picture below to open or close it.',
                },
                child: SettingsPills<CarLinkSource>(
                  values: CarLinkSource.values,
                  selected: source,
                  label: (c) => c.label,
                  onSelect: (c) => s.carLinkSource = c,
                ),
              ),
              if (bt) ...[
                if (source == CarLinkSource.obd)
                  SettingsRow(
                    title: 'Adapter type',
                    child: SettingsPills<ObdAdapter>(
                      values: ObdAdapter.values,
                      selected: s.obdAdapter,
                      label: (a) => a.label,
                      onSelect: (a) => s.obdAdapter = a,
                    ),
                  ),
                if (source == CarLinkSource.obd &&
                    s.obdAdapter == ObdAdapter.usb)
                  SettingsRow(
                    title: 'USB adapter',
                    subtitle: s.obdUsbName ?? 'None chosen yet',
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.icon(
                        icon: const Icon(Icons.usb_rounded),
                        label: const Text('Choose adapter'),
                        onPressed: () async {
                          final u = await pickUsbDevice(context, 'adapter');
                          if (u == null) return;
                          await Sense.usbAskAgain();
                          final same = s.obdUsb == u.address;
                          s.setObdUsb(u.address, u.name);
                          if (same) await link.restart();
                        },
                      ),
                    ),
                  )
                else if (source == CarLinkSource.obd &&
                    s.obdAdapter == ObdAdapter.wifi)
                  SettingsRow(
                    title: 'Wi-Fi adapter',
                    subtitle:
                        'Join the adapter\'s own Wi-Fi network first. It '
                        'listens at ${s.obdHost}.',
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        FilledButton.icon(
                          icon: const Icon(Icons.wifi_find_rounded),
                          label: const Text('Wi-Fi settings'),
                          onPressed: More.openInternet,
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.edit_rounded),
                          label: const Text('Change address'),
                          onPressed: () => _editHost(context),
                        ),
                      ],
                    ),
                  )
                else
                  SettingsRow(
                    title: 'Bluetooth device',
                    subtitle: s.carLinkName ?? 'None chosen yet',
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        FilledButton.icon(
                          icon: const Icon(Icons.bluetooth_searching_rounded),
                          label: const Text('Choose device'),
                          onPressed: () => _pickDevice(context),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.settings_bluetooth_rounded),
                          label: const Text('Pair a new one'),
                          onPressed: NativeBridge.openBluetoothSettings,
                        ),
                      ],
                    ),
                  ),
                _Status(link: link),
                if (source == CarLinkSource.obd)
                  SettingsRow(
                    title: 'Speed dial uses',
                    subtitle:
                        'The car\'s own speed is exact and keeps working in '
                        'tunnels. Auto uses it whenever the adapter is '
                        'connected, and GPS otherwise.',
                    child: SettingsPills<SpeedSource>(
                      values: SpeedSource.values,
                      selected: s.speedSource,
                      label: (v) => v.label,
                      onSelect: (v) => s.speedSource = v,
                    ),
                  ),
              ],
            ]),
            if (source != CarLinkSource.off) _doors(context, link, source),
            _headlights(context, link, source),
            if (link.hasEngineData) _EngineData(link: link),
            if (link.hasEngineData) _Economy(link: link),
            if (link.state == LinkState.connected &&
                (source == CarLinkSource.obd ||
                    source == CarLinkSource.simulate))
              _FaultCodes(link: link),
            if (source == CarLinkSource.obd &&
                link.state == LinkState.connected)
              const SettingsGroup('Adapter console', [_Console()]),
          ],
        );
      },
    );
  }

  Widget _headlights(BuildContext context, CarLink link, CarLinkSource source) {
    final s = AppSettings.instance;
    final on = Headlights.instance.on;
    final learnt = s.lightSignal != null;
    return SettingsGroup('Headlights', [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(
              Icons.highlight_rounded,
              size: 34,
              color: on == true ? const Color(0xFF2ECC71) : Colors.grey,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    switch (on) {
                      true => 'Headlights are on',
                      false => 'Headlights are off',
                      null when learnt => 'Waiting for the head unit\'s signal',
                      null => 'The launcher can\'t tell yet',
                    },
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    on == null && !learnt
                        ? 'Most head units react to the lights in some way. '
                              'Show the launcher once and it will know.'
                        : 'Used for the dusk reminder, the home screen and '
                              'the "Follow car" theme',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (source == CarLinkSource.simulate)
              OutlinedButton(
                onPressed: link.toggleSimulatedLights,
                child: const Text('Switch lights'),
              )
            else ...[
              if (learnt)
                TextButton(
                  onPressed: () => s.lightSignal = null,
                  child: const Text('Forget'),
                ),
              FilledButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const HeadlightsSetup(),
                ),
                child: Text(learnt ? 'Teach again' : 'Teach'),
              ),
            ],
          ],
        ),
      ),
    ]);
  }

  Widget _doors(BuildContext context, CarLink link, CarLinkSource source) {
    final s = AppSettings.instance;
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final simulate = source == CarLinkSource.simulate;
    return SettingsGroup('Doors', [
      Row(
        children: [
          DoorDiagram(
            open: link.open,
            size: 200,
            onTapDoor: simulate ? link.toggleSimulated : null,
          ),
          const SizedBox(width: 28),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  !link.doorsKnown
                      ? 'Door status unknown'
                      : link.anyOpen
                      ? '${link.open.length} open'
                      : 'All closed',
                  style: t.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: link.anyOpen ? alertRed : null,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  !link.doorsKnown
                      ? switch (source) {
                          CarLinkSource.obd =>
                            s.doorQuery.isEmpty || s.doorMap.isEmpty
                                ? 'Add the door query and door map for your '
                                      'car below.'
                                : 'Waiting for the car to answer the door '
                                      'query.',
                          _ => 'Waiting for the door module.',
                        }
                      : link.anyOpen
                      ? Door.values
                            .where(link.open.contains)
                            .map((d) => d.label)
                            .join('\n')
                      : simulate
                      ? 'Tap a door, the bonnet or the boot.'
                      : 'Updated live from the car.',
                  style: t.bodyLarge?.copyWith(color: muted),
                ),
              ],
            ),
          ),
        ],
      ),
      SettingsSwitch(
        title: 'Door alert',
        subtitle:
            'Banner on the home screen while a door is open, and a beep '
            'every few seconds if the car is moving',
        value: s.doorAlerts,
        onChanged: (v) => s.doorAlerts = v,
      ),
      if (source == CarLinkSource.obd) ...[
        _TextSetting(
          title: 'Door query',
          help:
              'OBD commands that ask the car for door status, separated by ";". '
              'Car-specific: try commands in the console below with the doors '
              'open and closed, and use the one whose reply changes.',
          hint: 'e.g. ATSH750;ATCEA40;21A7',
          value: s.doorQuery,
          onSave: (v) => s.doorQuery = v,
        ),
        _TextSetting(
          title: 'Door map',
          help:
              'Which bit of the reply is each door: byte.bit, counting bytes '
              'from 0. Codes: FL FR RL RR BT (boot) HD (bonnet) LT (headlights). '
              'Add "!" if the bit is 0 when open or on.',
          hint: 'e.g. FL=3.5 FR=3.4 RL=3.3 RR=3.2 BT=3.1',
          value: s.doorMap,
          onSave: (v) => s.doorMap = v,
        ),
        _TextSetting(
          title: 'Back to engine data',
          help: 'Commands sent after the door query to undo its settings.',
          hint: 'ATSH7DF;ATCRA;ATCEA',
          value: s.doorRestore,
          onSave: (v) => s.doorRestore = v,
        ),
      ],
      if (link.lastDoorRaw != null)
        Text(
          'Last reply:  ${link.lastDoorRaw}',
          style: t.bodyMedium?.copyWith(color: muted, fontFamily: 'monospace'),
        ),
    ]);
  }

  Future<void> _editHost(BuildContext context) async {
    final s = AppSettings.instance;
    final c = TextEditingController(text: s.obdHost);
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Adapter address'),
        scrollable: true,
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: c,
            autofocus: true,
            style: const TextStyle(fontSize: 20),
            decoration: const InputDecoration(
              hintText: AppSettings.defaultObdHost,
              helperText: 'On the adapter\'s box or leaflet, as address:port',
            ),
            onSubmitted: (v) => Navigator.pop(d, v),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, AppSettings.defaultObdHost),
            child: const Text('Usual address'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, c.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (v == null) return;
    final host = parseObdHost(v);
    if (host != null) {
      s.obdHost = host;
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Write it like 192.168.0.10:35000')),
      );
    }
  }

  Future<void> _pickDevice(BuildContext context) async {
    if (!await NativeBridge.btPermission()) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Bluetooth permission is needed')),
        );
      }
      return;
    }
    final devices = await NativeBridge.btDevices();
    if (!context.mounted) return;
    final picked = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Paired devices'),
        content: SizedBox(
          width: 460,
          child: devices.isEmpty
              ? const Text(
                  'Nothing paired yet. Pair the adapter or module in '
                  'Bluetooth settings first (OBD adapters usually use PIN '
                  '1234 or 0000).',
                )
              : ListView(
                  shrinkWrap: true,
                  children: [
                    for (final d in devices)
                      ListTile(
                        leading: Icon(
                          _looksLikeObd(d['name']!)
                              ? Icons.cable_rounded
                              : Icons.bluetooth_rounded,
                          color: accent,
                        ),
                        title: Text(d['name']!),
                        subtitle: Text(d['address']!),
                        onTap: () => Navigator.pop(context, d),
                      ),
                  ],
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (picked != null) {
      AppSettings.instance.setCarLinkDevice(
        picked['address']!,
        picked['name']!,
      );
    }
  }

  static bool _looksLikeObd(String name) {
    final n = name.toUpperCase();
    return n.contains('OBD') ||
        n.contains('ELM') ||
        n.contains('V-LINK') ||
        n.contains('VLINK') ||
        n.contains('VEEPEAK') ||
        n.contains('KONNWEI');
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.link});

  final CarLink link;

  @override
  Widget build(BuildContext context) {
    final (color, text) = switch (link.state) {
      LinkState.off => (Colors.grey, 'Off'),
      LinkState.needsDevice => (Colors.orange, 'Choose a device to connect'),
      LinkState.connecting => (Colors.orange, 'Connecting…'),
      LinkState.connected => (
        const Color(0xFF2ECC71),
        'Connected${link.protocol == null ? '' : '  ·  protocol ${link.protocol}'}',
      ),
      LinkState.error => (alertRed, link.error ?? 'Connection failed'),
    };
    return Row(
      children: [
        Icon(Icons.circle, size: 14, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.titleMedium),
        ),
        if (link.state == LinkState.error || link.state == LinkState.connected)
          TextButton.icon(
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Reconnect'),
            onPressed: () async {
              await Sense.usbAskAgain();
              await link.restart();
            },
          ),
      ],
    );
  }
}

class _EngineData extends StatelessWidget {
  const _EngineData({required this.link});

  final CarLink link;

  @override
  Widget build(BuildContext context) {
    String f(double? v, String unit, [int digits = 0]) =>
        v == null ? '—' : '${v.toStringAsFixed(digits)} $unit';
    final tiles = [
      (Icons.speed_rounded, 'Engine', f(link.rpm, 'rpm')),
      (Icons.thermostat_rounded, 'Coolant', f(link.coolant, '°C')),
      (Icons.battery_charging_full_rounded, 'Battery', f(link.voltage, 'V', 1)),
      (Icons.local_gas_station_rounded, 'Fuel', f(link.fuel, '%')),
      (Icons.trending_up_rounded, 'Engine load', f(link.load, '%')),
      (Icons.air_rounded, 'Intake air', f(link.intake, '°C')),
    ];
    final hot = (link.coolant ?? 0) >= 105;
    final lowBattery = link.voltage != null && link.voltage! < 11.8;
    return SettingsGroup('Engine data', [
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final (icon, label, value) in tiles)
            Container(
              width: 190,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(16),
                border:
                    (label == 'Coolant' && hot) ||
                        (label == 'Battery' && lowBattery)
                    ? Border.all(color: alertRed, width: 2)
                    : null,
              ),
              child: Row(
                children: [
                  Icon(icon, color: accent),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: const TextStyle(fontSize: 13)),
                      Text(
                        value,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
      const Text(
        'Not every car answers every item. Fuel level in particular is '
        'missing on many Toyotas.',
      ),
    ]);
  }
}

class _TextSetting extends StatefulWidget {
  const _TextSetting({
    required this.title,
    required this.help,
    required this.hint,
    required this.value,
    required this.onSave,
  });

  final String title;
  final String help;
  final String hint;
  final String value;
  final ValueChanged<String> onSave;

  @override
  State<_TextSetting> createState() => _TextSettingState();
}

class _TextSettingState extends State<_TextSetting> {
  late final _c = TextEditingController(text: widget.value);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SettingsRow(
    title: widget.title,
    subtitle: widget.help,
    child: Row(
      children: [
        Expanded(
          child: TextField(
            controller: _c,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 17),
            decoration: InputDecoration(
              hintText: widget.hint,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onSubmitted: widget.onSave,
          ),
        ),
        const SizedBox(width: 10),
        FilledButton(
          onPressed: () {
            widget.onSave(_c.text);
            FocusScope.of(context).unfocus();
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
}

/// Sends raw commands to the OBD adapter, for finding the door query.
class _Console extends StatefulWidget {
  const _Console();

  @override
  State<_Console> createState() => _ConsoleState();
}

class _ConsoleState extends State<_Console> {
  final _c = TextEditingController();
  final _log = <String>[];
  bool _busy = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final cmd = _c.text.trim();
    if (cmd.isEmpty || _busy) return;
    setState(() => _busy = true);
    String reply;
    try {
      reply = await NativeBridge.carLinkSend(cmd);
    } catch (e) {
      reply = '$e';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _log.insert(0, '> $cmd\n$reply');
      if (_log.length > 30) _log.removeLast();
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _c,
              textCapitalization: TextCapitalization.characters,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 17),
              decoration: const InputDecoration(
                hintText: 'Command, e.g. ATRV or 0105',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onSubmitted: (_) => _send(),
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            onPressed: _busy ? null : _send,
            child: Text(_busy ? '…' : 'Send'),
          ),
        ],
      ),
      const SizedBox(height: 12),
      for (final l in _log)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: SelectableText(
            l,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 15),
          ),
        ),
    ],
  );
}

class _Economy extends StatelessWidget {
  const _Economy({required this.link});

  final CarLink link;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    String kmL(double? v) => v == null ? '—' : Units.economy(v);
    Widget stat(String label, String value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.bodyMedium),
        Text(
          value,
          style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
    return SettingsGroup('Fuel economy', [
      Wrap(
        spacing: 48,
        runSpacing: 16,
        children: [
          stat('Right now', link.evMode ? 'EV' : kmL(link.instantKmL)),
          stat('This trip', kmL(link.tripKmL)),
          stat('Fuel used', '${link.tripLiters.toStringAsFixed(2)} L'),
          stat('Distance', Units.distance(link.tripKm)),
          if (link.soc != null) stat('Hybrid battery', '${link.soc!.round()}%'),
        ],
      ),
      SettingsLink(
        Icons.electric_car_rounded,
        'Hybrid battery & energy flow',
        link.soc == null
            ? 'Charge not reported yet. Open to set a car-specific command.'
            : 'Battery ${link.soc!.round()}%, EV ${Units.distance(link.evKm)} this trip',
        () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => const HybridScreen()),
        ),
      ),
      Row(
        children: [
          const Expanded(
            child: Text(
              'Worked out from the engine\'s air flow, so it is an estimate '
              '(usually within about 10%). Needs a car with an air-flow '
              'sensor. Resets on every car start.',
            ),
          ),
          const SizedBox(width: 12),
          TextButton.icon(
            icon: const Icon(Icons.restart_alt_rounded),
            label: const Text('Reset trip'),
            onPressed: link.resetTrip,
          ),
        ],
      ),
    ]);
  }
}

class _FaultCodes extends StatelessWidget {
  const _FaultCodes({required this.link});

  final CarLink link;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final simulate =
        AppSettings.instance.carLinkSource == CarLinkSource.simulate;
    final codes = link.codes;
    return SettingsGroup('Check engine', [
      Row(
        children: [
          Icon(
            link.mil == true
                ? Icons.warning_amber_rounded
                : Icons.check_circle_outline_rounded,
            color: link.mil == true ? Colors.orange : const Color(0xFF2ECC71),
            size: 40,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  link.mil == null
                      ? 'Light status unknown'
                      : link.mil!
                      ? 'Check-engine light is on'
                      : 'Check-engine light is off',
                  style: t.titleLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
                if (link.dtcCount != null && link.dtcCount! > 0)
                  Text(
                    '${link.dtcCount} stored fault code(s)',
                    style: t.bodyLarge?.copyWith(color: muted),
                  ),
              ],
            ),
          ),
          if (simulate)
            TextButton(
              onPressed: link.toggleSimulatedMil,
              child: const Text('Simulate light'),
            ),
          const SizedBox(width: 8),
          FilledButton.icon(
            icon: link.readingCodes
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.search_rounded),
            label: const Text('Read codes'),
            onPressed: link.readingCodes ? null : link.readCodes,
          ),
        ],
      ),
      if (codes != null) ...[
        if (codes.isEmpty && link.pendingCodes.isEmpty)
          Text('No fault codes stored.', style: t.bodyLarge)
        else ...[
          for (final c in codes) _codeRow(context, c, pending: false),
          for (final c in link.pendingCodes)
            _codeRow(context, c, pending: true),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Clearing turns the light off, but it comes back if the '
                  'fault is still there. Write the codes down first if a '
                  'mechanic will need them.',
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.delete_sweep_outlined),
                label: const Text('Clear codes'),
                onPressed: () => _confirmClear(context),
              ),
            ],
          ),
        ],
      ],
    ]);
  }

  Widget _codeRow(BuildContext context, String code, {required bool pending}) {
    final t = Theme.of(context).textTheme;
    return Row(
      children: [
        Container(
          width: 100,
          padding: const EdgeInsets.symmetric(vertical: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: (pending ? Colors.blueGrey : Colors.orange).withValues(
              alpha: 0.18,
            ),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            code,
            style: t.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              fontFamily: 'monospace',
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            describeFaultCode(code) + (pending ? '  (pending)' : ''),
            style: t.bodyLarge,
          ),
        ),
      ],
    );
  }

  Future<void> _confirmClear(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    void stopFirst() => messenger.showSnackBar(
      const SnackBar(content: Text('Stop the car before clearing codes')),
    );
    if (!link.parked) return stopFirst();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear fault codes?'),
        content: const Text(
          'This turns the check-engine light off and resets the car\'s '
          'emission readiness checks. Only do it with the engine off '
          '(ignition on).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (!link.parked) return stopFirst(); // drove off with the question open
    final done = await link.clearCodes();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          done ? 'Fault codes cleared' : 'The car refused to clear',
        ),
      ),
    );
  }
}
