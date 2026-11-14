import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/camera_ports.dart';
import '../core/classify.dart';
import '../core/onvif.dart';
import '../core/pool.dart';
import '../core/ssdp.dart';
import '../core/subnet.dart';
import '../platform/net_channel.dart';

class ScanProgress {
  const ScanProgress(this.fraction, this.message);
  final double fraction;
  final String message;
}

/// One device on the network with the call made about it.
class ScannedHost {
  const ScannedHost(this.evidence, this.assessment);

  final HostEvidence evidence;
  final HostAssessment assessment;

  String get ip => evidence.ip;

  /// Best display name: ONVIF label, a hostname, a vendor, else the address.
  String get title {
    final e = evidence;
    final onvif = e.onvif?.label;
    if (onvif != null) return onvif;
    if (e.names.isNotEmpty) return e.names.first;
    if (assessment.vendor != null) return '${assessment.vendor!.name} device';
    if (e.isGateway) return 'Wi-Fi router';
    if (e.isSelf) return 'This phone';
    return 'Unnamed device';
  }
}

class NetScanResult {
  const NetScanResult({required this.info, required this.hosts, required this.capped, required this.macsKnown});

  final NetInfo info;
  final List<ScannedHost> hosts;

  /// The network was wider than /22, so only the block around this phone was scanned.
  final bool capped;

  /// Android gave us MAC addresses (so vendor checks could run).
  final bool macsKnown;

  /// Cameras first, then by address.
  List<ScannedHost> get sorted => [...hosts]..sort((a, b) {
      final c = b.assessment.score.compareTo(a.assessment.score);
      return c != 0 ? c : compareIps(a.ip, b.ip);
    });
}

/// Runs a network scan. Abstract so screens can be tested with a fake.
abstract class NetworkScan {
  Future<NetScanResult?> run(NetInfo info, {void Function(ScanProgress)? onProgress});
  void cancel();
}

/// mDNS service types worth browsing: cameras, plus common harmless ones so
/// that those devices get a name.
const browseTypes = <String>[
  '_rtsp._tcp',
  '_onvif._tcp',
  '_axis-video._tcp',
  '_http._tcp',
  '_hap._tcp',
  '_googlecast._tcp',
  '_airplay._tcp',
  '_ipp._tcp',
];

enum _Tcp { open, refused, closed }

/// Scans the current Wi-Fi network for cameras: ping and port sweep, RTSP and
/// web banners, mDNS, SSDP/UPnP and an ONVIF discovery probe.
class NetScanner implements NetworkScan {
  NetScanner(this.platform);

  final NetPlatform platform;

  static const _hostConcurrency = 28; // x9 sockets each: stays under the fd limit
  static const _tcpTimeout = Duration(milliseconds: 350);

  bool _cancel = false;

  @override
  void cancel() => _cancel = true;

  @override
  Future<NetScanResult?> run(NetInfo info, {void Function(ScanProgress)? onProgress}) async {
    _cancel = false;
    final subnet = info.subnet;
    if (subnet == null) return null;
    final hosts = subnet.hosts();
    void report(double f, String m) => onProgress?.call(ScanProgress(f.clamp(0, 1), m));

    await platform.setMulticast(true);
    try {
      report(0, 'Starting scan');
      final nsd = platform.browseServices(browseTypes, durationMs: 6000);
      final ssdp = _ssdp(subnet);
      final onvif = _onvif(subnet);

      // 1. Sweep: ping + camera port probes.
      final alive = <String, Set<int>>{};
      var done = 0;
      await forEachLimited(hosts, _hostConcurrency, (ip) async {
        final r = await _probeHost(ip);
        if (r != null) alive[ip] = r;
        done++;
        if (done % 8 == 0 || done == hosts.length) {
          report(0.7 * done / hosts.length, 'Probing $done of ${hosts.length} addresses');
        }
      }, cancelled: () => _cancel);
      if (_cancel) return null;

      final now = <String, HostEvidence>{};
      HostEvidence ev(String ip) => now.putIfAbsent(
            ip,
            () => HostEvidence(ip: ip, isGateway: ip == info.gateway, isSelf: ip == info.ip),
          );
      for (final e in alive.entries) {
        ev(e.key).openPorts.addAll(e.value);
      }
      ev(info.ip);

      // 2. Banners and names for hosts that answered.
      report(0.74, 'Reading camera banners and names');
      final targets = alive.keys.toList();
      await Future.wait([
        forEachLimited(targets, 12, (ip) async {
          final e = ev(ip);
          for (final p in rtspPorts) {
            if (e.openPorts.contains(p) && await _rtsp(ip, p)) e.rtspAnswered = true;
          }
          final hints = <String>[];
          for (final p in httpPorts) {
            if (e.openPorts.contains(p)) {
              final h = await _httpHint(ip, p, subnet);
              if (h != null) hints.add(h);
            }
          }
          if (hints.isNotEmpty) e.httpHint = hints.join(' ');
        }, cancelled: () => _cancel),
        forEachLimited(targets, 16, (ip) async {
          final n = await _reverse(ip);
          if (n != null) ev(ip).names.add(n);
        }, cancelled: () => _cancel),
      ]);
      if (_cancel) return null;

      // 3. Discovery results.
      report(0.9, 'Waiting for camera discovery replies');
      for (final hit in await nsd) {
        if (!subnet.contains(hit.ip)) continue;
        final e = ev(hit.ip);
        if (hit.name.isNotEmpty) e.names.add(hit.name);
        e.services.add(hit.type);
      }
      for (final x in (await ssdp).entries) {
        final e = ev(x.key);
        e.names.addAll(x.value.names);
        e.services.addAll(x.value.services);
        e.ssdpServer = x.value.server ?? e.ssdpServer;
      }
      for (final x in (await onvif).entries) {
        ev(x.key).onvif = x.value;
      }

      // 4. MAC addresses, when Android lets us read them.
      final arp = await platform.arpTable();
      for (final x in arp.entries) {
        if (now.containsKey(x.key)) now[x.key]!.mac = x.value;
      }

      final list = [
        for (final e in now.values) ScannedHost(e, assessHost(e)),
      ]..sort((a, b) => compareIps(a.ip, b.ip));
      report(1, 'Done');
      return NetScanResult(info: info, hosts: list, capped: subnet.isCapped, macsKnown: arp.isNotEmpty);
    } finally {
      await platform.setMulticast(false);
    }
  }

  /// Open camera ports when the host is alive, null when nothing answered.
  Future<Set<int>?> _probeHost(String ip) async {
    final results = await Future.wait([
      platform.ping(ip, timeoutMs: 350),
      for (final p in probePorts) _tcp(ip, p),
    ]);
    final pingMs = results.first as double?;
    final open = <int>{};
    var alive = pingMs != null;
    for (var i = 0; i < probePorts.length; i++) {
      final r = results[i + 1] as _Tcp;
      if (r == _Tcp.open) open.add(probePorts[i]);
      if (r != _Tcp.closed) alive = true;
    }
    return alive ? open : null;
  }

  /// A refused connection still proves the host is there (errno 111 Linux, 61 macOS).
  Future<_Tcp> _tcp(String ip, int port) async {
    try {
      final s = await Socket.connect(ip, port, timeout: _tcpTimeout);
      s.destroy();
      return _Tcp.open;
    } on SocketException catch (e) {
      final c = e.osError?.errorCode;
      return (c == 111 || c == 61) ? _Tcp.refused : _Tcp.closed;
    } catch (_) {
      return _Tcp.closed;
    }
  }

  /// True when the host answers an RTSP `OPTIONS` request like a camera.
  Future<bool> _rtsp(String ip, int port) async {
    Socket? s;
    try {
      s = await Socket.connect(ip, port, timeout: const Duration(seconds: 1));
      s.write('OPTIONS rtsp://$ip:$port/ RTSP/1.0\r\nCSeq: 1\r\nUser-Agent: Snoop\r\n\r\n');
      final first = await s.first.timeout(const Duration(milliseconds: 1500));
      return utf8.decode(first, allowMalformed: true).startsWith('RTSP/');
    } catch (_) {
      return false;
    } finally {
      s?.destroy();
    }
  }

  /// Server header, login realm and page title of a device's web page.
  Future<String?> _httpHint(String ip, int port, Subnet subnet) async {
    if (!subnet.contains(ip)) return null;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    try {
      final req = await client.getUrl(Uri.parse('http://$ip:$port/')).timeout(const Duration(seconds: 2));
      final res = await req.close().timeout(const Duration(seconds: 2));
      final parts = <String>[];
      final server = res.headers.value(HttpHeaders.serverHeader);
      if (server != null) parts.add(server);
      final auth = res.headers.value(HttpHeaders.wwwAuthenticateHeader);
      if (auth != null) parts.add(auth);
      final body = await res
          .transform(const Utf8Decoder(allowMalformed: true))
          .join()
          .timeout(const Duration(seconds: 2), onTimeout: () => '');
      final head = body.length > 4000 ? body.substring(0, 4000) : body;
      final title = RegExp(r'<title[^>]*>([^<]*)</title>', caseSensitive: false).firstMatch(head)?.group(1)?.trim();
      if (title != null && title.isNotEmpty) parts.add(title);
      return parts.isEmpty ? null : parts.join(' ');
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<String?> _reverse(String ip) async {
    try {
      final r = await InternetAddress(ip).reverse().timeout(const Duration(milliseconds: 1500));
      final h = r.host;
      if (h == ip || h.isEmpty) return null;
      return h.replaceAll(RegExp(r'\.(local|lan|home|localdomain)\.?$'), '');
    } catch (_) {
      return null;
    }
  }

  /// ONVIF WS-Discovery: cameras that support ONVIF answer a multicast probe.
  Future<Map<String, OnvifMatch>> _onvif(Subnet subnet) async {
    final out = <String, OnvifMatch>{};
    RawDatagramSocket? sock;
    try {
      sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      sock.listen((ev) {
        if (ev != RawSocketEvent.read) return;
        final dg = sock!.receive();
        if (dg == null) return;
        final m = parseOnvifResponse(utf8.decode(dg.data, allowMalformed: true));
        if (m == null) return;
        final ip = dg.address.address;
        if (subnet.contains(ip)) out[ip] = m;
      });
      final id = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
      final probe = onvifProbeBytes('snoop-$id');
      for (var i = 0; i < 3; i++) {
        sock.send(probe, InternetAddress(wsDiscoveryAddress), wsDiscoveryPort);
        await Future<void>.delayed(const Duration(milliseconds: 800));
      }
      await Future<void>.delayed(const Duration(milliseconds: 1500));
    } catch (_) {
      // Multicast unavailable on this network.
    } finally {
      sock?.close();
    }
    return out;
  }

  Future<Map<String, _SsdpInfo>> _ssdp(Subnet subnet) async {
    final responses = <String, SsdpResponse>{};
    RawDatagramSocket? sock;
    try {
      sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      sock.listen((ev) {
        if (ev != RawSocketEvent.read) return;
        final dg = sock!.receive();
        if (dg == null) return;
        final r = parseSsdpResponse(utf8.decode(dg.data, allowMalformed: true));
        if (r == null) return;
        final ip = dg.address.address;
        if (!subnet.contains(ip)) return;
        final prev = responses[ip];
        responses[ip] = SsdpResponse(
          server: prev?.server ?? r.server,
          location: prev?.location ?? r.location,
          st: r.st,
          usn: r.usn,
        );
      });
      final msg = mSearchBytes();
      for (var i = 0; i < 3; i++) {
        sock.send(msg, InternetAddress(ssdpAddress), ssdpPort);
        await Future<void>.delayed(const Duration(milliseconds: 900));
      }
      await Future<void>.delayed(const Duration(milliseconds: 1500));
    } catch (_) {
      // Multicast unavailable.
    } finally {
      sock?.close();
    }

    final out = <String, _SsdpInfo>{};
    await forEachLimited(responses.entries, 8, (e) async {
      final info = _SsdpInfo()..server = e.value.server;
      final st = e.value.st;
      if (st != null && st != 'ssdp:all') info.services.add(st);
      final loc = e.value.location;
      if (loc != null) {
        final desc = await _describe(loc, subnet);
        if (desc != null) {
          if (desc.friendlyName != null) info.names.add(desc.friendlyName!);
          final model = [desc.manufacturer, desc.modelName].whereType<String>().join(' ');
          if (model.isNotEmpty) info.server = info.server == null ? model : '$model, ${info.server}';
          if (desc.deviceType != null) info.services.add(desc.deviceType!);
        }
      }
      out[e.key] = info;
    });
    return out;
  }

  Future<UpnpDescription?> _describe(String location, Subnet subnet) async {
    final uri = Uri.tryParse(location);
    // Only fetch from this network, never from an arbitrary host.
    if (uri == null || uri.scheme != 'http' || !subnet.contains(uri.host)) return null;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    try {
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 2));
      final res = await req.close().timeout(const Duration(seconds: 2));
      if (res.statusCode != 200) return null;
      final body = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 3));
      final d = parseUpnpDescription(body.length > 200000 ? body.substring(0, 200000) : body);
      return d.isEmpty ? null : d;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}

class _SsdpInfo {
  final names = <String>{};
  final services = <String>{};
  String? server;
}
