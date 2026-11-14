import 'package:flutter/material.dart';
import 'package:theme/theme.dart';

/// Where hidden cameras are usually put, and checks that need no app.
class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const UiScaffold(
      appBar: UiAppBar(title: 'Where to look', back: true),
      scrollable: true,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiAlert(
            'Cameras need power, a view of the bed, shower or changing area, and a hole the size of a pinhead. '
            'Look at things that point at those places.',
            status: UiStatus.info,
          ),
          UiGap(UiSpace.lg),
          UiListGroup(
            header: 'Common hiding places',
            children: [
              UiListTile(
                'Smoke detectors and sensors',
                subtitle: 'Look for a tiny hole or lens on the cover, or one that is off-centre. '
                    'Check ceiling fixtures and sprinkler covers too.',
                icon: Icons.sensors_rounded,
                maxSubtitleLines: 4,
              ),
              UiListTile(
                'USB chargers and wall plugs',
                subtitle: 'A charger that points at the room, or sits in an odd spot, can hide a lens. '
                    'Be wary of extra plugs and power strips facing the bed.',
                icon: Icons.power_rounded,
                maxSubtitleLines: 4,
              ),
              UiListTile(
                'Clocks, radios and speakers',
                subtitle: 'Bedside clocks and Bluetooth speakers are popular. A small hole in the front is the giveaway.',
                icon: Icons.alarm_rounded,
                maxSubtitleLines: 3,
              ),
              UiListTile(
                'Mirrors',
                subtitle: 'See the two-way mirror test below. Also check mirror frames and wall art.',
                icon: Icons.crop_portrait_rounded,
                maxSubtitleLines: 3,
              ),
              UiListTile(
                'Air purifiers, humidifiers and fans',
                subtitle: 'Vents and grilles give a camera a clear view and a place to hide.',
                icon: Icons.air_rounded,
                maxSubtitleLines: 3,
              ),
              UiListTile(
                'TV, set-top box and game console',
                subtitle: 'Look at the bezel, the small holes near the top edge, and anything stuck on top of the TV.',
                icon: Icons.tv_rounded,
                maxSubtitleLines: 3,
              ),
              UiListTile(
                'Plants, books and decor',
                subtitle: 'Artificial plants, books on a shelf, tissue boxes and stuffed toys that face the bed.',
                icon: Icons.local_florist_rounded,
                maxSubtitleLines: 3,
              ),
              UiListTile(
                'Vents, light fittings and bathrooms',
                subtitle: 'Ceiling vents, lamp shades, towel hooks, shower fixtures, and the walls opposite the bed.',
                icon: Icons.lightbulb_outline_rounded,
                maxSubtitleLines: 3,
              ),
            ],
          ),
          UiGap(UiSpace.lg),
          UiListGroup(
            header: 'Checks that need no app',
            children: [
              UiListTile(
                'Two-way mirror test',
                subtitle: 'Touch a fingertip to the glass. On a normal mirror there is a gap between your finger and its '
                    'reflection. If your finger touches its reflection, the mirror may be see-through. '
                    'Cup your hands against the glass with the lights off to look through it.',
                icon: Icons.fingerprint_rounded,
                maxSubtitleLines: 7,
              ),
              UiListTile(
                'Unplug and cover',
                subtitle: 'Unplug anything suspicious. Cover it with a towel, or turn it to face the wall.',
                icon: Icons.power_off_rounded,
                maxSubtitleLines: 3,
              ),
              UiListTile(
                'Look for loose wiring or fresh patches',
                subtitle: 'New paint, loose screws, wires that lead nowhere, and objects that do not belong.',
                icon: Icons.visibility_rounded,
                maxSubtitleLines: 3,
              ),
              UiListTile(
                'Use the room',
                subtitle: 'Change where you sleep and dress. Be most careful in the bathroom and bedroom.',
                icon: Icons.hotel_rounded,
                maxSubtitleLines: 3,
              ),
            ],
          ),
          UiGap(UiSpace.lg),
          UiAlert(
            'If you find a camera, do not touch it. Take photos, leave, and tell the host, the platform and the police.',
            title: 'Found one?',
            status: UiStatus.warning,
          ),
          UiGap(UiSpace.lg),
        ],
      ),
    );
  }
}
