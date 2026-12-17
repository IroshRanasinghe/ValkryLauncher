import 'package:flutter/material.dart';

import '../services/settings.dart';

/// The user's accent colour (Settings → Appearance → Accent colour).
Color get accent => AppSettings.instance.accentColor;

/// Black or white, whichever reads better on the accent colour.
Color get onAccent =>
    ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
    ? Colors.white
    : Colors.black;

const alertRed = Color(0xFFE53935);

/// Panel used everywhere: flat by default, or dark-glass / frosted-white.
class DashCard extends StatelessWidget {
  const DashCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = 16,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double padding;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppSettings.instance,
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final flat = AppSettings.instance.flatCards;
    final radius = BorderRadius.circular(flat ? 20 : 24);
    return DecoratedBox(
      decoration: flat
          // Plain panel: one flat tone, a hairline edge, no glow.
          ? BoxDecoration(
              borderRadius: radius,
              color: dark
                  ? Colors.white.withValues(alpha: 0.055)
                  : Colors.white.withValues(alpha: 0.92),
              border: Border.all(
                color: dark
                    ? Colors.white.withValues(alpha: 0.07)
                    : Colors.black.withValues(alpha: 0.06),
              ),
            )
          : BoxDecoration(
              borderRadius: radius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: dark
                    ? [
                        Colors.white.withValues(alpha: 0.09),
                        Colors.white.withValues(alpha: 0.03),
                      ]
                    : [
                        Colors.white.withValues(alpha: 0.85),
                        Colors.white.withValues(alpha: 0.55),
                      ],
              ),
              border: Border.all(
                color: dark
                    ? Colors.white.withValues(alpha: 0.10)
                    : Colors.white.withValues(alpha: 0.9),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: dark ? 0.35 : 0.08),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: EdgeInsets.all(padding), child: child),
        ),
      ),
    );
  }
}

class CardLabel extends StatelessWidget {
  const CardLabel(this.text, {super.key, this.maxLines});

  final String text;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    maxLines: maxLines,
    overflow: maxLines == null ? null : TextOverflow.ellipsis,
    style: Theme.of(context).textTheme.labelSmall?.copyWith(
      letterSpacing: 1.6,
      fontWeight: FontWeight.w700,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}
