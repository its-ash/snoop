import 'package:flutter/material.dart';
import 'package:theme/theme.dart';

import '../core/verdict.dart';
import '../services.dart';
import '../widgets/verdict_pill.dart';
import 'ble_screen.dart';
import 'guide_screen.dart';
import 'help_screen.dart';
import 'light_screen.dart';
import 'magnet_screen.dart';
import 'network_screen.dart';
import 'settings_screen.dart';

class _Check {
  const _Check(this.kind, this.title, this.about, this.icon, this.open);

  final ScanKind kind;
  final String title;
  final String about;
  final IconData icon;
  final Widget Function(Services) open;
}

final _checks = <_Check>[
  _Check(
    ScanKind.network,
    '1. Network scan',
    'Find cameras on the room Wi-Fi',
    Icons.wifi_find_rounded,
    (s) => NetworkScreen(services: s),
  ),
  _Check(
    ScanKind.ir,
    '2. IR finder',
    'Lights off: spot night-vision LEDs',
    Icons.visibility_rounded,
    (s) => LightScreen(services: s, mode: LightMode.ir),
  ),
  _Check(
    ScanKind.glint,
    '3. Lens glint finder',
    'Torch on: spot lens reflections',
    Icons.flashlight_on_rounded,
    (s) => LightScreen(services: s, mode: LightMode.glint),
  ),
  _Check(
    ScanKind.magnet,
    '4. Magnet sweep',
    'Find electronics behind mirrors and walls',
    Icons.sensors_rounded,
    (s) => MagnetScreen(services: s),
  ),
  _Check(
    ScanKind.bluetooth,
    '5. Bluetooth scan',
    'List nearby unnamed or camera-like devices',
    Icons.bluetooth_searching_rounded,
    (s) => BleScreen(services: s),
  ),
];

/// The guided checklist. Each row opens a scan and shows its verdict.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.services});

  final Services services;

  void _open(BuildContext context, Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    return UiScaffold(
      appBar: UiAppBar(
        title: 'Snoop',
        actions: [
          UiIconButton(Icons.help_outline_rounded, tooltip: 'Help', onPressed: () => _open(context, const HelpScreen())),
          UiIconButton(
            Icons.settings_rounded,
            tooltip: 'Settings',
            onPressed: () => _open(context, SettingsScreen(settings: services.settings)),
          ),
        ],
      ),
      scrollable: true,
      body: ListenableBuilder(
        listenable: services.results,
        builder: (context, _) {
          final r = services.results;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Overview(results: r),
              const UiGap(UiSpace.lg),
              UiListGroup(
                header: 'Checklist',
                footer: 'Do them in order. Each one catches things the others miss.',
                children: [
                  for (final c in _checks)
                    UiListTile(
                      c.title,
                      subtitle: r.of(c.kind).verdict == Verdict.notRun ? c.about : r.of(c.kind).text,
                      icon: c.icon,
                      iconStatus: verdictStatus(r.of(c.kind).verdict) == UiStatus.neutral
                          ? UiStatus.accent
                          : verdictStatus(r.of(c.kind).verdict),
                      trailing: VerdictPill(r.of(c.kind).verdict),
                      onTap: () => _open(context, c.open(services)),
                    ),
                ],
              ),
              const UiGap(UiSpace.lg),
              UiListGroup(
                header: 'Guides',
                children: [
                  UiListTile(
                    'Where to look',
                    subtitle: 'Smoke detectors, chargers, clocks, mirrors and other usual hiding spots',
                    icon: Icons.travel_explore_rounded,
                    chevron: true,
                    onTap: () => _open(context, const GuideScreen()),
                  ),
                  UiListTile(
                    'Help and limits',
                    subtitle: 'What each scan can and cannot find',
                    icon: Icons.help_outline_rounded,
                    chevron: true,
                    onTap: () => _open(context, const HelpScreen()),
                  ),
                ],
              ),
              if (r.doneCount > 0) ...[
                const UiGap(UiSpace.lg),
                UiButton(
                  'Start a new check',
                  icon: Icons.restart_alt_rounded,
                  variant: UiButtonVariant.secondary,
                  expand: true,
                  onPressed: r.reset,
                ),
              ],
              const UiGap(UiSpace.lg),
            ],
          );
        },
      ),
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.results});

  final ScanResults results;

  @override
  Widget build(BuildContext context) {
    final done = results.doneCount;
    final total = ScanKind.values.length;
    final overall = results.overall;
    const caution = 'No app can prove a room is clear. Use these checks together with a careful look.';
    switch (overall) {
      case Verdict.notRun:
        return const UiAlert(
          'Check the room in five quick steps, starting with the network scan. $caution',
          title: 'Hidden camera check',
          status: UiStatus.info,
          icon: Icons.shield_outlined,
        );
      case Verdict.clear:
        return UiAlert(
          '$done of $total checks done and nothing suspicious so far. $caution',
          title: 'Nothing found yet',
          status: UiStatus.success,
        );
      case Verdict.review:
        return UiAlert(
          '$done of $total checks done. Some results are worth a closer look in person.',
          title: 'Worth checking',
          status: UiStatus.warning,
        );
      case Verdict.alert:
        return UiAlert(
          '$done of $total checks done. At least one scan found a strong sign. Look at the spot in person.',
          title: 'Something needs a look',
          status: UiStatus.danger,
        );
    }
  }
}
