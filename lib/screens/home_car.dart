import 'package:flutter/material.dart';

import '../services/settings.dart';
import '../widgets/car_status_strip.dart';
import '../widgets/car_view.dart';
import '../widgets/dash_card.dart';
import 'settings_sheet.dart';

/// The user's car on its lit floor, scaled to fit; long-press to change it.
class HomeCar extends StatelessWidget {
  const HomeCar({
    super.key,
    required this.night,
    this.alignment = Alignment.bottomCenter,
  });

  final bool night;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(child: _car(context)),
      const Positioned(
        top: 8,
        left: 8,
        right: 8,
        child: Align(alignment: Alignment.topLeft, child: CarStatusStrip()),
      ),
    ],
  );

  Widget _car(BuildContext context) => ListenableBuilder(
    listenable: AppSettings.instance,
    builder: (context, _) => AppSettings.instance.hasCarPicture
        ? _picture(context)
        : Center(
            child: Material(
              color: Colors.transparent,
              shape: StadiumBorder(
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => showCarSheet(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 14,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add_photo_alternate_outlined, color: accent),
                      const SizedBox(width: 10),
                      const Text(
                        'Add your car',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
  );

  Widget _picture(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onLongPress: () => showCarSheet(context),
    child: FittedBox(
      alignment: alignment,
      child: SizedBox(
        width: 1000,
        child: ListenableBuilder(
          listenable: AppSettings.instance,
          builder: (_, _) => CarStage(
            color: AppSettings.instance.carColor,
            night: night,
            side: AppSettings.instance.carSide,
            turn: AppSettings.instance.carTurn,
          ),
        ),
      ),
    ),
  );
}
