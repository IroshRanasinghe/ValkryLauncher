import 'package:flutter/material.dart';

import '../services/settings.dart';
import '../widgets/car_turner.dart';
import '../widgets/car_view.dart';
import '../widgets/dash_card.dart';
import 'car_colour_screen.dart';
import 'settings_screen.dart';
import 'settings_sheet.dart';

const _other = 'Other…';
const _engineSizes = [660, 1000, 1200, 1300, 1500, 1800, 2000, 2500, 3000];
const _oldestYear = 1980;

/// The driver's car at the top of Settings > Car: its picture and number
/// plate, and a tile for each detail. Tap anything to change it.
class CarProfileCard extends StatelessWidget {
  const CarProfileCard({super.key, required this.onChangePicture});

  /// Shows the photo and paint options.
  final VoidCallback onChangePicture;

  /// Below this width the car sits above the tiles.
  static const _wide = 720.0;

  @override
  Widget build(BuildContext context) => DashCard(
    child: LayoutBuilder(
      builder: (context, box) {
        final s = AppSettings.instance;
        final car = _CarPanel(onChangePicture: onChangePicture);
        if (box.maxWidth < _wide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [car, const SizedBox(height: 12), _Tiles(s, fill: false)],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: car),
              const SizedBox(width: 16),
              Expanded(child: _Tiles(s, fill: true)),
            ],
          ),
        );
      },
    ),
  );
}

/// The soft panel behind the car and behind each tile.
class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.onTap, this.strength = 0.06});

  final Widget child;
  final VoidCallback? onTap;
  final double strength;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: strength),
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    ),
  );
}

/// One line that shrinks a little when it is long, then ends in "…".
class _OneLine extends StatelessWidget {
  const _OneLine(this.text, this.style);

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 380),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
    ),
  );
}

class _CarPanel extends StatelessWidget {
  const _CarPanel({required this.onChangePicture});

  final VoidCallback onChangePicture;

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    final night = Theme.of(context).brightness == Brightness.dark;
    // Only the built-in car can be turned and painted.
    final paint = s.carImagePath == null ? s.carPaint : null;
    final name = _OneLine(
      s.carName.isEmpty ? 'Your car' : s.carName,
      const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
    );
    return _Panel(
      strength: 0.12,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (paint != null)
            CarTurner(night: night, heading: name)
          else ...[
            name,
            const SizedBox(height: 8),
            AspectRatio(
              aspectRatio: CarTurner.pictureShape,
              child: Center(
                child: CarView(color: s.carColor, night: night),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              _Plate(s),
              if (paint != null)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  icon: PaintDot(paint.color, size: 22),
                  label: const Text('Colour', style: TextStyle(fontSize: 16)),
                  onPressed: () => CarColourScreen.open(context),
                ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                icon: const Icon(Icons.photo_camera_back_outlined),
                label: Text(
                  s.hasCarPicture ? 'Picture' : 'Add picture',
                  style: const TextStyle(fontSize: 16),
                ),
                onPressed: onChangePicture,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The number plate, drawn like a real one.
class _Plate extends StatelessWidget {
  const _Plate(this.s);

  final AppSettings s;

  Future<void> _edit(BuildContext context) async {
    final v = await askText(
      context,
      'Number plate',
      s.carPlate,
      'e.g. CAB-1234',
    );
    if (v != null) s.carPlate = v;
  }

  @override
  Widget build(BuildContext context) {
    final plate = s.carPlate;
    if (plate.isEmpty) {
      return OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add number plate', style: TextStyle(fontSize: 16)),
        onPressed: () => _edit(context),
      );
    }
    const ink = Color(0xFF14161A);
    return Tooltip(
      message: 'Change number plate',
      child: Material(
        color: const Color(0xFFF7F7F2),
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _edit(context),
          child: Container(
            margin: const EdgeInsets.all(4),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            constraints: const BoxConstraints(minHeight: 40),
            decoration: BoxDecoration(
              border: Border.all(color: ink, width: 2),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: _OneLine(
                plate,
                const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.5,
                  color: ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tiles extends StatelessWidget {
  // Takes the settings so it is never const: a const widget would keep
  // showing the old values after an edit.
  const _Tiles(this.s, {required this.fill});

  final AppSettings s;

  /// Stretch the tiles to the height of the car beside them.
  final bool fill;

  @override
  Widget build(BuildContext context) {
    Widget row(Widget a, Widget b) {
      final r = IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: a),
            const SizedBox(width: 12),
            Expanded(child: b),
          ],
        ),
      );
      return fill ? Expanded(child: r) : r;
    }

    return Column(
      children: [
        row(
          _Tile(
            icon: Icons.sell_outlined,
            label: 'Brand',
            value: s.carBrand,
            onTap: () => editCarBrand(context),
          ),
          _Tile(
            icon: Icons.directions_car_rounded,
            label: 'Model',
            value: s.carModelName,
            onTap: () async {
              final v = await askText(
                context,
                'Model',
                s.carModelName,
                'e.g. Aqua, Vitz, Fit, Wagon R',
              );
              if (v != null) s.carModelName = v;
            },
          ),
        ),
        const SizedBox(height: 12),
        row(
          _Tile(
            icon: Icons.calendar_month_rounded,
            label: 'Year',
            value: s.carYear,
            onTap: () => _pickOrType(
              context,
              title: 'Year',
              value: s.carYear,
              choices: [
                for (var y = DateTime.now().year; y >= _oldestYear; y--) '$y',
              ],
              hint: 'e.g. 2015',
              number: true,
              onSave: (v) => s.carYear = v,
            ),
          ),
          _Tile(
            icon: Icons.settings_suggest_rounded,
            label: 'Engine size',
            value: s.engineSize,
            onTap: () => _pickOrType(
              context,
              title: 'Engine size',
              value: s.engineSize,
              choices: [for (final cc in _engineSizes) '$cc cc'],
              hint: 'e.g. 1500 cc or 1.5 L',
              onSave: (v) => s.engineSize = v,
            ),
          ),
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label, value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return _Panel(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(icon, color: accent, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, color: muted),
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: muted),
            ],
          ),
          const SizedBox(height: 12),
          value.isEmpty
              ? _OneLine('+ Not set', TextStyle(fontSize: 20, color: accent))
              : _OneLine(
                  value,
                  const TextStyle(fontSize: 26, fontWeight: FontWeight.w600),
                ),
        ],
      ),
    );
  }
}

/// Lets the driver pick their car's brand from a list, or type another.
Future<void> editCarBrand(BuildContext context) async {
  final s = AppSettings.instance;
  final picked = await SettingsPills<String>(
    values: [
      ...carBrands,
      if (s.carBrand.isNotEmpty && !carBrands.contains(s.carBrand)) s.carBrand,
      _other,
    ],
    selected: s.carBrand,
    label: (b) => b,
    onSelect: (_) {},
  ).choose(context, 'Brand');
  if (picked == null || !context.mounted) return;
  final v = picked == _other
      ? await askText(context, 'Car brand', s.carBrand, 'e.g. Proton')
      : picked;
  if (v != null) s.carBrand = v;
}

/// Offers [choices] in a grid, or "Other…" to type one.
Future<void> _pickOrType(
  BuildContext context, {
  required String title,
  required String value,
  required List<String> choices,
  required String hint,
  required ValueChanged<String> onSave,
  bool number = false,
}) async {
  // "1500CC" is the same choice as "1500 cc", shown the way it was typed.
  String plain(String v) => v.toLowerCase().replaceAll(' ', '');
  final listed = choices.any((c) => plain(c) == plain(value));
  final picked = await showDialog<String>(
    context: context,
    builder: (_) => _ChoiceGrid(
      title: title,
      selected: value,
      choices: [
        if (value.isNotEmpty && !listed) value,
        for (final c in choices) plain(c) == plain(value) ? value : c,
      ],
    ),
  );
  if (picked == null || !context.mounted) return;
  final v = picked == _other
      ? await askText(context, title, value, hint, number: number)
      : picked;
  if (v != null) onSave(v);
}

/// Big buttons to pick one value from; opens at the selected one.
class _ChoiceGrid extends StatefulWidget {
  const _ChoiceGrid({
    required this.title,
    required this.choices,
    required this.selected,
  });

  final String title, selected;
  final List<String> choices;

  @override
  State<_ChoiceGrid> createState() => _ChoiceGridState();
}

class _ChoiceGridState extends State<_ChoiceGrid> {
  final _selectedKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _selectedKey.currentContext;
      if (c != null) Scrollable.ensureVisible(c, alignment: 0.5);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Dialog(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 620,
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    icon: const Icon(Icons.edit_rounded),
                    label: const Text(_other, style: TextStyle(fontSize: 17)),
                    onPressed: () => Navigator.pop(context, _other),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: SingleChildScrollView(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      const gap = 10.0;
                      final across = box.maxWidth < 400 ? 3 : 4;
                      final width =
                          (box.maxWidth - gap * (across - 1)) / across - 0.01;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final c in widget.choices)
                            SizedBox(
                              key: c == widget.selected ? _selectedKey : null,
                              width: width,
                              height: 60,
                              child: FilledButton(
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  backgroundColor: c == widget.selected
                                      ? accent
                                      : scheme.onSurface.withValues(
                                          alpha: 0.08,
                                        ),
                                  foregroundColor: c == widget.selected
                                      ? onAccent
                                      : scheme.onSurface,
                                ),
                                onPressed: () => Navigator.pop(context, c),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    c,
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
