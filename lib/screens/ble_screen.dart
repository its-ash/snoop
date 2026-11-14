import 'dart:async';

import 'package:flutter/material.dart';
import 'package:theme/theme.dart';

import '../core/ble_rules.dart';
import '../platform/ble.dart';
import '../platform/permissions.dart';
import '../services.dart';

class _Row {
  const _Row(this.hit, this.assessment);

  final BleHit hit;
  final BleAssessment assessment;
}

enum _Phase { idle, scanning, done, denied, blocked, off, unsupported }

/// Check 5: lists nearby Bluetooth LE devices and flags unnamed or
/// camera-like ones.
class BleScreen extends StatefulWidget {
  const BleScreen({super.key, required this.services, this.scanDuration = const Duration(seconds: 12)});

  final Services services;
  final Duration scanDuration;

  @override
  State<BleScreen> createState() => _BleScreenState();
}

class _BleScreenState extends State<BleScreen> {
  _Phase _phase = _Phase.idle;
  List<_Row> _rows = const [];
  StreamSubscription<List<BleHit>>? _sub;

  Services get _s => widget.services;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _s.ble.stop();
    super.dispose();
  }

  List<_Row> _judge(List<BleHit> hits) {
    final rows = [
      for (final h in hits)
        _Row(
          h,
          assessBle(
            name: h.name,
            serviceUuids: h.serviceUuids,
            rssi: h.rssi,
            hasManufacturerData: h.hasManufacturerData,
          ),
        ),
    ];
    rows.sort((a, b) {
      final f = b.assessment.flag.index.compareTo(a.assessment.flag.index);
      return f != 0 ? f : b.hit.rssi.compareTo(a.hit.rssi);
    });
    return rows;
  }

  Future<void> _scan() async {
    if (!await _s.ble.isSupported()) {
      if (mounted) setState(() => _phase = _Phase.unsupported);
      return;
    }
    final perm = await _s.permissions.bluetoothScan();
    if (!mounted) return;
    if (perm != PermState.granted) {
      setState(() => _phase = perm == PermState.blockedForever ? _Phase.blocked : _Phase.denied);
      return;
    }
    if (!await _s.ble.ensureOn()) {
      if (mounted) setState(() => _phase = _Phase.off);
      return;
    }
    if (!mounted) return;
    setState(() {
      _phase = _Phase.scanning;
      _rows = const [];
    });
    _sub?.cancel();
    _sub = _s.ble.scan(widget.scanDuration).listen(
      (hits) {
        if (mounted) setState(() => _rows = _judge(hits));
      },
      onDone: _finish,
      onError: (Object _) => _finish(),
    );
  }

  void _finish() {
    if (!mounted) return;
    setState(() => _phase = _Phase.done);
    _s.results.set(
      ScanKind.bluetooth,
      summarizeBle([for (final r in _rows) r.assessment], count: _rows.length),
    );
  }

  UiStatus _status(BleFlag f) => switch (f) {
        BleFlag.cameraLike => UiStatus.danger,
        BleFlag.unnamed => UiStatus.warning,
        BleFlag.none => UiStatus.neutral,
      };

  @override
  Widget build(BuildContext context) {
    return UiScaffold(
      appBar: const UiAppBar(title: 'Bluetooth scan', back: true),
      scrollable: true,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _children(context),
      ),
    );
  }

  List<Widget> _children(BuildContext context) {
    switch (_phase) {
      case _Phase.idle:
        return const [UiProgressBar.indeterminate(label: 'Getting ready')];
      case _Phase.unsupported:
        return const [
          UiEmptyState(
            icon: Icons.bluetooth_disabled_rounded,
            title: 'No Bluetooth LE',
            message: 'This phone cannot scan for Bluetooth Low Energy devices. Skip this check.',
          ),
        ];
      case _Phase.denied:
        return [
          UiEmptyState(
            icon: Icons.bluetooth_disabled_rounded,
            title: 'Bluetooth permission needed',
            message: 'Snoop needs to scan for nearby Bluetooth devices. It does not connect to them or track your location.',
            action: UiButton('Allow', onPressed: _scan),
          ),
        ];
      case _Phase.blocked:
        return [
          UiEmptyState(
            icon: Icons.bluetooth_disabled_rounded,
            title: 'Bluetooth is blocked',
            message: 'Allow Nearby devices for Snoop in the system settings, then come back.',
            action: UiButton('Open settings', onPressed: _s.permissions.openSettings),
          ),
        ];
      case _Phase.off:
        return [
          UiEmptyState(
            icon: Icons.bluetooth_disabled_rounded,
            title: 'Bluetooth is off',
            message: 'Switch Bluetooth on to scan.',
            action: UiButton('Try again', onPressed: _scan),
          ),
        ];
      case _Phase.scanning:
      case _Phase.done:
        return _results(context);
    }
  }

  List<Widget> _results(BuildContext context) {
    final scanning = _phase == _Phase.scanning;
    final flagged = _rows.where((r) => r.assessment.flag != BleFlag.none).length;
    return [
      if (scanning)
        const UiProgressBar.indeterminate(label: 'Listening for Bluetooth devices')
      else
        UiAlert(
          _rows.isEmpty
              ? 'No Bluetooth devices were heard. On Android 11 and older, also allow Location for Snoop.'
              : '${_rows.length} devices heard, $flagged worth a look.',
          title: 'Scan finished',
          status: _rows.isEmpty ? UiStatus.info : (flagged > 0 ? UiStatus.warning : UiStatus.success),
        ),
      const UiGap(UiSpace.md),
      if (_rows.isNotEmpty)
        UiListGroup(
          header: 'Nearby devices (${_rows.length})',
          footer: 'Stronger signal (closer to 0 dBm) means the device is nearer to you.',
          children: [
            for (final r in _rows)
              UiListTile(
                r.hit.name.isEmpty ? 'Unnamed device' : r.hit.name,
                subtitle: '${r.hit.rssi} dBm${r.assessment.reasons.isEmpty ? '' : ' · ${r.assessment.reasons.first}'}',
                icon: Icons.bluetooth_rounded,
                iconStatus: _status(r.assessment.flag) == UiStatus.neutral ? UiStatus.accent : _status(r.assessment.flag),
                trailing: r.assessment.flag == BleFlag.none
                    ? null
                    : UiStatusPill(r.assessment.flag.label, status: _status(r.assessment.flag)),
              ),
          ],
        ),
      const UiGap(UiSpace.md),
      if (!scanning) ...[
        UiButton('Scan again', icon: Icons.refresh_rounded, variant: UiButtonVariant.secondary, expand: true, onPressed: _scan),
        const UiGap(UiSpace.lg),
      ],
      const UiAlert(
        'Most hidden cameras use Wi-Fi, not Bluetooth, and many ordinary phones, watches and earbuds advertise without a name. '
        'Treat this as a hint, not a verdict.',
        title: 'Limits',
        status: UiStatus.info,
      ),
      const UiGap(UiSpace.lg),
    ];
  }
}
