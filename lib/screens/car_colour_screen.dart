import 'package:flutter/material.dart';

import '../services/settings.dart';
import '../widgets/car_turner.dart';
import '../widgets/car_view.dart';
import '../widgets/dash_card.dart';
import 'settings_sheet.dart';

/// Choose the built-in car's paint, with the car beside the colours. Each tap
/// is saved at once.
class CarColourScreen extends StatelessWidget {
  const CarColourScreen({super.key});

  /// Below this width the car sits above the colours.
  static const _wide = 720.0;

  static Future<void> open(BuildContext context) => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => const CarColourScreen()),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  iconSize: 30,
                  tooltip: 'Back',
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: () => Navigator.pop(context),
                ),
                const SizedBox(width: 8),
                Icon(Icons.palette_outlined, color: accent, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Colour',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(96, 48),
                    backgroundColor: accent,
                    foregroundColor: onAccent,
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Done', style: TextStyle(fontSize: 18)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => box.maxWidth < _wide
                    ? const SingleChildScrollView(
                        padding: EdgeInsets.only(bottom: 16),
                        child: Column(
                          children: [
                            _Car(fill: false),
                            SizedBox(height: 16),
                            AquaPaintPicker(),
                          ],
                        ),
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Expanded(
                            flex: 5,
                            child: Padding(
                              padding: EdgeInsets.only(bottom: 16),
                              child: _Car(fill: true),
                            ),
                          ),
                          const SizedBox(width: 20),
                          Expanded(
                            flex: 4,
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: AquaPaintPicker(
                                height: box.maxHeight - 16,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The car in its paint, with the paint's name above it.
class _Car extends StatefulWidget {
  const _Car({required this.fill});

  /// Use all the height there is.
  final bool fill;

  @override
  State<_Car> createState() => _CarState();
}

class _CarState extends State<_Car> {
  final _settings = AppSettings.instance;

  /// The paint on screen. A paint is mixed the first time it is picked, so
  /// the old one stays until the new one is ready, instead of no car at all.
  late AquaPaint? _shown = aquaPaint(_settings.carPhoto);

  @override
  void initState() {
    super.initState();
    _settings.addListener(_load);
  }

  @override
  void dispose() {
    _settings.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final paint = aquaPaint(_settings.carPhoto);
    if (paint == null || paint == _shown) return;
    await precacheImage(paint.imageFor(CarSide.right), context);
    // Another colour may have been picked meanwhile.
    if (mounted && _settings.carPhoto == paint.name) {
      setState(() => _shown = paint);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _settings;
    final fill = widget.fill;
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final car = AspectRatio(
          aspectRatio: CarTurner.pictureShape,
          child: CarView(
            color: s.carColor,
            night: Theme.of(context).brightness == Brightness.dark,
            side: CarSide.right, // shows the most paint
            example: _shown,
          ),
        );
        return Container(
          width: double.infinity,
          height: fill ? double.infinity : null,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: scheme.onSurface.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                aquaPaint(s.carPhoto)?.label ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (s.carName.isNotEmpty)
                Text(
                  s.carName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              if (fill)
                Expanded(child: Center(child: car))
              else ...[
                const SizedBox(height: 12),
                car,
              ],
            ],
          ),
        );
      },
    );
  }
}
