import 'package:flutter/material.dart';

import '../services/car_link.dart' show LinkState;
import '../services/sense_bridge.dart';
import '../services/settings.dart';
import '../services/tpms.dart';
import '../widgets/dash_card.dart';
import '../widgets/tyre_view.dart';
import 'settings_screen.dart';
import 'usb_picker.dart';

/// Settings → Tyres.
class TyresPage extends StatelessWidget {
  const TyresPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final t = Tpms.instance;
    return ListenableBuilder(
      listenable: t,
      builder: (context, _) => Column(
        children: [
          SettingsGroup('Sensors', [
            SettingsRow(
              title: 'Tyre-pressure sensors',
              subtitle: switch (s.tpmsSource) {
                TpmsSource.off => 'Not used',
                TpmsSource.bluetooth =>
                  'Bluetooth sensors that screw onto the valves. Don\'t pair '
                      'them in Bluetooth settings.',
                TpmsSource.usb =>
                  'A receiver in a USB port, with its own sensors on the '
                      'valves',
                TpmsSource.simulate => 'Pretend readings for trying it out',
              },
              child: SettingsPills<TpmsSource>(
                values: TpmsSource.values,
                selected: s.tpmsSource,
                label: (v) => v.label,
                onSelect: (v) => s.tpmsSource = v,
              ),
            ),
            if (s.tpmsSource == TpmsSource.usb)
              SettingsRow(
                title: 'USB receiver',
                subtitle: s.tpmsUsbName ?? 'None chosen yet',
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.usb_rounded),
                    label: const Text('Choose receiver'),
                    onPressed: () async {
                      final u = await pickUsbDevice(context, 'receiver');
                      if (u == null) return;
                      await Sense.usbAskAgain();
                      final same = s.tpmsUsb == u.address;
                      s.setTpmsUsb(u.address, u.name);
                      if (same) await t.restart();
                    },
                  ),
                ),
              ),
            if (t.active) _Status(t),
          ]),
          if (t.active) ...[
            SettingsGroup('Tyres', [_Wheels(t)]),
            if (s.tpmsSource == TpmsSource.bluetooth)
              SettingsGroup('Sensors heard nearby', [_Nearby(t)]),
            SettingsGroup('Warnings', [
              SettingsSwitch(
                title: 'Tyre warnings',
                subtitle:
                    'A message and a beep when a tyre is low, losing air or '
                    'very hot',
                value: s.tpmsAlerts,
                onChanged: (v) => s.tpmsAlerts = v,
              ),
              _Limit(
                title: 'Front tyres: warn below',
                kpa: s.tpmsLowFront,
                onChanged: (v) => s.tpmsLowFront = v,
              ),
              _Limit(
                title: 'Rear tyres: warn below',
                kpa: s.tpmsLowRear,
                onChanged: (v) => s.tpmsLowRear = v,
              ),
            ]),
            SettingsGroup('Display', [
              SettingsRow(
                title: 'Pressure in',
                child: SettingsPills<PressureUnit>(
                  values: PressureUnit.values,
                  selected: s.pressureUnit,
                  label: (u) => u.label,
                  onSelect: (u) => s.pressureUnit = u,
                ),
              ),
              SettingsSwitch(
                title: 'Pressures on the home screen',
                subtitle: 'Over the car. Warnings show even when this is off.',
                value: s.tpmsHome,
                onChanged: (v) => s.tpmsHome = v,
              ),
            ]),
          ],
        ],
      ),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status(this.t);
  final Tpms t;

  @override
  Widget build(BuildContext context) {
    final bt = AppSettings.instance.tpmsSource == TpmsSource.bluetooth;
    final (color, text) = switch (t.state) {
      LinkState.off => (Colors.grey, 'Off'),
      LinkState.needsDevice => (Colors.orange, 'Choose the receiver'),
      LinkState.connecting => (Colors.orange, 'Starting…'),
      LinkState.connected => (
        const Color(0xFF2ECC71),
        bt
            ? 'Listening. Parked sensors can take several minutes to speak.'
            : 'Connected',
      ),
      LinkState.error => (alertRed, t.error ?? 'Not working'),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(Icons.circle, size: 14, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.titleMedium),
          ),
          if (AppSettings.instance.tpmsSource == TpmsSource.simulate)
            OutlinedButton(
              onPressed: t.togglePuncture,
              child: Text(t.puncture ? 'Mend the tyre' : 'Simulate a puncture'),
            )
          else if (t.state == LinkState.error)
            TextButton.icon(
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Reconnect'),
              onPressed: () async {
                await Sense.usbAskAgain();
                await t.restart();
              },
            ),
        ],
      ),
    );
  }
}

class _Wheels extends StatelessWidget {
  const _Wheels(this.t);
  final Tpms t;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    Widget side(Wheel front, Wheel rear) => Expanded(
      child: Column(
        children: [
          _WheelCard(t, front),
          const SizedBox(height: 12),
          _WheelCard(t, rear),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          side(Wheel.fl, Wheel.rl),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              width: 100,
              height: 180,
              child: CustomPaint(
                painter: TyrePainter(
                  ink: ink,
                  colors: {for (final w in Wheel.values) w: tyreColor(t, w)},
                ),
              ),
            ),
          ),
          side(Wheel.fr, Wheel.rr),
        ],
      ),
    );
  }
}

String _age(Tpms t, TyreReading r) {
  final d = t.age(r);
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  return '${d.inDays} days ago';
}

class _WheelCard extends StatelessWidget {
  const _WheelCard(this.t, this.wheel);
  final Tpms t;
  final Wheel wheel;

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final cs = Theme.of(context).colorScheme;
    final r = t.reading(wheel);
    final id = t.sensorOf(wheel);
    final color = tyreColor(t, wheel);
    final alerts = t.alertsFor(wheel);
    final detail = r == null
        ? (id == null ? 'No sensor. Choose one below.' : 'Not heard yet')
        : [
            if (alerts.isNotEmpty) alerts.map((a) => a.label).join(', '),
            if (r.tempC != null) '${r.tempC!.round()}°C',
            if (r.batteryLow) 'sensor battery low',
            _age(t, r),
          ].join(' · ');
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: color == null ? null : Border.all(color: color, width: 2),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(wheel.label, style: const TextStyle(fontSize: 13)),
                Text(
                  r == null ? '—' : s.pressureUnit.format(r.kpa),
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color:
                        color ??
                        cs.onSurface.withValues(
                          alpha: r == null || !t.fresh(r) ? 0.5 : 1,
                        ),
                  ),
                ),
                Text(
                  t.learning == wheel
                      ? 'Learning: let some air out of this tyre, or screw '
                            'the new sensor on'
                      : detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
          if (t.learning == wheel)
            TextButton(onPressed: t.cancelLearning, child: const Text('Stop'))
          else if (id != null && s.tpmsSource != TpmsSource.simulate)
            PopupMenuButton<VoidCallback>(
              tooltip: 'Change',
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (f) => f(),
              itemBuilder: (_) => [
                for (final w in Wheel.values)
                  if (w != wheel)
                    PopupMenuItem(
                      value: () => t.assign(id, w),
                      child: Text('Swap with ${w.label.toLowerCase()}'),
                    ),
                if (s.tpmsSource == TpmsSource.usb)
                  PopupMenuItem(
                    value: () => t.learn(wheel),
                    child: const Text('Teach a new sensor'),
                  )
                else
                  PopupMenuItem(
                    value: () => t.unassign(id),
                    child: const Text('Remove this sensor'),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Nearby extends StatelessWidget {
  const _Nearby(this.t);
  final Tpms t;

  @override
  Widget build(BuildContext context) {
    final ids = t.unassigned;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'To find out which is which, let a little air out of one tyre: '
            'its sensor speaks at once and moves to the top. Sensors of other '
            'cars can show up here too.',
          ),
        ),
        if (ids.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text('No new sensors heard yet.'),
          ),
        for (final id in ids.take(12))
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.sensors_rounded, color: accent),
            title: Text(
              '${AppSettings.instance.pressureUnit.format(t.sensors[id]!.kpa)}'
              '  ·  ${t.names[id] ?? id}',
            ),
            subtitle: Text('Heard ${_age(t, t.sensors[id]!)}'),
            trailing: PopupMenuButton<Wheel>(
              tooltip: 'Choose the wheel',
              onSelected: (w) => t.assign(id, w),
              itemBuilder: (_) => [
                for (final w in Wheel.values)
                  PopupMenuItem(value: w, child: Text(w.label)),
              ],
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'Choose wheel',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Limit extends StatelessWidget {
  const _Limit({
    required this.title,
    required this.kpa,
    required this.onChanged,
  });

  final String title;
  final double kpa;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final unit = AppSettings.instance.pressureUnit;
    // Whole steps of the chosen unit: 1 psi, 0.1 bar or 5 kPa.
    final step = switch (unit) {
      PressureUnit.psi => unit.inKpa,
      PressureUnit.bar => 10.0,
      PressureUnit.kpa => 5.0,
    };
    void move(int by) => onChanged(
      (((kpa / step).round() + by) * step).clamp(100, 600).toDouble(),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'Lower',
            icon: const Icon(Icons.remove_rounded),
            onPressed: () => move(-1),
          ),
          SizedBox(
            width: 110,
            child: Text(
              unit.format(kpa),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'Higher',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => move(1),
          ),
        ],
      ),
    );
  }
}
