import 'package:flutter/material.dart';

import '../screens/apps_screen.dart';
import '../services/native_bridge.dart';
import '../services/settings.dart';
import 'dash_card.dart';

/// Last dock slot the user opened; gets the orange underline.
final activeDockSlot = ValueNotifier<String?>(null);

class ClassicDock extends StatelessWidget {
  const ClassicDock({super.key});

  @override
  Widget build(BuildContext context) {
    return DashCard(
      padding: 6,
      child: ListenableBuilder(
        listenable: Listenable.merge([AppSettings.instance, activeDockSlot]),
        builder: (context, _) => Row(
          children: [
            for (final slot in dockSlots)
              Expanded(child: DockButton(slot: slot)),
            const Expanded(child: AppsDockTile()),
          ],
        ),
      ),
    );
  }
}

/// Opens the app drawer.
class AppsDockTile extends StatelessWidget {
  const AppsDockTile({super.key});

  @override
  Widget build(BuildContext context) => DockTile(
    icon: Icon(
      AppSettings.instance.dockStyle == DockStyle.lineIcons
          ? Icons.grid_view_rounded
          : Icons.apps_rounded,
      size: 32,
      color: accent,
    ),
    label: 'Apps',
    active: activeDockSlot.value == 'apps',
    onTap: () {
      activeDockSlot.value = 'apps';
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const AppsScreen()),
      );
    },
  );
}

DockSlot slotById(String id) => dockSlots.firstWhere((s) => s.id == id);

class DockButton extends StatelessWidget {
  const DockButton({super.key, required this.slot});

  final DockSlot slot;

  @override
  Widget build(BuildContext context) {
    final pkg = AppSettings.instance.dockApp(slot.id);
    final app = NativeBridge.findApp(pkg);
    return DockTile(
      icon: AppSettings.instance.dockStyle == DockStyle.lineIcons
          ? Icon(
              slot.lineIcon,
              size: 34,
              color: activeDockSlot.value == slot.id ? accent : null,
            )
          : app != null
          ? Image.memory(app.icon, width: 34, height: 34, gaplessPlayback: true)
          : Icon(slot.icon, size: 32),
      label: slot.label,
      active: activeDockSlot.value == slot.id,
      onTap: () => open(context, slot),
      onLongPress: () => assign(context, slot),
    );
  }

  /// Opens the slot's app, or asks for one when there is none.
  static void open(BuildContext context, DockSlot slot) {
    final pkg = AppSettings.instance.dockApp(slot.id);
    if (pkg != null) {
      activeDockSlot.value = slot.id;
      NativeBridge.launch(pkg);
    } else if (slot.id == 'connect') {
      activeDockSlot.value = slot.id;
      NativeBridge.openBluetoothSettings();
    } else {
      assign(context, slot);
    }
  }

  static Future<void> assign(BuildContext context, DockSlot slot) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.apps_rounded),
            title: Text('Choose app for ${slot.label}'),
            onTap: () async {
              final picked = await Navigator.push<String>(
                ctx,
                MaterialPageRoute(
                  builder: (_) => const AppsScreen(pickMode: true),
                ),
              );
              if (ctx.mounted) Navigator.pop(ctx, picked);
            },
          ),
          ListTile(
            leading: const Icon(Icons.restart_alt_rounded),
            title: const Text('Use default'),
            onTap: () => Navigator.pop(ctx, '__default__'),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
    if (choice == null) return;
    final s = AppSettings.instance;
    if (choice == '__default__') {
      s.setDockApp(slot.id, null);
      // Clear the "user chose" flag so defaults are recomputed.
      await s.resetDockSlot(slot.id);
      s.fillDockDefaults(await NativeBridge.apps());
    } else {
      s.setDockApp(slot.id, choice);
    }
  }
}

class DockTile extends StatelessWidget {
  const DockTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.onLongPress,
    this.active = false,
  });

  final Widget icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(16),
    onTap: onTap,
    onLongPress: onLongPress,
    child: Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(height: 36, child: Center(child: icon)),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: active ? FontWeight.w700 : null,
              color: active ? accent : null,
            ),
          ),
          const SizedBox(height: 4),
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            height: 3,
            width: active ? 26 : 0,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(2),
              boxShadow: [
                if (active)
                  BoxShadow(
                    color: accent.withValues(alpha: 0.7),
                    blurRadius: 8,
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
