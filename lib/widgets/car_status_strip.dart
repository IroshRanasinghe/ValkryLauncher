import 'package:flutter/material.dart';

import '../screens/hybrid_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/trips_screen.dart';
import '../services/car_link.dart';
import '../services/drive_notices.dart';
import '../services/fuel_range.dart';
import '../services/headlights.dart';
import '../services/settings.dart';
import '../services/tpms.dart';
import '../services/units.dart';
import 'dash_card.dart';
import 'tyre_view.dart';

/// Small chips over the car: coolant, battery, fuel economy, check-engine
/// light, tyres, headlights and service reminders. Shows only what is known.
class CarStatusStrip extends StatelessWidget {
  const CarStatusStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final link = CarLink.instance;
    final s = AppSettings.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([
        link,
        s,
        Tpms.instance,
        Headlights.instance,
      ]),
      builder: (context, _) {
        final chips = <Widget>[];
        void open(SettingsSection section) => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => SettingsScreen(section: section)),
        );
        void carData() => open(SettingsSection.link);

        if (link.mil == true) {
          chips.add(
            _Chip(
              icon: Icons.warning_amber_rounded,
              text: link.dtcCount != null && link.dtcCount! > 0
                  ? 'Check engine · ${link.dtcCount}'
                  : 'Check engine',
              color: Colors.orange,
              onTap: carData,
            ),
          );
        }
        final tpms = Tpms.instance;
        void tyres() => open(SettingsSection.tyres);
        for (final w in tpms.troubled) {
          chips.add(
            _Chip(
              icon: Icons.tire_repair_rounded,
              text: tpms.describe(w),
              color: tyreColor(tpms, w),
              onTap: tyres,
            ),
          );
        }
        if (s.tpmsHome && tpms.hasReadings) chips.add(TyreBlock(onTap: tyres));
        final extras = s.homeCarData;
        if (Headlights.instance.on == true) {
          chips.add(
            _Chip(
              icon: Icons.highlight_rounded,
              text: 'Lights on',
              color: const Color(0xFF2ECC71),
              onTap: carData,
            ),
          );
        }
        if (link.coolant != null && (extras || (link.coolant ?? 0) >= 105)) {
          chips.add(
            link.coldEngine
                ? _Chip(
                    icon: Icons.ac_unit_rounded,
                    text: 'Warming up  ${link.coolant!.round()}°',
                    color: const Color(0xFF4FA3FF),
                    onTap: carData,
                  )
                : _Chip(
                    icon: Icons.thermostat_rounded,
                    text: '${link.coolant!.round()}°C',
                    color: (link.coolant ?? 0) >= 105 ? alertRed : null,
                    onTap: carData,
                  ),
          );
        }
        if (link.voltage != null && (extras || link.lowBattery)) {
          chips.add(
            _Chip(
              icon: Icons.battery_charging_full_rounded,
              text: '${link.voltage!.toStringAsFixed(1)} V',
              color: link.lowBattery ? alertRed : null,
              onTap: carData,
            ),
          );
        }
        if (link.soc != null && extras) {
          chips.add(
            _Chip(
              icon: Icons.battery_std_rounded,
              text: 'HV ${link.soc!.round()}%',
              color: const Color(0xFF2ECC71),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const HybridScreen()),
              ),
            ),
          );
        }
        if (!extras) {
          // Only warnings on a clean home screen.
        } else if (link.evMode) {
          chips.add(
            _Chip(
              icon: Icons.eco_rounded,
              text: 'EV',
              color: const Color(0xFF2ECC71),
              onTap: carData,
            ),
          );
        } else if (link.instantKmL != null || link.tripKmL != null) {
          final v = link.instantKmL ?? link.tripKmL!;
          chips.add(
            _Chip(
              icon: Icons.local_gas_station_rounded,
              text: Units.economy(v),
              onTap: carData,
            ),
          );
        }
        for (final item in s.serviceDue.take(1)) {
          final left = s.serviceLeftKm(item)!;
          chips.add(
            _Chip(
              icon: Icons.build_rounded,
              text: left < 0 ? '${item.label} overdue' : '${item.label} due',
              color: left < 0 ? alertRed : Colors.orange,
              onTap: () => open(SettingsSection.service),
            ),
          );
        }
        final range = FuelRange.rangeKm;
        if (range != null && (FuelRange.low || extras)) {
          chips.add(
            _Chip(
              icon: Icons.local_gas_station_outlined,
              text: FuelRange.low
                  ? 'Low fuel · ${Units.distance(range, digits: 0)}'
                  : '${Units.distance(range, digits: 0)} left',
              color: FuelRange.low ? Colors.orange : null,
              onTap: FuelRange.low
                  ? DriveNotices.instance.showLowFuel
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => const TripsScreen(tab: TripsTab.fuel),
                      ),
                    ),
            ),
          );
        }
        for (final p in s.papersDue().take(1)) {
          final d = s.paperDaysLeft(p)!;
          chips.add(
            _Chip(
              icon: p.icon,
              text: d < 0
                  ? '${p.label} expired'
                  : d == 0
                  ? '${p.label} today'
                  : '${p.label} · $d days',
              color: d <= 7 ? alertRed : Colors.orange,
              onTap: () => open(SettingsSection.service),
            ),
          );
        }
        if (chips.isEmpty) return const SizedBox.shrink();
        // A narrow block on the left keeps clear of the car on every layout.
        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 250),
          child: Wrap(spacing: 6, runSpacing: 6, children: chips),
        );
      },
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.icon,
    required this.text,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String text;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = color ?? Theme.of(context).colorScheme.onSurface;
    return Material(
      color: (color ?? (dark ? Colors.white : Colors.black)).withValues(
        alpha: color == null ? 0.08 : 0.16,
      ),
      shape: StadiumBorder(
        side: BorderSide(
          color: (color ?? (dark ? Colors.white : Colors.black)).withValues(
            alpha: 0.25,
          ),
        ),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 17,
                color: color ?? Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                text,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: c,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
