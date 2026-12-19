import 'package:flutter/material.dart';

import 'camera_settings_page.dart';
import 'package:geolocator/geolocator.dart';

import '../services/car_start.dart';
import '../services/child_lock.dart';
import '../services/extra_bridge.dart';
import '../services/map_style.dart';
import '../services/licence_code.dart' show groupCode;
import '../services/native_bridge.dart';
import '../services/remote_config.dart';
import '../services/settings.dart';
import '../services/trip_log.dart';
import '../services/route_store.dart';
import '../services/units.dart';
import '../widgets/car_view.dart';
import '../widgets/dash_card.dart';
import 'apps_screen.dart';
import 'car_link_page.dart';
import 'car_profile_card.dart';
import 'equalizer_panel.dart';
import 'gps_status_screen.dart';
import 'licence_screen.dart';
import 'phone_link_page.dart';
import 'head_unit_log_screen.dart';
import 'problem_report_screen.dart';
import 'service_page.dart';
import 'set_wheels_page.dart';
import 'settings_sheet.dart';
import 'setup_screen.dart';
import 'start_splash.dart';
import 'steering_wheel_page.dart';
import 'tyres_page.dart';
import 'update_section.dart';
import 'welcome_voice_settings.dart';

enum SettingsSection {
  look('Appearance', Icons.wb_sunny_outlined),
  driving('Driving', Icons.speed_rounded),
  sound('Sound', Icons.equalizer_rounded),
  start('Music & car start', Icons.music_note_outlined),
  car('Car', Icons.directions_car_outlined),
  wheel('Steering wheel', Icons.adjust_rounded),
  service('Service', Icons.build_outlined),
  link('Doors & car data', Icons.sensors_rounded),
  tyres('Tyres', Icons.tire_repair_rounded),
  camera('Reverse camera', Icons.videocam_outlined),
  phoneLink('CarPlay & Android Auto', Icons.phone_iphone_rounded),
  app('App', Icons.settings_outlined);

  const SettingsSection(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Full-screen settings: big tiles first, and each tile opens its own page
/// of short rows.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.section});

  /// Open straight on this page (back then closes settings).
  final SettingsSection? section;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late SettingsSection? _section = widget.section;

  void _back() {
    if (widget.section != null || _section == null) {
      Navigator.pop(context);
    } else {
      setState(() => _section = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final section = _section;
    return PopScope(
      canPop: widget.section != null || section == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _section = null);
      },
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (section != null) ...[
                      IconButton(
                        iconSize: 30,
                        tooltip: 'Back',
                        icon: const Icon(Icons.arrow_back_rounded),
                        onPressed: _back,
                      ),
                      const SizedBox(width: 8),
                      Icon(section.icon, color: accent, size: 30),
                      const SizedBox(width: 12),
                    ],
                    Text(
                      section?.label ?? 'Settings',
                      style: t.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    if (section == SettingsSection.service) ...[
                      const OdometerButton(),
                      const SizedBox(width: 12),
                    ],
                    IconButton.filledTonal(
                      iconSize: 30,
                      tooltip: 'Close',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: section == null
                      ? _tiles()
                      : ListenableBuilder(
                          listenable: AppSettings.instance,
                          // New page widgets each time (not const), so the
                          // page redraws as soon as a setting changes.
                          // ignore: prefer_const_constructors
                          builder: (context, _) => SingleChildScrollView(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: switch (section) {
                              SettingsSection.look => _LookPage(),
                              SettingsSection.driving => _DrivingPage(),
                              SettingsSection.sound => EqualizerPanel(),
                              SettingsSection.start => _StartPage(),
                              SettingsSection.car => _CarPage(),
                              SettingsSection.wheel => SteeringWheelPage(),
                              SettingsSection.link => CarLinkPage(),
                              SettingsSection.tyres => TyresPage(),
                              SettingsSection.camera => CameraSettingsPage(),
                              SettingsSection.phoneLink => PhoneLinkPage(),
                              SettingsSection.service => ServicePage(),
                              SettingsSection.app => _AppPage(),
                            },
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tiles() => LayoutBuilder(
    builder: (context, box) {
      const gap = 16.0;
      final cols = box.maxWidth > 900 ? 6 : 3;
      final rows = (SettingsSection.values.length / cols).ceil();
      final w = (box.maxWidth - gap * (cols - 1)) / cols;
      final h = ((box.maxHeight - 16 - gap * (rows - 1)) / rows).clamp(
        110.0,
        200.0,
      );
      return SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final s in SettingsSection.values)
              SizedBox(
                width: w,
                height: h,
                child: _SectionTile(s, () => setState(() => _section = s)),
              ),
          ],
        ),
      );
    },
  );
}

class _SectionTile extends StatelessWidget {
  const _SectionTile(this.section, this.onTap);

  final SettingsSection section;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Smaller on short screens (800x480), so the name still fits.
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(section.icon, color: accent, size: 32),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                section.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Building blocks

class SettingsGroup extends StatelessWidget {
  const SettingsGroup(this.title, this.children, {super.key});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: CardLabel(title),
          ),
          DashCard(
            padding: 0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0)
                    const Divider(height: 1, indent: 20, endIndent: 20),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 4,
                    ),
                    child: children[i],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const _titleStyle = TextStyle(fontSize: 18, fontWeight: FontWeight.w600);

/// One setting. A choice list sits on one line: title on the left, the
/// current value on the right, tap to change. Anything else (sliders,
/// colour dots, buttons) goes under the title.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.child,
  });

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = child;
    if (c is SettingsPills) return c.asRow(context, title, subtitle);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: _titleStyle),
          if (subtitle != null) _Subtitle(subtitle!),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _Subtitle extends StatelessWidget {
  const _Subtitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 2),
    child: Text(
      text,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 14,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

/// A choice of options. Shows the current one; tapping opens the list.
class SettingsPills<T> extends StatelessWidget {
  const SettingsPills({
    super.key,
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelect,
    this.dot,
  });

  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onSelect;
  final Color? Function(T)? dot;

  String get _current => values.contains(selected) ? label(selected) : 'Choose';

  Widget _value(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (dot?.call(selected) != null) ...[
        CircleAvatar(radius: 7, backgroundColor: dot!(selected)),
        const SizedBox(width: 8),
      ],
      Flexible(
        child: Text(
          _current,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 17, color: accent),
        ),
      ),
      const SizedBox(width: 4),
      Icon(
        Icons.chevron_right_rounded,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ],
  );

  /// The whole line: title (and subtitle) on the left, value on the right.
  Widget asRow(BuildContext context, String title, String? subtitle) => InkWell(
    borderRadius: BorderRadius.circular(12),
    onTap: () => _pick(context, title),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: _titleStyle),
                if (subtitle != null) _Subtitle(subtitle),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Flexible(
            flex: 2,
            child: Align(
              alignment: Alignment.centerRight,
              child: _value(context),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _pick(context, null),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: _value(context),
      ),
    ),
  );

  Future<void> _pick(BuildContext context, String? title) async {
    final picked = await choose(context, title);
    if (picked != null && picked != selected) onSelect(picked);
  }

  /// Opens the list of choices; null when closed without picking.
  Future<T?> choose(BuildContext context, String? title) {
    return showDialog<T>(
      context: context,
      builder: (context) {
        final size = MediaQuery.sizeOf(context);
        return Dialog(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 620,
              maxHeight: size.height * 0.85,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (title != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
                    children: [
                      for (final v in values)
                        ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          selected: v == selected,
                          selectedColor: accent,
                          leading: dot?.call(v) == null
                              ? null
                              : CircleAvatar(
                                  radius: 10,
                                  backgroundColor: dot!(v),
                                ),
                          title: Text(
                            label(v),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          trailing: v == selected
                              ? Icon(Icons.check_rounded, color: accent)
                              : null,
                          onTap: () => Navigator.pop(context, v),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class SettingsSwitch extends StatelessWidget {
  const SettingsSwitch({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    activeThumbColor: Colors.white,
    activeTrackColor: accent,
    title: Text(title, style: _titleStyle),
    subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
    value: value,
    onChanged: onChanged,
  );
}

class SettingsLink extends StatelessWidget {
  const SettingsLink(
    this.icon,
    this.title,
    this.subtitle,
    this.onTap, {
    super.key,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: accent),
    title: Text(title, style: _titleStyle),
    subtitle: subtitle == null ? null : Text(subtitle!),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: onTap,
  );
}

const carBrands = [
  'Toyota',
  'Honda',
  'Suzuki',
  'Nissan',
  'Mitsubishi',
  'Mazda',
  'Daihatsu',
  'Perodua',
  'Hyundai',
  'Kia',
  'Micro',
  'Tata',
  'BMW',
  'Mercedes-Benz',
  'Audi',
];

/// Asks the driver to type one value. Null when cancelled.
Future<String?> askText(
  BuildContext context,
  String title,
  String value,
  String hint, {
  bool number = false,
}) {
  final c = TextEditingController(text: value);
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 460,
        child: TextField(
          controller: c,
          autofocus: true,
          keyboardType: number ? TextInputType.number : TextInputType.text,
          textCapitalization: TextCapitalization.words,
          style: const TextStyle(fontSize: 20),
          decoration: InputDecoration(hintText: hint),
          onSubmitted: (v) => Navigator.pop(d, v.trim()),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, c.text.trim()),
          child: const Text('Save'),
        ),
      ],
    ),
  );
}

/// A setting typed in by the driver (model, year, name...).
class _TextRow extends StatelessWidget {
  const _TextRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.hint,
    required this.onSave,
  });

  final IconData icon;
  final String title, value, hint;
  final ValueChanged<String> onSave;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: accent, size: 30),
    title: Text(
      title,
      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
    ),
    subtitle: Text(
      value.isEmpty ? hint : value,
      style: const TextStyle(fontSize: 16),
    ),
    trailing: OutlinedButton(
      onPressed: () async {
        final v = await askText(context, title, value, hint);
        if (v != null) onSave(v);
      },
      child: Text(value.isEmpty ? 'Set' : 'Change'),
    ),
  );
}

/// An address used by "Go home" / "navigate to work".
class _AddressRow extends StatelessWidget {
  const _AddressRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.onSave,
  });

  final IconData icon;
  final String title;
  final String value;
  final ValueChanged<String> onSave;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: accent, size: 30),
    title: Text(
      title,
      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
    ),
    subtitle: Text(
      value.isEmpty
          ? 'Not set: used by "Go home" and voice "navigate home"'
          : value,
    ),
    trailing: OutlinedButton(
      onPressed: () async {
        final c = TextEditingController(text: value);
        final v = await showDialog<String>(
          context: context,
          builder: (d) => AlertDialog(
            title: Text('$title address'),
            content: SizedBox(
              width: 480,
              child: TextField(
                controller: c,
                autofocus: true,
                style: const TextStyle(fontSize: 20),
                decoration: const InputDecoration(
                  hintText: 'Street, town or a place name',
                ),
                onSubmitted: (v) => Navigator.pop(d, v),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(d, c.text),
                child: const Text('Save'),
              ),
            ],
          ),
        );
        if (v != null) onSave(v);
      },
      child: Text(value.isEmpty ? 'Set' : 'Change'),
    ),
  );
}

// ---------------------------------------------------------------------------
// Pages

class _LookPage extends StatelessWidget {
  const _LookPage();

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return Column(
      children: [
        SettingsGroup('Home screen', [
          SettingsRow(
            title: 'Layout',
            child: SettingsPills<HomeLayout>(
              values: s.layouts,
              selected: s.layout,
              label: (l) => l.label,
              onSelect: (l) => s.layout = l,
            ),
          ),
          SettingsRow(
            title: 'Theme',
            subtitle: switch (s.theme) {
              ThemeChoice.followCar =>
                'Follows the head unit\'s night mode or the headlights',
              _ => 'Auto goes dark after sunset',
            },
            child: SettingsPills<ThemeChoice>(
              values: ThemeChoice.values,
              selected: s.theme,
              label: (v) => switch (v) {
                ThemeChoice.auto => 'Auto',
                ThemeChoice.followCar => 'Follow car',
                ThemeChoice.day => 'Day',
                ThemeChoice.night => 'Night',
              },
              onSelect: (v) => s.theme = v,
            ),
          ),
          SettingsRow(
            title: 'Accent colour',
            child: SettingsPills<AccentChoice>(
              values: AccentChoice.values,
              selected: s.accentChoice,
              label: (a) => a.label,
              dot: (a) => a.color ?? s.carColor,
              onSelect: (a) => s.accentChoice = a,
            ),
          ),
          SettingsRow(
            title: 'Map style',
            subtitle:
                'The map of your trips. Auto is Silver by day and Carbon at night.',
            child: SettingsPills<MapStyle>(
              values: MapStyle.values,
              selected: s.mapStyle,
              label: (m) => m.label,
              dot: (m) => m == MapStyle.auto ? null : m.route ?? accent,
              onSelect: (m) => s.mapStyle = m,
            ),
          ),
          if (HomeLayout.offersOldLook)
            SettingsRow(
              title: 'Speed dial',
              child: SettingsPills<bool>(
                values: const [true, false],
                selected: s.segmentedDial,
                label: (v) => v ? 'Segmented' : 'Smooth arc',
                onSelect: (v) => s.segmentedDial = v,
              ),
            ),
          SettingsRow(
            title: 'Panels',
            child: SettingsPills<bool>(
              values: const [true, false],
              selected: s.flatCards,
              label: (v) => v ? 'Flat' : 'Glass',
              onSelect: (v) => s.flatCards = v,
            ),
          ),
          SettingsSwitch(
            title: 'Car data on the home screen',
            subtitle:
                'Coolant, battery and fuel economy chips over the car. Warnings such '
                'as check engine or service due always show.',
            value: s.homeCarData,
            onChanged: (v) => s.homeCarData = v,
          ),
          SettingsSwitch(
            title: 'Speed colours',
            subtitle:
                'Halo\'s speed dial turns green at a steady speed, accent when '
                'speeding up and red when accelerating hard',
            value: s.speedColors,
            onChanged: (v) => s.speedColors = v,
          ),
          SettingsRow(
            title: 'Wallpaper',
            subtitle: 'Your own picture behind the home screen',
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.image_outlined),
                  label: Text(
                    s.wallpaperPath == null ? 'Choose picture' : 'Change',
                  ),
                  onPressed: () async {
                    final p = await Extra.pickWallpaper();
                    if (p != null) s.wallpaperPath = p;
                  },
                ),
                if (s.wallpaperPath != null) ...[
                  OutlinedButton(
                    onPressed: () => s.wallpaperPath = null,
                    child: const Text('Remove'),
                  ),
                  const SizedBox(width: 8),
                  const Text('Darken'),
                  SizedBox(
                    width: 220,
                    child: Slider(
                      activeColor: accent,
                      max: 0.8,
                      value: s.wallpaperDim,
                      onChanged: (v) => s.wallpaperDim = v,
                    ),
                  ),
                ],
              ],
            ),
          ),
          SettingsRow(
            title: 'Screensaver',
            subtitle:
                'A dim clock after this long without a touch while parked',
            child: SettingsPills<int>(
              values: const [0, 1, 3, 5, 10],
              selected: s.screensaverMinutes,
              label: (v) => v == 0 ? 'Off' : '$v min',
              onSelect: (v) => s.screensaverMinutes = v,
            ),
          ),
          if (HomeLayout.offersOldLook)
            SettingsRow(
              title: 'Dock icons',
              child: SettingsPills<DockStyle>(
                values: DockStyle.values,
                selected: s.dockStyle,
                label: (d) => switch (d) {
                  DockStyle.appIcons => 'App icons',
                  DockStyle.lineIcons => 'Line icons',
                },
                onSelect: (d) => s.dockStyle = d,
              ),
            ),
        ]),
        SettingsGroup('Car on screen', [
          SettingsRow(
            title: 'See it move',
            subtitle:
                'The car only moves while you drive. This plays a short '
                'pretend drive: pull away, cruise and brake.',
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: accent),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Preview'),
              onPressed: () => _previewMotion(context),
            ),
          ),
          SettingsSwitch(
            title: 'Turning wheels',
            subtitle: s.carImagePath != null && s.carWheels == null
                ? 'Your photo needs its wheels marked first: tap "Set wheels" '
                      'under Car picture'
                : 'The wheels turn while you drive',
            value: s.turningWheels,
            onChanged: (v) => s.turningWheels = v,
          ),
          SettingsSwitch(
            title: 'Body movement',
            subtitle:
                'The car dips when you brake, squats when you pull away and '
                'rides with the road',
            value: s.bodyMovement,
            onChanged: (v) => s.bodyMovement = v,
          ),
          if (s.bodyMovement) ...[
            SettingsRow(
              title: 'Suspension',
              subtitle: 'Or set the dive, squat and road bounce yourself',
              child: SettingsPills<Suspension>(
                values: Suspension.values,
                selected: s.suspension,
                label: (v) => v.label,
                onSelect: (v) => s.suspension = v,
              ),
            ),
            for (final (key, title, sub, value) in [
              (
                'brakeDive',
                'Braking dive',
                'How far the nose dips when you brake',
                s.brakeDive,
              ),
              (
                'accelSquat',
                'Acceleration squat',
                'How far the back sinks when you pull away',
                s.accelSquat,
              ),
              (
                'roadBounce',
                'Road bounce',
                'How much the car rides with the road while moving',
                s.roadBounce,
              ),
            ])
              SettingsRow(
                title: title,
                subtitle: sub,
                child: Row(
                  children: [
                    Expanded(
                      child: Slider(
                        activeColor: accent,
                        max: 300,
                        divisions: 60,
                        value: value.clamp(0, 300).toDouble(),
                        onChanged: (v) => s.setSuspensionAmount(key, v.round()),
                      ),
                    ),
                    SizedBox(
                      width: 64,
                      child: Text('$value %', textAlign: TextAlign.end),
                    ),
                  ],
                ),
              ),
          ],
          SettingsSwitch(
            title: 'Road in the headlights',
            subtitle:
                'At night the road slides past in the headlights as you drive',
            value: s.nightRoad,
            onChanged: (v) => s.nightRoad = v,
          ),
        ]),
        SettingsGroup('Swipe gestures', [
          for (final sw in Swipe.values)
            SettingsRow(
              title: sw.label,
              child: SettingsPills<GestureAction>(
                values: GestureAction.values,
                selected: s.gesture(sw),
                label: (a) => a.label,
                onSelect: (a) => s.setGesture(sw, a),
              ),
            ),
        ]),
      ],
    );
  }
}

class _DrivingPage extends StatelessWidget {
  const _DrivingPage();

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return Column(
      children: [
        SettingsGroup('Speed', [
          SettingsRow(
            title: 'Units',
            subtitle: 'Used on every screen, the speed alert and the bubble',
            child: SettingsPills<bool>(
              values: const [false, true],
              selected: s.miles,
              label: (v) => v ? 'mph and miles' : 'km/h and km',
              onSelect: (v) => s.miles = v,
            ),
          ),
          SettingsRow(
            title: 'Match my car\'s meter',
            subtitle:
                'When GPS says 50, what does your car\'s meter show? The speed '
                'dials, bubble and speed alert then follow your meter. Most '
                'meters read a little high, so this can be above your real '
                'speed. Trips keep the GPS speed.',
            child: SettingsPills<int>(
              values: [for (var v = 50; v <= 60; v++) v],
              selected: s.meterAt50,
              label: (v) => v == 50 ? 'Off' : '$v',
              onSelect: (v) => s.meterAt50 = v,
            ),
          ),
          SettingsLink(
            Icons.satellite_alt_rounded,
            'GPS status',
            'The satellites your GPS hears, signal and accuracy',
            () => GpsStatusScreen.open(context),
          ),
          SettingsSwitch(
            title: 'Road speed limits',
            subtitle:
                'Shows the limit of the road you\'re on (from OpenStreetMap) '
                'next to the speed dial. Needs internet; roads without a limit '
                'on the map use the speed alert below.',
            value: s.roadLimits,
            onChanged: (v) => s.roadLimits = v,
          ),
          SettingsRow(
            title: 'Warn when over by',
            subtitle:
                'The chime plays once when you pass the limit plus this margin',
            child: SettingsPills<int>(
              values: Units.choices(
                const [0, 3, 5, 10, 15],
                const [0, 2, 3, 5, 10],
                s.limitMargin,
              ),
              selected: s.limitMargin,
              label: (v) => v == 0 ? 'Right at the limit' : Units.speed(v),
              onSelect: (v) => s.limitMargin = v,
            ),
          ),
          SettingsRow(
            title: 'Speed alert',
            subtitle:
                'Your own limit, used where the road\'s limit isn\'t known',
            child: SettingsPills<int>(
              values: Units.choices(
                const [0, 50, 60, 70, 80, 90, 100, 110, 120],
                const [0, 20, 30, 40, 50, 60, 70, 80],
                s.speedLimit,
              ),
              selected: s.speedLimit,
              label: (v) => v == 0 ? 'Off' : Units.speed(v),
              onSelect: (v) => s.speedLimit = v,
            ),
          ),
          SettingsSwitch(
            title: 'Reset trip on car start',
            subtitle: 'Trip distance and drive time start from zero each drive',
            value: s.resetTripOnStart,
            onChanged: (v) => s.resetTripOnStart = v,
          ),
        ]),
        SettingsGroup('Reminders', [
          SettingsRow(
            title: 'Break reminder',
            subtitle:
                'Suggests a stop after this long at the wheel. A stop of '
                '10 minutes or more resets it.',
            child: SettingsPills<double>(
              values: const [0, 1, 1.5, 2, 3],
              selected: s.breakHours,
              label: (v) => v == 0
                  ? 'Off'
                  : (v == 1.5
                        ? '1½ hours'
                        : '${v.round()} hour${v == 1 ? '' : 's'}'),
              onSelect: (v) => s.breakHours = v,
            ),
          ),
          SettingsSwitch(
            title: 'Headlights reminder',
            subtitle:
                'A reminder at dusk when you\'re driving. Not shown while the '
                'launcher can see that they\'re on.',
            value: s.lightsReminder,
            onChanged: (v) => s.lightsReminder = v,
          ),
          SettingsSwitch(
            title: 'Drive score & tips',
            subtitle:
                'After each drive: a score out of 100 for braking, starts, '
                'speeding and idling, and one tip',
            value: s.driveScoreTips,
            onChanged: (v) => s.driveScoreTips = v,
          ),
        ]),
        SettingsGroup('Fuel', [
          SettingsRow(
            title: 'Tank size',
            subtitle: 'Used to work out the range (Aqua: 36 L)',
            child: SettingsPills<int>(
              values: const [32, 36, 40, 45, 50, 60],
              selected: s.tankLiters,
              label: (v) => '$v L',
              onSelect: (v) => s.tankLiters = v,
            ),
          ),
          SettingsRow(
            title: 'Low fuel warning',
            subtitle:
                'Warns when the range drops below this, with a button to '
                'find the nearest fuel station. Uses the OBD fuel gauge, or '
                'your fill-ups when there\'s no adapter.',
            child: SettingsPills<int>(
              values: Units.choices(
                const [0, 30, 50, 80, 100],
                const [0, 20, 30, 50, 60],
                s.lowFuelKm,
              ),
              selected: s.lowFuelKm,
              label: (v) => v == 0 ? 'Off' : Units.distance(v, digits: 0),
              onSelect: (v) => s.lowFuelKm = v,
            ),
          ),
        ]),
        SettingsGroup('Places', [
          _AddressRow(
            icon: Icons.home_rounded,
            title: 'Home',
            value: s.homeAddress,
            onSave: (v) => s.homeAddress = v,
          ),
          _AddressRow(
            icon: Icons.work_rounded,
            title: 'Work',
            value: s.workAddress,
            onSave: (v) => s.workAddress = v,
          ),
        ]),
        SettingsGroup('Messages', [
          SettingsSwitch(
            title: 'Message pop-ups',
            subtitle:
                'WhatsApp, SMS, Telegram, Viber and Messenger messages appear '
                'on the home screen for 10 seconds. Tap to open the chat.',
            value: s.messagePopups,
            onChanged: (v) => s.messagePopups = v,
          ),
          SettingsRow(
            title: 'Read messages aloud',
            subtitle:
                'Works in any app, even with Maps on screen. Needs now-playing '
                'access (notification access).',
            child: SettingsPills<int>(
              values: const [0, 1, 2],
              selected: s.messageRead,
              label: (v) => switch (v) {
                0 => 'Off',
                1 => 'Who it\'s from',
                _ => 'Whole message',
              },
              onSelect: (v) => s.messageRead = v,
            ),
          ),
        ]),
        SettingsGroup('Screen brightness', [
          SettingsSwitch(
            title: 'Automatic day / night brightness',
            subtitle:
                'Bright by day, dimmer after sunset so the screen doesn\'t dazzle '
                'at night. Needs permission to change system settings.',
            value: s.autoBrightness,
            onChanged: (v) async {
              if (v && !await Extra.canWriteSettings()) {
                await Extra.openWriteSettings();
              }
              s.autoBrightness = v;
            },
          ),
          if (s.autoBrightness) ...[
            SettingsRow(
              title: 'Day',
              child: SettingsPills<int>(
                values: const [60, 80, 100],
                selected: s.dayBrightness,
                label: (v) => '$v%',
                onSelect: (v) => s.dayBrightness = v,
              ),
            ),
            SettingsRow(
              title: 'Night',
              child: SettingsPills<int>(
                values: const [10, 20, 35, 50],
                selected: s.nightBrightness,
                label: (v) => '$v%',
                onSelect: (v) => s.nightBrightness = v,
              ),
            ),
          ],
        ]),
        SettingsGroup('Floating speed', [
          SettingsSwitch(
            title: 'Speed bubble over other apps',
            subtitle:
                'A small speedometer stays on top of Maps, YouTube and other '
                'apps. Drag it anywhere; tap it to come back home. Turns red '
                'over the speed alert.',
            value: s.floatingSpeed,
            onChanged: (v) async {
              if (v && !await Extra.canOverlay()) {
                await Extra.openOverlaySettings();
              }
              s.floatingSpeed = v;
            },
          ),
          if (s.floatingSpeed)
            SettingsRow(
              title: 'Bubble size',
              child: SettingsPills<int>(
                values: const [72, 96, 128],
                selected: s.floatingSize,
                label: (v) => switch (v) {
                  72 => 'Small',
                  96 => 'Medium',
                  _ => 'Large',
                },
                onSelect: (v) => s.floatingSize = v,
              ),
            ),
        ]),
        SettingsGroup('Split screen', [
          SettingsRow(
            title: 'Apps for the split-screen button',
            subtitle:
                'Opens both side by side. Works on head units with split-screen '
                'support (most Android 9+ units).',
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _AppPickButton(
                  label: 'Left',
                  package: s.splitLeft,
                  onPicked: (p) => s.setSplit(left: p),
                ),
                _AppPickButton(
                  label: 'Right',
                  package: s.splitRight,
                  onPicked: (p) => s.setSplit(right: p),
                ),
              ],
            ),
          ),
        ]),
        SettingsGroup('Location', [
          const SettingsLink(
            Icons.location_on_outlined,
            'Location access',
            'Needed for speed, trip, heading and weather',
            Geolocator.openAppSettings,
          ),
        ]),
      ],
    );
  }
}

class _StartPage extends StatelessWidget {
  const _StartPage();

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return Column(
      children: [
        SettingsGroup('When the car starts', [
          SettingsSwitch(
            title: 'Resume the music',
            subtitle:
                'Carries on with the song from the last drive. Turns the '
                'radio off',
            value: s.startMusic,
            onChanged: (v) => s.startMusic = v,
          ),
          SettingsSwitch(
            title: 'Play the radio',
            subtitle: switch (s.dockApp('radio')) {
              null || 'builtin:radio' =>
                'The last internet radio station. Turns the music off',
              final pkg =>
                'Opens ${NativeBridge.findApp(pkg)?.label ?? 'the radio app'}. '
                    'Turns the music off',
            },
            value: s.startRadio,
            onChanged: (v) => s.startRadio = v,
          ),
          SettingsSwitch(
            title: 'Open navigation',
            subtitle: 'Opens the map app on the dock',
            value: s.startNav,
            onChanged: (v) => s.startNav = v,
          ),
          SettingsSwitch(
            title: 'Open Car Launcher last',
            subtitle:
                'Comes back to the home screen once the rest has run. '
                'Navigation keeps going behind it',
            value: s.startEndHome,
            onChanged: (v) => s.startEndHome = v,
          ),
          SettingsRow(
            title: 'Also open these apps',
            subtitle:
                'Opened one after another before the music, radio and '
                'navigation, e.g. a dashcam or OBD app',
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final pkg in s.startApps)
                  InputChip(
                    avatar: NativeBridge.findApp(pkg) == null
                        ? null
                        : Image.memory(NativeBridge.findApp(pkg)!.icon),
                    label: Text(NativeBridge.findApp(pkg)?.label ?? pkg),
                    onDeleted: () => s.startApps = [
                      for (final p in s.startApps)
                        if (p != pkg) p,
                    ],
                  ),
                if (s.startApps.length < 4)
                  ActionChip(
                    avatar: const Icon(Icons.add_rounded),
                    label: const Text('Add app'),
                    onPressed: () async {
                      final picked = await Navigator.push<String>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const AppsScreen(pickMode: true),
                        ),
                      );
                      if (picked != null && !s.startApps.contains(picked)) {
                        s.startApps = [...s.startApps, picked];
                      }
                    },
                  ),
              ],
            ),
          ),
          if (s.startApps.isNotEmpty)
            SettingsSwitch(
              title: 'Come back to the home screen afterwards',
              subtitle: 'The apps keep running in the background',
              value: s.startReturnHome,
              onChanged: (v) => s.startReturnHome = v,
            ),
          const SettingsLink(
            Icons.play_circle_outline_rounded,
            'Try it now',
            'Runs the car-start steps as if the car just started',
            CarStart.run,
          ),
        ]),
        // Not const: redraws with the page when a setting changes.
        // ignore: prefer_const_constructors
        WelcomeVoiceSettings(),
        SettingsGroup('Music', [
          const SettingsLink(
            Icons.music_note_outlined,
            'Now-playing access',
            'Shows the song, cover and controls on the home screen. '
                'Also needed for the next-turn card.',
            NativeBridge.openNotificationAccess,
          ),
        ]),
        SettingsGroup('Volume', [
          SettingsSwitch(
            title: 'Volume button',
            subtitle:
                'In the top bar. Its ring shows the level. Tap for the '
                'volume, hold to mute.',
            value: s.volumeButton,
            onChanged: (v) => s.volumeButton = v,
          ),
          SettingsSwitch(
            title: 'Two fingers up or down for volume',
            subtitle: 'Anywhere on the home screen.',
            value: s.twoFingerVolume,
            onChanged: (v) => s.twoFingerVolume = v,
          ),
          SettingsSwitch(
            title: 'Two fingers right or left for music',
            subtitle:
                'Right for the next song or station, left for the one '
                'before.',
            value: s.twoFingerMusic,
            onChanged: (v) => s.twoFingerMusic = v,
          ),
          SettingsSwitch(
            title: 'Our volume pop-up',
            subtitle:
                "The volume keys show Car Launcher's own pop-up instead of "
                "Android's, while Car Launcher is open.",
            value: s.ownVolumePopup,
            onChanged: (v) => s.ownVolumePopup = v,
          ),
        ]),
      ],
    );
  }
}

class _CarPage extends StatefulWidget {
  const _CarPage();

  @override
  State<_CarPage> createState() => _CarPageState();
}

class _CarPageState extends State<_CarPage> {
  final _pictureKey = GlobalKey();

  void _showPicture() => Scrollable.ensureVisible(
    _pictureKey.currentContext!,
    duration: const Duration(milliseconds: 350),
    curve: Curves.easeInOut,
  );

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(left: 4, bottom: 8),
                child: CardLabel('Your car'),
              ),
              CarProfileCard(onChangePicture: _showPicture),
            ],
          ),
        ),
        SettingsGroup('You', [
          _TextRow(
            icon: Icons.person_rounded,
            title: 'Your name',
            value: s.userName,
            hint: 'Used in "Good morning, …" and on the welcome screen',
            onSave: (v) => s.userName = v,
          ),
        ]),
        SettingsGroup('Welcome screen', [
          SettingsSwitch(
            title: 'Show when the launcher opens',
            subtitle:
                'Your car, its brand and model, and a greeting. '
                'Tap it to skip.',
            value: s.startSplash,
            onChanged: (v) => s.startSplash = v,
          ),
          SettingsRow(
            title: 'Style',
            child: SettingsPills<SplashStyle>(
              values: SplashStyle.values,
              selected: s.splashStyle,
              label: (v) => v.label,
              onSelect: (v) => s.splashStyle = v,
            ),
          ),
          SettingsRow(
            title: 'Show for',
            child: SettingsPills<int>(
              values: const [3, 4, 6, 8],
              selected: s.splashSeconds,
              label: (v) => '$v seconds',
              onSelect: (v) => s.splashSeconds = v,
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.all(16),
              ),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Preview', style: TextStyle(fontSize: 17)),
              onPressed: () => StartSplash.show(force: true),
            ),
          ),
        ]),
        SettingsGroup(key: _pictureKey, 'Car picture', [
          SettingsRow(
            title: 'Your own photo',
            subtitle:
                'A side view works best, ideally a cut-out PNG with a '
                'transparent background (remove.bg makes one free).',
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    padding: const EdgeInsets.all(16),
                  ),
                  icon: const Icon(Icons.add_photo_alternate_rounded),
                  label: Text(
                    s.carImagePath == null ? 'Choose a photo' : 'Change photo',
                    style: const TextStyle(fontSize: 17),
                  ),
                  onPressed: () => chooseCarPhoto(context),
                ),
                if (s.carImagePath != null) ...[
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.all(16),
                    ),
                    icon: const Icon(Icons.tire_repair_rounded),
                    label: Text(
                      s.carWheels == null ? 'Set wheels' : 'Adjust wheels',
                      style: const TextStyle(fontSize: 17),
                    ),
                    onPressed: () => SetWheelsPage.open(context),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.all(16),
                    ),
                    icon: const Icon(Icons.flip_rounded),
                    label: const Text('Flip', style: TextStyle(fontSize: 17)),
                    onPressed: () => s.carImageFlip = !s.carImageFlip,
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.all(16),
                      foregroundColor: alertRed,
                    ),
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text(
                      'Remove photo',
                      style: TextStyle(fontSize: 17),
                    ),
                    onPressed: () => removeCarPhoto(context),
                  ),
                ],
              ],
            ),
          ),
          SettingsRow(
            title: '3D car file',
            subtitle:
                'Your seller can make your own car that turns all the way '
                'round. Open the .car file they send you.',
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.all(16),
                ),
                icon: const Icon(Icons.view_in_ar_rounded),
                label: const Text(
                  'Open car file',
                  style: TextStyle(fontSize: 17),
                ),
                onPressed: () => openCarFile(context),
              ),
            ),
          ),
          if (s.carImagePath == null && s.carPaint != null) ...[
            SettingsRow(
              title: 'Set up for you',
              subtitle:
                  'Use the car at the top to change its colour or turn it. '
                  'The home screen keeps the view you stop on.',
              child: const CarModelPicker(),
            ),
          ],
        ]),
      ],
    );
  }
}

class _AppPage extends StatelessWidget {
  const _AppPage();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const LicenceSection(),
        SettingsGroup('Setup', [
          SettingsLink(
            Icons.checklist_rounded,
            'Run setup',
            'Home app, location, music and car',
            () {
              AppSettings.instance.setupPillHidden = false;
              SetupScreen.open(context);
            },
          ),
          const SettingsLink(
            Icons.home_outlined,
            'Set as default home app',
            'Opens every time the car starts or you press Home',
            NativeBridge.openHomeSettings,
          ),
        ]),
        const UpdateSection(),
        if (RemoteConfig.instance.enabled) const _OnlineSettings(),
        SettingsGroup('Backup', [
          SettingsLink(
            Icons.save_alt_rounded,
            'Back up settings',
            'Saves every setting to a file (e.g. on a USB drive)',
            () async {
              final routes = await RouteStore.export([
                for (final t in TripLog.instance.trips) t.id,
              ]);
              final ok = await Extra.saveDocument(
                'car_launcher_backup.json',
                AppSettings.instance.exportJson(routes: routes),
              );
              if (context.mounted && ok) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('Settings saved')));
              }
            },
          ),
          SettingsLink(
            Icons.restore_rounded,
            'Restore settings',
            'Loads a backup file made with "Back up settings"',
            () async {
              final text = await Extra.openDocument();
              if (text == null) return;
              final ok = await AppSettings.instance.importJson(text);
              if (ok) TripLog.instance.reload();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ok ? 'Settings restored' : 'That file is not a backup',
                    ),
                  ),
                );
              }
            },
          ),
        ]),
        SettingsGroup('Child lock', [
          SettingsLink(
            Icons.lock_rounded,
            'Lock the screen now',
            'The launcher ignores touches until you hold the padlock for 2 '
                'seconds. Also in quick settings and swipe gestures. Other '
                'apps are not locked.',
            () {
              Navigator.popUntil(context, (r) => r.isFirst);
              ChildLock.instance.lock();
            },
          ),
          SettingsSwitch(
            title: 'Ask for a PIN to unlock',
            subtitle: 'Forgot it? Restarting the unit also unlocks.',
            value: AppSettings.instance.childPin.isNotEmpty,
            onChanged: (v) async {
              if (!v) {
                AppSettings.instance.childPin = '';
                return;
              }
              final pin = await askText(
                context,
                'Choose a 4-digit PIN',
                '',
                '4 digits',
                number: true,
              );
              if (pin == null) return;
              if (RegExp(r'^\d{4}$').hasMatch(pin)) {
                AppSettings.instance.childPin = pin;
              } else if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('The PIN must be 4 digits')),
                );
              }
            },
          ),
        ]),
        SettingsGroup('Help', [
          SettingsLink(
            Icons.bug_report_outlined,
            'Report a problem',
            'Crashes and errors noted on this unit, ready to send',
            () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const ProblemReportScreen(),
              ),
            ),
          ),
          SettingsLink(
            Icons.receipt_long_outlined,
            'Head unit log',
            'Steering wheel buttons, car messages and cameras, as they reach the launcher',
            () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const HeadUnitLogScreen(),
              ),
            ),
          ),
        ]),
        SettingsGroup('Screen', [
          SettingsSwitch(
            title: 'Full screen',
            subtitle: 'Hide Android\'s status and navigation bars',
            value: AppSettings.instance.fullScreen,
            onChanged: (v) => AppSettings.instance.fullScreen = v,
          ),
        ]),
        const SettingsGroup('System', [
          SettingsLink(
            Icons.settings_outlined,
            'Android settings',
            null,
            NativeBridge.openSystemSettings,
          ),
        ]),
      ],
    );
  }
}

/// Whether the admin website reaches this unit.
class _OnlineSettings extends StatelessWidget {
  const _OnlineSettings();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: RemoteConfig.instance,
    builder: (context, _) {
      final r = RemoteConfig.instance;
      return SettingsGroup('Online settings', [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            r.connected ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
            color: accent,
          ),
          title: Text(
            r.waiting
                ? 'New settings apply once you\'re parked'
                : r.connected
                ? 'Up to date'
                : 'Waiting for internet',
            style: _titleStyle,
          ),
          subtitle: Text(
            'Your administrator can change some settings from a website.'
            '${r.unitCode.isEmpty ? '' : ' Unit code ${groupCode(r.unitCode)}'}',
          ),
        ),
      ]);
    },
  );
}

/// Shows the chosen app and lets the user pick another.
class _AppPickButton extends StatelessWidget {
  const _AppPickButton({
    required this.label,
    required this.package,
    required this.onPicked,
  });

  final String label;
  final String? package;
  final ValueChanged<String> onPicked;

  @override
  Widget build(BuildContext context) {
    final app = NativeBridge.findApp(package);
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      icon: app == null
          ? const Icon(Icons.apps_rounded)
          : Image.memory(app.icon, width: 28, height: 28),
      label: Text(
        '$label:  ${app?.label ?? 'Choose'}',
        style: const TextStyle(fontSize: 16),
      ),
      onPressed: () async {
        final picked = await Navigator.push<String>(
          context,
          MaterialPageRoute(builder: (_) => const AppsScreen(pickMode: true)),
        );
        if (picked != null) onPicked(picked);
      },
    );
  }
}

/// A big car playing the pretend drive, over the settings.
void _previewMotion(BuildContext context) {
  CarStage.playDemo();
  final night = Theme.of(context).brightness == Brightness.dark;
  showDialog<void>(
    context: context,
    builder: (context) {
      Future.delayed(CarStage.demoLength, () {
        if (context.mounted) Navigator.of(context).maybePop();
      });
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 80, vertical: 40),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ValueListenableBuilder(
                valueListenable: CarStage.demoStart,
                builder: (context, start, _) => StreamBuilder(
                  stream: Stream.periodic(const Duration(milliseconds: 250)),
                  builder: (context, _) {
                    final t = start == null
                        ? 99.0
                        : DateTime.now().difference(start).inMilliseconds /
                              1000;
                    final (v, a) = CarStage.demoAt(t);
                    final what = t < 1
                        ? 'Parked'
                        : a > 0
                        ? 'Pulling away · the back sinks'
                        : a < 0
                        ? 'Braking · the nose dips'
                        : v > 0
                        ? 'Cruising · riding with the road'
                        : 'Stopped';
                    return Text(
                      '${Units.speed(v * 3.6)} · $what',
                      style: Theme.of(context).textTheme.titleLarge,
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              Flexible(
                child: FittedBox(
                  child: SizedBox(
                    width: 1000,
                    child: CarStage(
                      color: AppSettings.instance.carColor,
                      night: night,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  ).whenComplete(() => CarStage.demoStart.value = null);
}
