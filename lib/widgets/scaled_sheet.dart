import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Draws [builder] on a sheet 480 high, then scales the sheet to fill the
/// space, so a screen looks the same on every head unit: 800x480,
/// 1024x600, 1280x720, 1920x720 and the rest. Wider screens get a wider
/// sheet; on squarer ones (and portrait) it grows taller instead.
///
/// With [enabled] off the sheet is simply the space itself, unscaled, and
/// the widget tree keeps the same shape, so switching keeps state.
class ScaledSheet extends StatelessWidget {
  const ScaledSheet({super.key, this.enabled = true, required this.builder});

  final bool enabled;
  final Widget Function(BuildContext context, double width, double height)
  builder;

  static const height = 480.0, minWidth = 900.0;

  /// The sheet's size for a space of [box].
  static Size sizeFor(Size box) {
    final shape = box.width / box.height;
    final w = math.max(height * shape, minWidth);
    return Size(w, w / shape);
  }

  @override
  Widget build(BuildContext context) => MediaQuery.withNoTextScaling(
    child: LayoutBuilder(
      builder: (context, box) {
        final space = box.biggest;
        final sheet = enabled && space.height > 0 && space.width > 0
            ? sizeFor(space)
            : space;
        return SizedBox.expand(
          child: FittedBox(
            child: SizedBox(
              width: sheet.width,
              height: sheet.height,
              child: Builder(
                builder: (context) =>
                    builder(context, sheet.width, sheet.height),
              ),
            ),
          ),
        );
      },
    ),
  );
}
