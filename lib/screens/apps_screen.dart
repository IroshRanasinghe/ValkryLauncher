import 'package:flutter/material.dart';

import '../services/native_bridge.dart';
import '../services/settings.dart';
import '../widgets/dash_card.dart';

/// App groups shown as chips above the grid.
enum AppGroup {
  all('All'),
  car('Car'),
  mine('My apps'),
  tools('Tools');

  const AppGroup(this.label);
  final String label;
}

const _carWords = [
  'radio',
  'music',
  'map',
  'nav',
  'waze',
  'car',
  'auto',
  'obd',
  'link',
  'player',
  'podcast',
  'spotify',
  'fuel',
];

/// Which groups an app belongs to (besides All).
Set<AppGroup> groupsOf(AppInfo a) {
  final out = <AppGroup>{};
  final label = a.label.toLowerCase();
  final inDock =
      dockSlots.any((s) => s.candidates.contains(a.package)) ||
      dockSlots.any((s) => AppSettings.instance.dockApp(s.id) == a.package);
  if (a.category == AppInfo.categoryAudio ||
      a.category == AppInfo.categoryMaps ||
      inDock ||
      _carWords.any(label.contains)) {
    out.add(AppGroup.car);
  }
  if (!a.system) out.add(AppGroup.mine);
  if (a.system && !out.contains(AppGroup.car)) out.add(AppGroup.tools);
  return out;
}

/// All installed apps: search, groups, hide. Tap to open, long-press for
/// options. When [pickMode] is true, tapping returns the chosen package.
class AppsScreen extends StatefulWidget {
  const AppsScreen({super.key, this.pickMode = false, this.search = false});

  final bool pickMode;

  /// Open with the keyboard up, ready to type.
  final bool search;

  @override
  State<AppsScreen> createState() => _AppsScreenState();
}

class _AppsScreenState extends State<AppsScreen> {
  List<AppInfo> _apps = const [];
  String _query = '';
  AppGroup _group = AppGroup.all;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    NativeBridge.apps(refresh: true).then((a) {
      if (mounted) {
        setState(() {
          _apps = a;
          _loading = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: AppSettings.instance,
          builder: (context, _) {
            final hidden = AppSettings.instance.hiddenApps;
            final visible = _apps
                .where((a) => !hidden.contains(a.package))
                .toList();
            final groups = {for (final a in visible) a: groupsOf(a)};
            int count(AppGroup g) => g == AppGroup.all
                ? visible.length
                : visible.where((a) => groups[a]!.contains(g)).length;

            final q = _query.trim().toLowerCase();
            final List<AppInfo> shown;
            if (q.isNotEmpty) {
              // Search finds hidden apps too.
              shown = _apps
                  .where((a) => a.label.toLowerCase().contains(q))
                  .toList();
            } else if (_group == AppGroup.all) {
              shown = visible;
            } else {
              shown = visible
                  .where((a) => groups[a]!.contains(_group))
                  .toList();
            }

            final hiddenCount = _apps
                .where((a) => hidden.contains(a.package))
                .length;
            return Padding(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.pickMode ? 'Choose an app' : 'All apps',
                              style: t.headlineMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              _loading
                                  ? 'Loading…'
                                  : '${visible.length} apps'
                                        '${hiddenCount == 0 ? '' : '  ·  $hiddenCount hidden – search to find them'}',
                              style: t.bodyMedium?.copyWith(color: muted),
                            ),
                          ],
                        ),
                      ),
                      IconButton.filledTonal(
                        iconSize: 30,
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    autofocus: widget.search,
                    style: const TextStyle(fontSize: 19),
                    decoration: InputDecoration(
                      hintText: 'Search apps',
                      prefixIcon: const Padding(
                        padding: EdgeInsets.only(left: 14, right: 8),
                        child: Icon(Icons.search_rounded, size: 26),
                      ),
                      filled: true,
                      fillColor: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest
                          .withValues(alpha: 0.5),
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(40),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                  const SizedBox(height: 14),
                  if (q.isEmpty)
                    Wrap(
                      spacing: 10,
                      children: [
                        for (final g in AppGroup.values)
                          if (g == AppGroup.all || count(g) > 0)
                            ChoiceChip(
                              showCheckmark: false,
                              shape: const StadiumBorder(),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 8,
                              ),
                              selectedColor: accent,
                              selected: g == _group,
                              onSelected: (_) => setState(() => _group = g),
                              label: Text(
                                '${g.label}   ${count(g)}',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: g == _group ? Colors.white : null,
                                ),
                              ),
                            ),
                      ],
                    )
                  else
                    Text(
                      '${shown.length} found',
                      style: t.titleMedium?.copyWith(color: muted),
                    ),
                  const SizedBox(height: 14),
                  Expanded(
                    child: _loading
                        ? const Center(child: CircularProgressIndicator())
                        : shown.isEmpty
                        ? Center(
                            child: Text(
                              'No apps',
                              style: t.titleLarge?.copyWith(color: muted),
                            ),
                          )
                        : GridView.builder(
                            padding: const EdgeInsets.only(bottom: 20),
                            gridDelegate:
                                const SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: 104,
                                  mainAxisExtent: 112,
                                  crossAxisSpacing: 10,
                                  mainAxisSpacing: 10,
                                ),
                            itemCount: shown.length,
                            itemBuilder: (context, i) => _AppTile(
                              app: shown[i],
                              hidden: hidden.contains(shown[i].package),
                              onTap: () {
                                if (widget.pickMode) {
                                  Navigator.pop(context, shown[i].package);
                                } else {
                                  NativeBridge.launch(shown[i].package);
                                }
                              },
                              onLongPress: widget.pickMode
                                  ? null
                                  : () => _options(context, shown[i]),
                            ),
                          ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  void _options(BuildContext context, AppInfo app) {
    final s = AppSettings.instance;
    final hidden = s.hiddenApps.contains(app.package);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Image.memory(app.icon, width: 40, height: 40),
              title: Text(
                app.label,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(app.package),
            ),
            const Divider(),
            ListTile(
              leading: Icon(
                hidden
                    ? Icons.visibility_rounded
                    : Icons.visibility_off_rounded,
              ),
              title: Text(hidden ? 'Show in the list' : 'Hide from the list'),
              subtitle: hidden ? null : const Text('Search still finds it'),
              onTap: () {
                s.setAppHidden(app.package, !hidden);
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.info_outline_rounded),
              title: const Text('App info'),
              onTap: () {
                Navigator.pop(context);
                NativeBridge.appInfo(app.package);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _AppTile extends StatelessWidget {
  const _AppTile({
    required this.app,
    required this.hidden,
    required this.onTap,
    this.onLongPress,
  });

  final AppInfo app;
  final bool hidden;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Opacity(
      opacity: hidden ? 0.5 : 1,
      child: Material(
        color: dark
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.white.withValues(alpha: 0.7),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: (dark ? Colors.white : Colors.black).withValues(alpha: 0.08),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 14, 6, 6),
            child: Column(
              children: [
                Image.memory(
                  app.icon,
                  width: 50,
                  height: 50,
                  gaplessPlayback: true,
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: Text(
                    app.label,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13.5, height: 1.15),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
