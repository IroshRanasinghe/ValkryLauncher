import 'package:flutter/material.dart';

import '../services/drive_notices.dart';
import 'dash_card.dart';

/// Break, headlights, low-fuel and drive-score messages at the top of the
/// home screen. Tap × to close; they also go away on their own.
class NoticeBanner extends StatelessWidget {
  const NoticeBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final notices = DriveNotices.instance;
    return ListenableBuilder(
      listenable: notices,
      builder: (context, _) {
        final n = notices.current;
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: n == null
              ? const SizedBox.shrink()
              : Padding(
                  key: ValueKey(n.id + n.title),
                  padding: const EdgeInsets.only(top: 8),
                  child: _Card(n),
                ),
        );
      },
    );
  }
}

class _Card extends StatelessWidget {
  const _Card(this.n);

  final Notice n;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final color = n.color ?? accent;
    return Material(
      elevation: 10,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: color, width: 6)),
        ),
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(n.icon, color: color, size: 34),
            const SizedBox(width: 14),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    n.title,
                    style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  if (n.text.isNotEmpty)
                    Text(
                      n.text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodyLarge,
                    ),
                ],
              ),
            ),
            if (n.action != null) ...[
              const SizedBox(width: 12),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: color,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                ),
                onPressed: () {
                  DriveNotices.instance.dismiss();
                  n.action!.$2();
                },
                child: Text(
                  n.action!.$1,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
            IconButton(
              tooltip: 'Close',
              icon: const Icon(Icons.close_rounded),
              onPressed: DriveNotices.instance.dismiss,
            ),
          ],
        ),
      ),
    );
  }
}
