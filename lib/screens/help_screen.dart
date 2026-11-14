import 'package:flutter/material.dart';
import 'package:theme/theme.dart';

import '../core/oui.dart';

/// What each scan can and cannot find. Honest about limits.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return UiScaffold(
      appBar: const UiAppBar(title: 'Help', back: true),
      scrollable: true,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const UiAlert(
            'Snoop helps you look. It cannot guarantee a room has no hidden camera. A camera that records to a card, '
            'uses its own mobile data, or is switched off will not show up in any scan.',
            title: 'Please read',
            status: UiStatus.warning,
          ),
          const UiGap(UiSpace.lg),
          UiListGroup(
            header: 'The five scans',
            children: [
              const UiListTile(
                'Network scan',
                subtitle: 'Looks at devices on the room Wi-Fi. Flags open video ports (RTSP, ONVIF and others), '
                    'camera-like names, web pages and discovery replies. Finds IP cameras on the same network.',
                icon: Icons.wifi_find_rounded,
                maxSubtitleLines: 5,
              ),
              const UiListTile(
                'IR finder',
                subtitle: 'Night-vision cameras glow with infrared LEDs that your eyes cannot see but many phone cameras can. '
                    'Works best in a dark room. Some phones filter infrared out.',
                icon: Icons.visibility_rounded,
                maxSubtitleLines: 5,
              ),
              const UiListTile(
                'Lens glint finder',
                subtitle: 'A camera lens reflects a torch back as a sharp point. Sweep slowly; shiny objects can also reflect.',
                icon: Icons.flashlight_on_rounded,
                maxSubtitleLines: 4,
              ),
              const UiListTile(
                'Magnet sweep',
                subtitle: 'Electronics and magnets disturb the phone magnetometer. Many harmless things do too.',
                icon: Icons.sensors_rounded,
                maxSubtitleLines: 3,
              ),
              const UiListTile(
                'Bluetooth scan',
                subtitle: 'Lists nearby Bluetooth LE devices. Most hidden cameras use Wi-Fi, so this finds few.',
                icon: Icons.bluetooth_searching_rounded,
                maxSubtitleLines: 3,
              ),
            ],
          ),
          const UiGap(UiSpace.lg),
          UiListGroup(
            header: 'Good to know',
            children: [
              UiListTile(
                'Camera makers list',
                subtitle: 'When Android allows reading MAC addresses, devices are matched against a small built-in list '
                    'of $ouiCount camera and IoT prefixes. Android 10 and newer usually hide them, so this often cannot run.',
                icon: Icons.fact_check_rounded,
                maxSubtitleLines: 5,
              ),
              const UiListTile(
                'Private',
                subtitle: 'Camera frames are looked at on the phone and never saved or sent. The network scan only talks to '
                    'devices on your local network. The only internet use is the update check in Settings.',
                icon: Icons.lock_rounded,
                iconStatus: UiStatus.success,
                maxSubtitleLines: 5,
              ),
              const UiListTile(
                'Permissions',
                subtitle: 'Camera for the IR and glint finders. Nearby devices (Bluetooth) for the Bluetooth scan. '
                    'Wi-Fi access for the network scan.',
                icon: Icons.key_rounded,
                maxSubtitleLines: 4,
              ),
            ],
          ),
          const UiGap(UiSpace.lg),
        ],
      ),
    );
  }
}
