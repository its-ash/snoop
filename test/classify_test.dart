import 'package:flutter_test/flutter_test.dart';
import 'package:snoop/core/ble_rules.dart';
import 'package:snoop/core/camera_ports.dart';
import 'package:snoop/core/classify.dart';
import 'package:snoop/core/onvif.dart';
import 'package:snoop/core/oui.dart';
import 'package:snoop/core/verdict.dart';

void main() {
  group('ports', () {
    test('lists the camera ports from the brief', () {
      expect(probePorts, containsAll([554, 8554, 80, 8080, 8000, 37777, 34567, 8899, 1935]));
    });
    test('RTSP and vendor ports are strong, web ports weak', () {
      expect(portInfo(554)!.weight, greaterThanOrEqualTo(55));
      expect(portInfo(37777)!.weight, greaterThanOrEqualTo(55));
      expect(portInfo(80)!.weight, lessThan(10));
      expect(portInfo(9999), isNull);
    });
  });

  group('oui', () {
    test('normalises MAC formats', () {
      expect(normalizeMac('4c:bd:8f:01:02:03'), '4CBD8F010203');
      expect(normalizeMac('4C-BD-8F-01-02-03'), '4CBD8F010203');
      expect(normalizeMac('nonsense'), isNull);
    });
    test('finds camera makers', () {
      expect(lookupVendor('4C:BD:8F:11:22:33')!.name, 'Hikvision');
      expect(lookupVendor('9c:8e:cd:00:00:01')!.kind, OuiKind.camera);
      expect(lookupVendor('2C:AA:8E:00:00:01')!.name, 'Wyze');
      expect(lookupVendor('24:6F:28:00:00:01')!.kind, OuiKind.iot);
    });
    test('unknown and random MACs have no vendor', () {
      expect(lookupVendor('00:11:22:33:44:55'), isNull);
      // 4E = locally administered bit set: a private address, not Hikvision.
      expect(isRandomMac('4E:BD:8F:11:22:33'), isTrue);
      expect(lookupVendor('4E:BD:8F:11:22:33'), isNull);
    });
    test('all keys are 6 upper case hex digits and none is a random MAC', () {
      for (final k in ouiKeys) {
        expect(RegExp(r'^[0-9A-F]{6}$').hasMatch(k), isTrue, reason: k);
        expect(isRandomMac('${k}000000'), isFalse, reason: k);
      }
    });
  });

  group('onvif', () {
    const reply = '<?xml version="1.0"?><s:Envelope><s:Body><d:ProbeMatches><d:ProbeMatch>'
        '<d:Types>dn:NetworkVideoTransmitter</d:Types>'
        '<d:Scopes>onvif://www.onvif.org/name/IPC-Front onvif://www.onvif.org/hardware/DS-2CD2043G0-I</d:Scopes>'
        '<d:XAddrs>http://192.168.1.64/onvif/device_service</d:XAddrs>'
        '</d:ProbeMatch></d:ProbeMatches></s:Body></s:Envelope>';

    test('probe asks for network video transmitters', () {
      final p = buildOnvifProbe('abc');
      expect(p, contains('NetworkVideoTransmitter'));
      expect(p, contains('uuid:abc'));
    });
    test('parses a ProbeMatch', () {
      final m = parseOnvifResponse(reply)!;
      expect(m.host, '192.168.1.64');
      expect(m.name, 'IPC-Front');
      expect(m.hardware, 'DS-2CD2043G0-I');
      expect(m.label, 'IPC-Front DS-2CD2043G0-I');
    });
    test('ignores other XML', () {
      expect(parseOnvifResponse('<html></html>'), isNull);
    });
  });

  group('assessHost', () {
    test('RTSP port open is a likely camera', () {
      final a = assessHost(HostEvidence(ip: '192.168.1.20', openPorts: {554, 80}));
      expect(a.likelihood, CameraLikelihood.likely);
      expect(a.reasons.join(' '), contains('554'));
    });
    test('ONVIF reply alone is a likely camera', () {
      final a = assessHost(HostEvidence(ip: '192.168.1.21', onvif: const OnvifMatch(name: 'cam')));
      expect(a.likelihood, CameraLikelihood.likely);
    });
    test('Dahua control port is a likely camera', () {
      expect(assessHost(HostEvidence(ip: 'x', openPorts: {37777})).likelihood, CameraLikelihood.likely);
      expect(assessHost(HostEvidence(ip: 'x', openPorts: {34567})).likelihood, CameraLikelihood.likely);
    });
    test('camera maker MAC plus web port is likely', () {
      final a = assessHost(HostEvidence(ip: 'x', mac: '4C:BD:8F:00:00:01', openPorts: {80, 8000}));
      expect(a.likelihood, CameraLikelihood.likely);
      expect(a.vendor!.name, 'Hikvision');
    });
    test('IoT chip maker alone is only unlikely, with a name it is possible', () {
      expect(assessHost(HostEvidence(ip: 'x', mac: '24:6F:28:00:00:01')).likelihood, CameraLikelihood.unlikely);
      final a = assessHost(HostEvidence(ip: 'x', mac: '24:6F:28:00:00:01', names: {'esp32-cam-01'}));
      expect(a.likelihood, CameraLikelihood.possible);
    });
    test('camera-like name is possible', () {
      expect(assessHost(HostEvidence(ip: 'x', names: {'IPCamera-7F'})).likelihood, CameraLikelihood.possible);
    });
    test('words are matched whole: campus is not a camera', () {
      expect(cameraWordIn('campus-laptop'), isNull);
      expect(cameraWordIn('Living-Room-Cam'), 'cam');
    });
    test('web page hints count', () {
      final a = assessHost(HostEvidence(ip: 'x', openPorts: {80}, httpHint: 'App-webs realm="IP Camera Login"'));
      expect(a.likelihood, CameraLikelihood.possible);
    });
    test('plain web server is unlikely', () {
      expect(assessHost(HostEvidence(ip: 'x', openPorts: {80, 8080})).likelihood, CameraLikelihood.unlikely);
    });
    test('printers with web pages stay unlikely', () {
      final a = assessHost(HostEvidence(ip: 'x', openPorts: {80}, names: {'Epson Printer'}, services: {'_ipp._tcp'}));
      expect(a.likelihood, CameraLikelihood.unlikely);
    });
    test('the router and this phone are never flagged', () {
      expect(assessHost(HostEvidence(ip: 'x', openPorts: {80}, isGateway: true)).likelihood, CameraLikelihood.unlikely);
      expect(assessHost(HostEvidence(ip: 'x', openPorts: {554}, isSelf: true)).likelihood, CameraLikelihood.unlikely);
    });
    test('a camera service advertised over mDNS is possible or better', () {
      final a = assessHost(HostEvidence(ip: 'x', services: {'_rtsp._tcp'}));
      expect(a.likelihood, CameraLikelihood.possible);
    });
    test('score is clamped to 0..100', () {
      final a = assessHost(HostEvidence(
        ip: 'x',
        mac: '4C:BD:8F:00:00:01',
        openPorts: {554, 8554, 37777, 34567, 1935},
        names: {'ipcam'},
        onvif: const OnvifMatch(),
        rtspAnswered: true,
      ));
      expect(a.score, 100);
    });
  });

  group('summaries', () {
    HostAssessment of(CameraLikelihood l) => HostAssessment(likelihood: l, score: 0, reasons: const []);

    test('network verdicts', () {
      expect(summarizeNetwork([of(CameraLikelihood.unlikely)], hostCount: 1).verdict, Verdict.clear);
      expect(summarizeNetwork([of(CameraLikelihood.possible)], hostCount: 1).verdict, Verdict.review);
      final s = summarizeNetwork([of(CameraLikelihood.likely), of(CameraLikelihood.likely)], hostCount: 4);
      expect(s.verdict, Verdict.alert);
      expect(s.text, contains('2 likely cameras'));
    });
    test('worst verdict wins', () {
      expect(ScanSummary.worst([Verdict.clear, Verdict.alert, Verdict.review]), Verdict.alert);
      expect(ScanSummary.worst([]), Verdict.notRun);
    });
  });

  group('ble', () {
    test('camera-like name', () {
      final a = assessBle(name: 'IPCAM_8821', serviceUuids: const [], rssi: -70, hasManufacturerData: false);
      expect(a.flag, BleFlag.cameraLike);
    });
    test('unnamed close device is flagged, ordinary named one is not', () {
      final close = assessBle(name: '', serviceUuids: const [], rssi: -40, hasManufacturerData: true);
      expect(close.flag, BleFlag.unnamed);
      expect(close.reasons.first, contains('very close'));
      final named = assessBle(name: 'Galaxy Buds', serviceUuids: const [], rssi: -50, hasManufacturerData: true);
      expect(named.flag, BleFlag.none);
    });
    test('generic vendor service gets a hint', () {
      final a = assessBle(
        name: 'XY-100',
        serviceUuids: const ['0000fff0-0000-1000-8000-00805f9b34fb'],
        rssi: -60,
        hasManufacturerData: false,
      );
      expect(a.flag, BleFlag.unnamed);
    });
    test('summaries', () {
      const cam = BleAssessment(BleFlag.cameraLike, ['x']);
      const none = BleAssessment(BleFlag.none, []);
      expect(summarizeBle([cam, none], count: 2).verdict, Verdict.alert);
      expect(summarizeBle([none], count: 1).verdict, Verdict.clear);
      expect(summarizeBle(const [], count: 0).text, contains('No Bluetooth'));
    });
  });
}
