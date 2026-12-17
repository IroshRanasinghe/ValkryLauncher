import 'package:flutter/material.dart';

import '../widgets/home_cards.dart';
import '../widgets/youtube_card.dart';
import 'new_layouts.dart';

/// Home layout with YouTube big on the left; speed and the next turn (or the
/// weather) stay in sight beside it.
class YoutubeBody extends StatelessWidget {
  const YoutubeBody({super.key, required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) => const Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(flex: 10, child: YoutubeCard()),
      SizedBox(width: 10),
      Expanded(
        flex: 3,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: SpeedTile(bar: true)),
            SizedBox(height: 10),
            SideCard(),
          ],
        ),
      ),
    ],
  );
}
