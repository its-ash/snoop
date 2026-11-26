import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

/// One Bluetooth LE advertiser seen during a scan.
class BleHit {
  const BleHit({
    required this.id,
    required this.name,
    required this.rssi,
    this.serviceUuids = const [],
    this.hasManufacturerData = false,
  });

  /// Address (may be randomised by the other device).
  final String id;

  /// Advertised name, empty when it has none.
  final String name;
  final int rssi;
  final List<String> serviceUuids;
  final bool hasManufacturerData;
}

/// Bluetooth LE scanning. Abstract so screens can be tested.
abstract class BlePlatform {
  /// False on phones without Bluetooth LE.
  Future<bool> isSupported();

  /// True when Bluetooth is on, asking the user to switch it on if needed.
  Future<bool> ensureOn();

  /// Scans for [duration]. The stream emits the full list of hits so far and
  /// then closes.
  Stream<List<BleHit>> scan(Duration duration);

  Future<void> stop();
}

class FlutterBlePlatform implements BlePlatform {
  const FlutterBlePlatform();

  @override
  Future<bool> isSupported() async {
    try {
      return await FlutterBluePlus.isSupported;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> ensureOn() async {
    try {
      if (FlutterBluePlus.adapterStateNow == BluetoothAdapterState.on) return true;
      await FlutterBluePlus.turnOn();
      final s = await FlutterBluePlus.adapterState
          .firstWhere((s) => s == BluetoothAdapterState.on || s == BluetoothAdapterState.off)
          .timeout(const Duration(seconds: 8));
      return s == BluetoothAdapterState.on;
    } catch (_) {
      return FlutterBluePlus.adapterStateNow == BluetoothAdapterState.on;
    }
  }

  @override
  Stream<List<BleHit>> scan(Duration duration) async* {
    final hits = <String, BleHit>{};
    final controller = StreamController<List<BleHit>>();
    final sub = FlutterBluePlus.onScanResults.listen((results) {
      for (final r in results) {
        final ad = r.advertisementData;
        final name = ad.advName.isNotEmpty ? ad.advName : r.device.platformName;
        hits[r.device.remoteId.str] = BleHit(
          id: r.device.remoteId.str,
          name: name,
          rssi: r.rssi,
          serviceUuids: [for (final g in ad.serviceUuids) g.str],
          hasManufacturerData: ad.manufacturerData.isNotEmpty,
        );
      }
      if (!controller.isClosed) controller.add(hits.values.toList());
    });
    try {
      await FlutterBluePlus.startScan(timeout: duration);
      final timer = Timer(duration + const Duration(milliseconds: 400), () {
        if (!controller.isClosed) controller.close();
      });
      try {
        yield* controller.stream;
      } finally {
        timer.cancel();
      }
    } finally {
      await sub.cancel();
      if (!controller.isClosed) await controller.close();
      try {
        await FlutterBluePlus.stopScan();
      } catch (_) {}
    }
  }

  @override
  Future<void> stop() async {
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {}
  }
}
