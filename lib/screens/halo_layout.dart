import 'package:flutter/material.dart';
import '../widgets/song_art.dart';

import '../services/native_bridge.dart';
import '../services/settings.dart';
import '../widgets/dash_card.dart';
import '../widgets/dock.dart';
import '../widgets/home_cards.dart';

// ---------------------------------------------------------------------------
// Dock with the music player built in
// ---------------------------------------------------------------------------

class HaloDock extends StatelessWidget {
  const HaloDock({super.key});

  @override
  Widget build(BuildContext context) {
    return DashCard(
      padding: 6,
      child: ListenableBuilder(
        listenable: Listenable.merge([AppSettings.instance, activeDockSlot]),
        builder: (context, _) => Row(
          children: [
            Expanded(child: DockButton(slot: slotById('nav'))),
            Expanded(child: DockButton(slot: slotById('music'))),
            Expanded(child: DockButton(slot: slotById('phone'))),
            const Expanded(flex: 4, child: _MiniPlayer()),
            Expanded(child: DockButton(slot: slotById('radio'))),
            const Expanded(child: AppsDockTile()),
            Expanded(child: DockButton(slot: slotById('settings'))),
          ],
        ),
      ),
    );
  }
}

class _MiniPlayer extends StatelessWidget {
  const _MiniPlayer();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<NowPlaying>(
      stream: NativeBridge.nowPlaying,
      builder: (context, snap) {
        final np = snap.data ?? const NowPlaying(access: true);
        final t = Theme.of(context).textTheme;
        final cs = Theme.of(context).colorScheme;
        if (!np.access) {
          return InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: NativeBridge.openNotificationAccess,
            child: const Center(child: Text('Tap to allow now-playing access')),
          );
        }
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: cs.onSurface.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              GestureDetector(
                onTap: np.active
                    ? NativeBridge.openMediaApp
                    : () {
                        final pkg = AppSettings.instance.dockApp('music');
                        if (pkg != null) NativeBridge.launch(pkg);
                      },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox.square(
                    dimension: 56,
                    child:
                        songArt(np) ??
                        ColoredBox(
                          color: accent.withValues(alpha: 0.2),
                          child: Icon(Icons.music_note_rounded, color: accent),
                        ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      np.active && np.title.isNotEmpty
                          ? np.title
                          : 'Nothing playing',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      np.active ? np.artist : 'Tap the cover to open music',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    MediaProgress(np: np),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.skip_previous_rounded),
                onPressed: () => NativeBridge.mediaCommand('previous'),
              ),
              IconButton.filled(
                style: IconButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                ),
                icon: Icon(
                  np.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                ),
                onPressed: () =>
                    NativeBridge.mediaCommand(np.playing ? 'pause' : 'play'),
              ),
              IconButton(
                icon: const Icon(Icons.skip_next_rounded),
                onPressed: () => NativeBridge.mediaCommand('next'),
              ),
            ],
          ),
        );
      },
    );
  }
}
