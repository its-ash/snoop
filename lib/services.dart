import 'package:flutter/foundation.dart';

import 'core/verdict.dart';
import 'platform/ble.dart';
import 'platform/device_channel.dart';
import 'platform/net_channel.dart';
import 'platform/permissions.dart';
import 'scan/net_scanner.dart';
import 'settings/settings_store.dart';

/// The five scans of the checklist.
enum ScanKind { network, ir, glint, magnet, bluetooth }

/// What each scan found during this check. Kept in memory only, so one
/// room's results never carry over to the next.
class ScanResults extends ChangeNotifier {
  final Map<ScanKind, ScanSummary> _results = {};

  ScanSummary of(ScanKind k) => _results[k] ?? ScanSummary.none;

  void set(ScanKind k, ScanSummary s) {
    // A scan that has not run never overwrites a real result.
    if (s.verdict == Verdict.notRun && _results.containsKey(k)) return;
    _results[k] = s;
    notifyListeners();
  }

  void reset() {
    _results.clear();
    notifyListeners();
  }

  int get doneCount => ScanKind.values.where((k) => of(k).verdict != Verdict.notRun).length;

  Verdict get overall => ScanSummary.worst(ScanKind.values.map((k) => of(k).verdict));
}

/// Everything the screens need from the outside world. Faked in tests.
class Services {
  Services({
    required this.settings,
    required this.device,
    required this.net,
    required this.scanner,
    required this.ble,
    required this.permissions,
    ScanResults? results,
  }) : results = results ?? ScanResults();

  factory Services.real(SettingsStore settings) {
    const net = NetChannel();
    return Services(
      settings: settings,
      device: const DeviceChannel(),
      net: net,
      scanner: NetScanner(net),
      ble: const FlutterBlePlatform(),
      permissions: const SystemPermissions(),
    );
  }

  final SettingsStore settings;
  final Device device;
  final NetPlatform net;
  final NetworkScan scanner;
  final BlePlatform ble;
  final Permissions permissions;
  final ScanResults results;
}
