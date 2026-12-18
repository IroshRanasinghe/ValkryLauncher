import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/car_list.dart';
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

/// Lets the driver open the 3D car file the seller sent, and shows that car.
Future<void> openCarFile(BuildContext context) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  String? message;
  try {
    final folder = await Extra.openCarFile();
    if (folder == null) return;
    final paint = AppSettings.instance.useCarFile(folder);
    message = paint == null
        ? 'That is not a car file.'
        : '${paint.car.name} is ready. Use the arrows on the car to turn it.';
  } on PlatformException catch (e) {
    message = e.message ?? 'That file could not be opened.';
  }
  messenger?.showSnackBar(SnackBar(content: Text(message)));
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

/// The built-in car the seller set up (from the licence file), with a way to
/// take it off. Built-in cars aren't offered to pick: buyers add their own.
/// Shows nothing while there is none.
class CarModelPicker extends StatelessWidget {
  const CarModelPicker({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        if (s.carPaint == null) return const SizedBox.shrink();
        // Its name is already shown with the car.
        return Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.close_rounded),
            label: const Text('Remove car'),
            onPressed: () {
              final folder = s.carId == fileCarId ? s.carFile : null;
              s.carPhoto = null;
              if (folder != null) Extra.deleteCarFolder(folder);
            },
          ),
        );
      },
    );
  }
}

/// Paint choice for the built-in car, by name; also sets the car colour the
/// accent follows.
class CarPaintPicker extends StatelessWidget {
  const CarPaintPicker({super.key, this.height});

  /// Stretch the colours to fill this height when there is room to spare.
  final double? height;

  static const _gap = 10.0;

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return LayoutBuilder(
      builder: (context, box) => ListenableBuilder(
        listenable: s,
        builder: (context, _) {
          final paints = paintsOf(s.carPaint?.car ?? toyotaAqua);
          // A car file's car comes in one colour, as in its pictures.
          if (paints.length < 2) return const SizedBox.shrink();
          final across = (box.maxWidth / 200).floor().clamp(1, 4);
          final width = (box.maxWidth - _gap * (across - 1)) / across - 0.01;
          final rows = (paints.length / across).ceil();
          final room = ((height ?? 0) - _gap * (rows - 1)) / rows;
          return Wrap(
            spacing: _gap,
            runSpacing: _gap,
            children: [
              for (final p in paints)
                SizedBox(
                  width: width,
                  height: room.clamp(52, 72),
                  child: _PaintTile(
                    paint: p,
                    selected: s.carPaint == p,
                    onTap: () => s.useCarPaint(p),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _PaintTile extends StatelessWidget {
  const _PaintTile({
    required this.paint,
    required this.selected,
    required this.onTap,
  });

  final CarPaint paint;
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
