import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../services/extra_bridge.dart';
import '../services/settings.dart';
import '../widgets/dash_card.dart';
import '../widgets/home_cards.dart';

/// Home layout with the speed dial and up to four Android widgets
/// (clock, music, calendar, weather... from any installed app).
class WidgetsBody extends StatelessWidget {
  const WidgetsBody({super.key, required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Expanded(flex: 3, child: SpeedCard()),
      const SizedBox(width: 14),
      Expanded(
        flex: 10,
        child: ListenableBuilder(
          listenable: AppSettings.instance,
          builder: (context, _) {
            final ids = AppSettings.instance.widgetIds;
            Widget slot(int i) => Expanded(
              child: i < ids.length
                  ? _WidgetSlot(id: ids[i])
                  : i == ids.length
                  ? const _AddSlot()
                  : const SizedBox(),
            );
            return Column(
              children: [
                Expanded(
                  child: Row(
                    children: [slot(0), const SizedBox(width: 14), slot(1)],
                  ),
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: Row(
                    children: [slot(2), const SizedBox(width: 14), slot(3)],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ],
  );
}

class _AddSlot extends StatelessWidget {
  const _AddSlot();

  @override
  Widget build(BuildContext context) => DashCard(
    onTap: () async {
      final id = await Extra.widgetPick();
      if (id != null) {
        AppSettings.instance.widgetIds = [
          ...AppSettings.instance.widgetIds,
          id,
        ];
      }
    },
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.add_circle_outline_rounded, size: 48, color: accent),
          const SizedBox(height: 8),
          const Text(
            'Add a widget',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const Text('Clock, music, calendar… from any app'),
        ],
      ),
    ),
  );
}

class _WidgetSlot extends StatelessWidget {
  const _WidgetSlot({required this.id});

  final int id;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: DashCard(
              padding: 6,
              child: defaultTargetPlatform == TargetPlatform.android && !kIsWeb
                  ? PlatformViewLink(
                      viewType: 'car_launcher/widget',
                      surfaceFactory: (context, controller) =>
                          AndroidViewSurface(
                            controller: controller as AndroidViewController,
                            gestureRecognizers:
                                <Factory<OneSequenceGestureRecognizer>>{
                                  Factory(() => EagerGestureRecognizer()),
                                },
                            hitTestBehavior: PlatformViewHitTestBehavior.opaque,
                          ),
                      onCreatePlatformView: (params) =>
                          PlatformViewsService.initSurfaceAndroidView(
                              id: params.id,
                              viewType: 'car_launcher/widget',
                              layoutDirection: TextDirection.ltr,
                              creationParams: {'id': id},
                              creationParamsCodec: const StandardMessageCodec(),
                            )
                            ..addOnPlatformViewCreatedListener(
                              params.onPlatformViewCreated,
                            )
                            ..create(),
                    )
                  : const Center(child: Text('Widget')),
            ),
          ),
        ),
        Positioned(
          top: 4,
          right: 4,
          child: IconButton.filledTonal(
            iconSize: 18,
            visualDensity: VisualDensity.compact,
            tooltip: 'Remove widget',
            icon: const Icon(Icons.close_rounded),
            onPressed: () {
              Extra.widgetRemove(id);
              AppSettings.instance.widgetIds = [
                for (final w in AppSettings.instance.widgetIds)
                  if (w != id) w,
              ];
            },
          ),
        ),
      ],
    );
  }
}
