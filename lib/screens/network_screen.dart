import 'package:flutter/material.dart';
import 'package:theme/theme.dart';

import '../core/classify.dart';
import '../core/camera_ports.dart';
import '../platform/net_channel.dart';
import '../scan/net_scanner.dart';
import '../services.dart';
import '../widgets/verdict_pill.dart';

UiStatus _likelihoodStatus(CameraLikelihood l) => switch (l) {
      CameraLikelihood.likely => UiStatus.danger,
      CameraLikelihood.possible => UiStatus.warning,
      CameraLikelihood.unlikely => UiStatus.neutral,
    };

/// Check 1: scans the Wi-Fi network the phone is on for IP cameras.
class NetworkScreen extends StatefulWidget {
  const NetworkScreen({super.key, required this.services});

  final Services services;

  @override
  State<NetworkScreen> createState() => _NetworkScreenState();
}

class _NetworkScreenState extends State<NetworkScreen> {
  NetInfo? _info;
  bool _checkedInfo = false;
  bool _scanning = false;
  ScanProgress? _progress;
  NetScanResult? _result;

  Services get _s => widget.services;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _s.scanner.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    final info = await _s.net.networkInfo();
    if (!mounted) return;
    setState(() {
      _info = info;
      _checkedInfo = true;
    });
    if (info != null && info.isWifi) _scan();
  }

  Future<void> _scan() async {
    final info = _info;
    if (info == null || _scanning) return;
    setState(() {
      _scanning = true;
      _progress = const ScanProgress(0, 'Starting scan');
      _result = null;
    });
    final result = await _s.scanner.run(info, onProgress: (p) {
      if (mounted) setState(() => _progress = p);
    });
    if (!mounted) return;
    setState(() {
      _scanning = false;
      _result = result;
    });
    if (result != null) {
      final found = result.hosts.where((h) => !h.evidence.isSelf);
      _s.results.set(
        ScanKind.network,
        summarizeNetwork([for (final h in found) h.assessment], hostCount: found.length),
      );
    }
  }

  void _openHost(ScannedHost h) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _HostScreen(host: h)));

  @override
  Widget build(BuildContext context) {
    return UiScaffold(
      appBar: const UiAppBar(title: 'Network scan', back: true),
      scrollable: true,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _children(context),
      ),
    );
  }

  List<Widget> _children(BuildContext context) {
    if (!_checkedInfo) {
      return const [UiProgressBar.indeterminate(label: 'Reading the network')];
    }
    final info = _info;
    if (info == null || !info.isWifi) {
      return [
        UiEmptyState(
          icon: Icons.wifi_off_rounded,
          title: 'Join the room Wi-Fi first',
          message: 'Hidden cameras that stream over Wi-Fi sit on the same network as you. '
              'Connect to the hotel or rental Wi-Fi, then scan.',
          action: UiButton('Try again', icon: Icons.refresh_rounded, onPressed: () {
            setState(() => _checkedInfo = false);
            _start();
          }),
        ),
      ];
    }
    final out = <Widget>[];
    if (_scanning) {
      out.add(UiProgressBar(_progress?.fraction ?? 0, label: _progress?.message ?? 'Scanning'));
      out.add(const UiGap(UiSpace.sm));
      out.add(const Hint('This takes about 20 seconds. Keep the app open.'));
      out.add(const UiGap(UiSpace.md));
      out.add(UiButton('Cancel', variant: UiButtonVariant.secondary, expand: true, onPressed: _s.scanner.cancel));
      return out;
    }
    final r = _result;
    if (r == null) {
      out.add(UiButton('Scan this network', icon: Icons.wifi_find_rounded, expand: true, onPressed: _scan));
      out.add(const UiGap(UiSpace.md));
      out.add(const Hint('The scan was cancelled or did not finish.'));
      return out;
    }

    final others = r.sorted.where((h) => !h.evidence.isSelf).toList();
    final summary = summarizeNetwork([for (final h in others) h.assessment], hostCount: others.length);
    out.add(UiAlert(
      summary.text,
      title: 'Network ${info.subnet?.key ?? ''}',
      status: verdictStatus(summary.verdict),
    ));
    out.add(const UiGap(UiSpace.md));
    out.add(UiListGroup(
      header: 'Devices (${others.length})',
      footer: 'Tap a device to see why it was flagged.',
      children: [
        if (others.isEmpty)
          const UiListTile('No other devices answered', icon: Icons.devices_other_rounded)
        else
          for (final h in others)
            UiListTile(
              h.title,
              subtitle: '${h.ip}${h.assessment.reasons.isEmpty ? '' : ' · ${h.assessment.reasons.first}'}',
              icon: h.evidence.isGateway ? Icons.router_rounded : Icons.devices_other_rounded,
              iconStatus: _likelihoodStatus(h.assessment.likelihood) == UiStatus.neutral
                  ? UiStatus.accent
                  : _likelihoodStatus(h.assessment.likelihood),
              trailing: UiStatusPill(h.assessment.likelihood.label, status: _likelihoodStatus(h.assessment.likelihood)),
              onTap: () => _openHost(h),
            ),
      ],
    ));
    out.add(const UiGap(UiSpace.md));
    out.add(UiButton('Scan again', icon: Icons.refresh_rounded, variant: UiButtonVariant.secondary, expand: true, onPressed: _scan));
    out.add(const UiGap(UiSpace.lg));
    if (r.capped) {
      out.add(const UiAlert(
        'This network is very large, so only the block of addresses around your phone was scanned.',
        status: UiStatus.warning,
      ));
      out.add(const UiGap(UiSpace.sm));
    }
    if (!r.macsKnown) {
      out.add(const UiAlert(
        'Android hides device hardware (MAC) addresses from apps, so the camera-maker lookup could not run. '
        'Devices are judged by their open ports, names and discovery replies instead.',
        title: 'No MAC addresses',
        status: UiStatus.info,
      ));
      out.add(const UiGap(UiSpace.sm));
    }
    out.add(const UiAlert(
      'This only sees devices on this Wi-Fi that answer. Cameras on their own mobile data, on another network, '
      'or that only record to a card cannot be seen here.',
      title: 'What this cannot see',
      status: UiStatus.info,
    ));
    out.add(const UiGap(UiSpace.lg));
    return out;
  }
}

class _HostScreen extends StatelessWidget {
  const _HostScreen({required this.host});

  final ScannedHost host;

  @override
  Widget build(BuildContext context) {
    final e = host.evidence;
    final a = host.assessment;
    final ports = e.openPorts.toList()..sort();
    return UiScaffold(
      appBar: UiAppBar(title: host.title, back: true),
      scrollable: true,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiAlert(
            switch (a.likelihood) {
              CameraLikelihood.likely => 'Several signs point to a camera or video recorder. Find it in the room.',
              CameraLikelihood.possible => 'Some signs match a camera. It may also be a harmless smart device.',
              CameraLikelihood.unlikely => 'Nothing here points to a camera.',
            },
            title: a.likelihood.label,
            status: _likelihoodStatus(a.likelihood) == UiStatus.neutral ? UiStatus.success : _likelihoodStatus(a.likelihood),
          ),
          const UiGap(UiSpace.lg),
          UiListGroup(
            header: 'Why',
            children: [
              if (a.reasons.isEmpty)
                const UiListTile('No camera signs', icon: Icons.check_circle_outline_rounded)
              else
                for (final r in a.reasons) _ReasonRow(r),
            ],
          ),
          const UiGap(UiSpace.lg),
          UiListGroup(
            header: 'Details',
            children: [
              UiKeyValue('Address', e.ip, copyable: true),
              if (e.mac != null) UiKeyValue('MAC', e.mac!, copyable: true),
              if (a.vendor != null) UiKeyValue('Maker', a.vendor!.name),
              if (e.names.isNotEmpty) UiKeyValue('Names', e.names.join(', ')),
              if (ports.isNotEmpty)
                UiKeyValue('Open ports', ports.map((p) => '$p ${portInfo(p)?.label ?? ''}'.trim()).join('\n'), stacked: true),
              if (e.ssdpServer != null) UiKeyValue('UPnP', e.ssdpServer!),
              if (e.onvif != null) UiKeyValue('ONVIF', e.onvif!.xaddrs.join('\n'), stacked: true),
            ],
          ),
          const UiGap(UiSpace.lg),
        ],
      ),
    );
  }
}

class _ReasonRow extends StatelessWidget {
  const _ReasonRow(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: UiSpace.page, vertical: UiSpace.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const UiIconBox(Icons.chevron_right_rounded, size: 24),
          const SizedBox(width: UiSpace.md),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(text, style: context.text.bodyMedium?.copyWith(color: context.colors.text)),
            ),
          ),
        ],
      ),
    );
  }
}
