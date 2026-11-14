/// Rules that turn what a network scan learned about a device into a
/// "Likely camera / Possible / Unlikely" call, with the reasons.
///
/// These are heuristics. A camera on its own mobile data, a recorder that
/// stores locally, or a device that stays silent cannot be seen at all.
library;

import 'camera_ports.dart';
import 'onvif.dart';
import 'oui.dart';
import 'verdict.dart';

enum CameraLikelihood {
  unlikely('Unlikely'),
  possible('Possible camera'),
  likely('Likely camera');

  const CameraLikelihood(this.label);

  final String label;
}

/// Everything a scan learned about one device.
class HostEvidence {
  HostEvidence({
    required this.ip,
    this.mac,
    Set<int>? openPorts,
    Set<String>? names,
    Set<String>? services,
    this.ssdpServer,
    this.httpHint,
    this.rtspAnswered = false,
    this.onvif,
    this.isGateway = false,
    this.isSelf = false,
  })  : openPorts = openPorts ?? <int>{},
        names = names ?? <String>{},
        services = services ?? <String>{};

  final String ip;

  /// MAC address when Android let the app read it (often not).
  String? mac;
  final Set<int> openPorts;
  final Set<String> names;

  /// mDNS service types and UPnP device / search types.
  final Set<String> services;
  String? ssdpServer;

  /// Server header and page title from a web port, lower case or not.
  String? httpHint;

  /// A reply to an RTSP `OPTIONS` request started with `RTSP/`.
  bool rtspAnswered;
  OnvifMatch? onvif;
  bool isGateway;
  bool isSelf;
}

/// The call about one device.
class HostAssessment {
  const HostAssessment({
    required this.likelihood,
    required this.score,
    required this.reasons,
    this.vendor,
  });

  final CameraLikelihood likelihood;

  /// 0..100.
  final int score;
  final List<String> reasons;
  final OuiVendor? vendor;
}

/// Words that point to a camera in a hostname, service name or web page.
final RegExp cameraWords = RegExp(
  r'(?:^|[^a-z])(ip ?cam(?:era)?|ipc|cam|camera|webcam|dvr|nvr|onvif|rtsp|hikvision|dahua|reolink|ezviz|wyze|imilab|'
  r'foscam|amcrest|tapo|eufy|ds-2cd\w*|esp32-?cam|network ?video|netcam|surveillance)(?:[^a-z]|$)',
  caseSensitive: false,
);

/// Words that point to a harmless device.
final RegExp benignWords = RegExp(
  r'(?:^|[^a-z])(printer|laserjet|officejet|epson|brother|tv|bravia|chromecast|roku|sonos|echo|homepod|iphone|ipad|'
  r'macbook|galaxy|android|pixel|router|playstation|xbox|nintendo|laptop|desktop)(?:[^a-z]|$)',
  caseSensitive: false,
);

/// First camera word found in [text], or null.
String? cameraWordIn(String? text) {
  if (text == null || text.isEmpty) return null;
  return cameraWords.firstMatch(text)?.group(1)?.toLowerCase();
}

const _cameraServices = ['_rtsp.', '_onvif.', '_axis-video.', 'networkvideotransmitter', 'urn:schemas-upnp-org:device:camera'];

/// Scores one device.
HostAssessment assessHost(HostEvidence e) {
  final reasons = <String>[];
  OuiVendor? vendor;
  if (e.mac != null) vendor = lookupVendor(e.mac!);

  if (e.isSelf) {
    return const HostAssessment(likelihood: CameraLikelihood.unlikely, score: 0, reasons: ['This phone'], vendor: null);
  }

  var score = 0;
  var strong = false;

  if (e.onvif != null) {
    score += 70;
    strong = true;
    final l = e.onvif!.label;
    reasons.add('Answered an ONVIF camera discovery probe${l == null ? '' : ' ($l)'}');
  }

  if (e.rtspAnswered) {
    score += 15;
    reasons.add('Replied to an RTSP video request');
  }

  var portScore = 0;
  for (final p in e.openPorts.toList()..sort()) {
    final info = portInfo(p);
    if (info == null) continue;
    portScore += info.weight;
    if (info.weight >= 10) {
      reasons.add('Port $p open: ${info.label}');
    }
    if (info.weight >= 55) strong = true;
  }
  score += portScore > 90 ? 90 : portScore;

  if (vendor != null) {
    if (vendor.kind == OuiKind.camera) {
      score += 45;
      reasons.add('MAC address belongs to ${vendor.name}, a camera maker');
    } else {
      score += 15;
      reasons.add('MAC address belongs to ${vendor.name}, whose chips many cheap cameras use');
    }
  }

  final nameWord = e.names.map(cameraWordIn).whereType<String>().firstOrNull;
  if (nameWord != null) {
    score += 40;
    reasons.add('Device name contains "$nameWord"');
  }

  final serviceText = [...e.services, if (e.ssdpServer != null) e.ssdpServer!].join(' ').toLowerCase();
  if (_cameraServices.any(serviceText.contains)) {
    score += 50;
    reasons.add('Advertises a camera / video service');
  } else {
    final w = cameraWordIn(serviceText);
    if (w != null) {
      score += 30;
      reasons.add('Network description mentions "$w"');
    }
  }

  final webWord = cameraWordIn(e.httpHint);
  if (webWord != null) {
    score += 40;
    reasons.add('Its web page mentions "$webWord"');
  }

  if (!strong && score > 0) {
    final text = [...e.names, serviceText, e.httpHint ?? ''].join(' ');
    final benign = benignWords.firstMatch(text)?.group(1)?.toLowerCase();
    if (benign != null) {
      score -= 20;
      reasons.add('Looks like a $benign, which is usually harmless');
    }
  }

  if (e.isGateway && !strong) {
    return HostAssessment(
      likelihood: CameraLikelihood.unlikely,
      score: 0,
      reasons: const ['Your Wi-Fi router'],
      vendor: vendor,
    );
  }

  score = score.clamp(0, 100);
  final level = score >= 60
      ? CameraLikelihood.likely
      : score >= 25
          ? CameraLikelihood.possible
          : CameraLikelihood.unlikely;
  return HostAssessment(likelihood: level, score: score, reasons: reasons, vendor: vendor);
}

/// The headline for a finished network scan.
ScanSummary summarizeNetwork(Iterable<HostAssessment> all, {required int hostCount}) {
  final likely = all.where((a) => a.likelihood == CameraLikelihood.likely).length;
  final possible = all.where((a) => a.likelihood == CameraLikelihood.possible).length;
  if (likely > 0) {
    return ScanSummary(Verdict.alert, '$likely likely camera${likely == 1 ? '' : 's'} on this network');
  }
  if (possible > 0) {
    return ScanSummary(Verdict.review, '$possible device${possible == 1 ? '' : 's'} worth checking');
  }
  return ScanSummary(Verdict.clear, 'No camera signs among $hostCount devices');
}
