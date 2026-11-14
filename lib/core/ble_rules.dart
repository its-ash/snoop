/// Rules for flagging Bluetooth LE advertisers that might be a camera.
///
/// Most hidden cameras use Wi-Fi, not Bluetooth, and many phones and watches
/// advertise without a name, so this scan only gives hints.
library;

import 'classify.dart';
import 'verdict.dart';

enum BleFlag {
  none('Nothing odd'),
  unnamed('No name'),
  cameraLike('Camera-like');

  const BleFlag(this.label);

  final String label;
}

class BleAssessment {
  const BleAssessment(this.flag, this.reasons);

  final BleFlag flag;
  final List<String> reasons;
}

/// Service UUIDs (16-bit, 4 hex digits) that mean something for this check.
const _uuidHints = <String, String>{
  'fff0': 'Uses a generic vendor service (common in cheap IoT cameras)',
  'ffe0': 'Uses a generic serial service (common in cheap IoT modules)',
};

/// Judges one advertisement. [rssi] is only used for the "very close" hint.
BleAssessment assessBle({
  required String name,
  required List<String> serviceUuids,
  required int rssi,
  required bool hasManufacturerData,
}) {
  final reasons = <String>[];
  final word = cameraWordIn(name);
  if (word != null) {
    reasons.add('Name contains "$word"');
    return BleAssessment(BleFlag.cameraLike, reasons);
  }
  for (final u in serviceUuids) {
    final short = _short(u);
    final hint = _uuidHints[short];
    if (hint != null) reasons.add(hint);
  }
  if (name.trim().isEmpty) {
    reasons.add(rssi > -55 ? 'Unnamed and very close to you' : 'Unnamed device');
    return BleAssessment(BleFlag.unnamed, reasons);
  }
  if (reasons.isNotEmpty) return BleAssessment(BleFlag.unnamed, reasons);
  return const BleAssessment(BleFlag.none, []);
}

/// `0000fff0-0000-1000-8000-00805f9b34fb` or `fff0` -> `fff0`.
String _short(String uuid) {
  final u = uuid.toLowerCase();
  if (u.length == 36 && u.endsWith('-0000-1000-8000-00805f9b34fb')) return u.substring(4, 8);
  return u;
}

/// Headline for a finished Bluetooth scan.
ScanSummary summarizeBle(Iterable<BleAssessment> all, {required int count}) {
  final cam = all.where((a) => a.flag == BleFlag.cameraLike).length;
  final odd = all.where((a) => a.flag == BleFlag.unnamed && a.reasons.any((r) => r.startsWith('Unnamed and very close') || r.startsWith('Uses'))).length;
  if (cam > 0) return ScanSummary(Verdict.alert, '$cam camera-like device${cam == 1 ? '' : 's'} nearby');
  if (odd > 0) return ScanSummary(Verdict.review, '$odd unnamed device${odd == 1 ? '' : 's'} close by');
  return ScanSummary(Verdict.clear, count == 0 ? 'No Bluetooth devices found' : 'No camera signs among $count devices');
}
