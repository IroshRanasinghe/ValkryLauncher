import 'package:flutter/material.dart';

import '../services/settings.dart';
import '../widgets/car_view.dart';
import '../widgets/dash_card.dart';
import 'settings_screen.dart';

/// Opens the full-screen settings page.
Future<void> showSettingsSheet(BuildContext context) => Navigator.push(
  context,
  MaterialPageRoute(builder: (_) => const SettingsScreen()),
);

/// Car name, own photo and picture choices live in Settings → Car.
Future<void> showCarSheet(BuildContext context) => Navigator.push(
  context,
  MaterialPageRoute<void>(
    builder: (_) => const SettingsScreen(section: SettingsSection.car),
  ),
);

class CarModelPicker extends StatelessWidget {
  const CarModelPicker({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => Wrap(
        spacing: 8,
        children: [
          ChoiceChip(
            label: const Text('No picture'),
            selected: s.carPhoto == null,
            onSelected: (_) => s.carPhoto = null,
          ),
          ChoiceChip(
            label: const Text('Toyota Aqua photo'),
            selected: s.carPhoto != null,
            onSelected: (_) {
              if (s.carPhoto != null) return;
              const first = 'blue';
              s.carColor = aquaPaint(first)!.color;
              s.carPhoto = first;
            },
          ),
        ],
      ),
    );
  }
}

/// Paint choice for the built-in Aqua photo; also sets the car colour the
/// accent follows.
class AquaPaintPicker extends StatelessWidget {
  const AquaPaintPicker({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => Wrap(
        spacing: 14,
        runSpacing: 14,
        children: [
          for (final p in aquaPaints)
            Tooltip(
              message: p.label,
              child: GestureDetector(
                onTap: () {
                  s.carColor = p.color;
                  s.carPhoto = p.name;
                },
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: p.color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      width: s.carPhoto == p.name ? 4 : 1,
                      color: s.carPhoto == p.name ? accent : Colors.grey,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
