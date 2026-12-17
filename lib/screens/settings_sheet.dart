import 'package:flutter/material.dart';

import '../services/extra_bridge.dart';
import '../services/settings.dart';
import '../widgets/car_view.dart';
import '../widgets/dash_card.dart';
import 'set_wheels_page.dart';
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

/// Lets the driver pick a photo of their own car, then fit its wheels.
Future<void> chooseCarPhoto(BuildContext context) async {
  final path = await Extra.pickCarImage();
  if (path == null) return;
  AppSettings.instance.carImagePath = path;
  if (context.mounted) await SetWheelsPage.open(context);
}

/// Asks first, then goes back to the built-in picture.
Future<void> removeCarPhoto(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Remove your car photo?'),
      content: const Text(
        'The built-in picture you chose (if any) comes back. '
        'The photo is deleted from the launcher (the original '
        'stays wherever you picked it from).',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, true),
          child: const Text('Remove'),
        ),
      ],
    ),
  );
  final s = AppSettings.instance;
  final path = s.carImagePath;
  if (ok != true || path == null) return;
  s.carImagePath = null;
  s.carImageFlip = false;
  await Extra.deleteFile(path);
}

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

/// Paint choice for the built-in Aqua photo, by name; also sets the car
/// colour the accent follows.
class AquaPaintPicker extends StatelessWidget {
  const AquaPaintPicker({super.key, this.height});

  /// Stretch the colours to fill this height when there is room to spare.
  final double? height;

  static const _gap = 10.0;

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return LayoutBuilder(
      builder: (context, box) {
        final across = (box.maxWidth / 200).floor().clamp(1, 4);
        final width = (box.maxWidth - _gap * (across - 1)) / across - 0.01;
        final rows = (aquaPaints.length / across).ceil();
        final room = ((height ?? 0) - _gap * (rows - 1)) / rows;
        return ListenableBuilder(
          listenable: s,
          builder: (context, _) => Wrap(
            spacing: _gap,
            runSpacing: _gap,
            children: [
              for (final p in aquaPaints)
                SizedBox(
                  width: width,
                  height: room.clamp(52, 72),
                  child: _PaintTile(
                    paint: p,
                    selected: s.carPhoto == p.name,
                    onTap: () {
                      s.carColor = p.color;
                      s.carPhoto = p.name;
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _PaintTile extends StatelessWidget {
  const _PaintTile({
    required this.paint,
    required this.selected,
    required this.onTap,
  });

  final AquaPaint paint;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected
            ? accent.withValues(alpha: 0.18)
            : scheme.onSurface.withValues(alpha: 0.06),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: selected
              ? BorderSide(color: accent, width: 3)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                PaintDot(paint.color, size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      paint.label,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.check_rounded, color: accent),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A round sample of a paint, with an edge so black and white both show.
class PaintDot extends StatelessWidget {
  const PaintDot(this.color, {super.key, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.grey, width: 1.5),
    ),
  );
}
