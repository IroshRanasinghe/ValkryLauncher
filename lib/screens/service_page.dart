import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/settings.dart';
import '../services/units.dart';
import '../widgets/dash_card.dart';
import 'settings_screen.dart';

/// Settings → Service: odometer and distance-based service reminders.
class ServicePage extends StatelessWidget {
  const ServicePage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final odo = s.odometerKm;
    return Column(
      children: [
        SettingsGroup('Odometer', [
          SettingsRow(
            title: odo == null ? 'Not set yet' : Units.longDistance(odo),
            subtitle:
                'Enter what your dashboard shows once; the launcher then '
                'counts up from there with GPS while you drive.',
            child: FilledButton.icon(
              icon: const Icon(Icons.edit_rounded),
              label: Text(odo == null ? 'Enter odometer' : 'Correct it'),
              onPressed: () => _editOdometer(context, odo),
            ),
          ),
        ]),
        SettingsGroup('Car papers', [
          for (final p in papers) _PaperRow(paper: p),
          SettingsRow(
            title: 'Remind me',
            subtitle: 'A reminder appears on the home screen this long before',
            child: SettingsPills<int>(
              values: const [7, 14, 30, 60],
              selected: s.paperWarnDays,
              label: (d) => d == 7 ? '1 week' : '$d days',
              onSelect: (d) => s.paperWarnDays = d,
            ),
          ),
        ]),
        SettingsGroup('Reminders', [
          if (odo == null)
            Text(
              'Enter the odometer first. Reminders appear on the home screen '
              '${Units.longDistance(500)} before each item is due.',
            )
          else
            for (final item in serviceItems) _ServiceRow(item: item),
        ]),
      ],
    );
  }

  Future<void> _editOdometer(BuildContext context, double? current) async {
    final c = TextEditingController(
      text: current == null ? '' : Units.speedNumber(current),
    );
    final value = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Odometer reading'),
        content: SizedBox(
          width: 360,
          child: TextField(
            controller: c,
            autofocus: true,
            keyboardType: TextInputType.number,
            style: const TextStyle(fontSize: 24),
            decoration: InputDecoration(suffixText: Units.distanceUnit),
            onSubmitted: (v) => Navigator.pop(context, double.tryParse(v)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              context,
              double.tryParse(c.text.replaceAll(',', '').trim()),
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (value != null && value >= 0) {
      AppSettings.instance.setOdometer(Units.toKm(value));
    }
  }
}

class _ServiceRow extends StatelessWidget {
  const _ServiceRow({required this.item});

  final ServiceItem item;

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final left = s.serviceLeftKm(item) ?? 0;
    final t = Theme.of(context).textTheme;
    final (color, status) = left < 0
        ? (alertRed, 'Overdue by ${Units.longDistance(-left)}')
        : left <= 500
        ? (Colors.orange, 'Due in ${Units.longDistance(left)}')
        : (
            Theme.of(context).colorScheme.onSurfaceVariant,
            'Next in ${Units.longDistance(left)}',
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(item.icon, color: accent, size: 30),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.label,
                    style: t.titleLarge?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    status,
                    style: t.bodyLarge?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.check_rounded),
              label: const Text('Done today'),
              onPressed: () => s.markServiced(item),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.only(left: 44),
          child: SettingsPills<int>(
            values: Units.choices(item.choices, [
              for (final km in item.choices)
                (km / Units.kmPerMile / 500).round() * 500,
            ], s.serviceInterval(item)),
            selected: s.serviceInterval(item),
            label: (km) => 'Every ${Units.longDistance(km)}',
            onSelect: (km) => s.setServiceInterval(item, km),
          ),
        ),
      ],
    );
  }
}

class _PaperRow extends StatelessWidget {
  const _PaperRow({required this.paper});

  final Paper paper;

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final t = Theme.of(context).textTheme;
    final date = s.paperDate(paper);
    final left = s.paperDaysLeft(paper);
    final (color, status) = switch (left) {
      null => (
        Theme.of(context).colorScheme.onSurfaceVariant,
        'Expiry date not set',
      ),
      < 0 => (alertRed, 'Expired ${DateFormat('d MMM yyyy').format(date!)}'),
      0 => (alertRed, 'Expires today'),
      final d when d <= s.paperWarnDays => (
        Colors.orange,
        'Expires in $d day${d == 1 ? '' : 's'} (${DateFormat('d MMM').format(date!)})',
      ),
      _ => (
        Theme.of(context).colorScheme.onSurfaceVariant,
        'Valid until ${DateFormat('d MMM yyyy').format(date!)}',
      ),
    };
    return Row(
      children: [
        Icon(paper.icon, color: accent, size: 30),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                paper.label,
                style: t.titleLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
              Text(
                status,
                style: t.bodyLarge?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        if (date != null)
          IconButton(
            tooltip: 'Clear',
            icon: const Icon(Icons.close_rounded),
            onPressed: () => s.setPaperDate(paper, null),
          ),
        OutlinedButton.icon(
          icon: const Icon(Icons.event_rounded),
          label: Text(date == null ? 'Set date' : 'Renewed'),
          onPressed: () async {
            final now = DateTime.now();
            final picked = await showDatePicker(
              context: context,
              helpText: '${paper.label}: valid until',
              initialDate: date ?? DateTime(now.year + 1, now.month, now.day),
              firstDate: DateTime(now.year - 2),
              lastDate: DateTime(now.year + 15),
            );
            if (picked != null) s.setPaperDate(paper, picked);
          },
        ),
      ],
    );
  }
}
