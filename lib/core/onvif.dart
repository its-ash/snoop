/// ONVIF WS-Discovery: the multicast probe cameras answer, and its parser.
library;

import 'dart:convert';

const wsDiscoveryAddress = '239.255.255.250';
const wsDiscoveryPort = 3702;

/// A WS-Discovery `Probe` for network video transmitters (IP cameras).
String buildOnvifProbe(String messageId) => '<?xml version="1.0" encoding="UTF-8"?>'
    '<e:Envelope xmlns:e="http://www.w3.org/2003/05/soap-envelope" '
    'xmlns:w="http://schemas.xmlsoap.org/ws/2004/08/addressing" '
    'xmlns:d="http://schemas.xmlsoap.org/ws/2005/04/discovery" '
    'xmlns:dn="http://www.onvif.org/ver10/network/wsdl">'
    '<e:Header><w:MessageID>uuid:$messageId</w:MessageID>'
    '<w:To e:mustUnderstand="true">urn:schemas-xmlsoap-org:ws:2005:04:discovery</w:To>'
    '<w:Action e:mustUnderstand="true">http://schemas.xmlsoap.org/ws/2005/04/discovery/Probe</w:Action>'
    '</e:Header><e:Body><d:Probe><d:Types>dn:NetworkVideoTransmitter</d:Types></d:Probe></e:Body></e:Envelope>';

List<int> onvifProbeBytes(String messageId) => utf8.encode(buildOnvifProbe(messageId));

/// What a camera says about itself in a `ProbeMatch`.
class OnvifMatch {
  const OnvifMatch({this.xaddrs = const [], this.scopes = const [], this.name, this.hardware});

  /// Service URLs, e.g. `http://192.168.1.50/onvif/device_service`.
  final List<String> xaddrs;
  final List<String> scopes;

  /// From the `onvif://www.onvif.org/name/...` scope.
  final String? name;

  /// From the `onvif://www.onvif.org/hardware/...` scope.
  final String? hardware;

  /// Host of the first service URL.
  String? get host {
    for (final x in xaddrs) {
      final h = Uri.tryParse(x)?.host;
      if (h != null && h.isNotEmpty) return h;
    }
    return null;
  }

  /// Name and hardware joined for display, or null.
  String? get label {
    final parts = [name, hardware].whereType<String>().toList();
    return parts.isEmpty ? null : parts.join(' ');
  }
}

String? _text(String xml, String tag) {
  final m = RegExp('<(?:[A-Za-z0-9_]+:)?$tag[^>]*>([^<]*)</', caseSensitive: false).firstMatch(xml);
  final v = m?.group(1)?.trim();
  return (v == null || v.isEmpty) ? null : v;
}

String? _scopeValue(List<String> scopes, String key) {
  final prefix = 'onvif://www.onvif.org/$key/';
  for (final s in scopes) {
    if (s.toLowerCase().startsWith(prefix)) {
      final raw = s.substring(prefix.length);
      try {
        return Uri.decodeComponent(raw).replaceAll('_', ' ');
      } catch (_) {
        return raw;
      }
    }
  }
  return null;
}

/// Parses a WS-Discovery `ProbeMatches` reply. Null when it is not one.
OnvifMatch? parseOnvifResponse(String xml) {
  if (!xml.contains('ProbeMatch')) return null;
  final xaddrs = (_text(xml, 'XAddrs') ?? '').split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
  final scopes = (_text(xml, 'Scopes') ?? '').split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
  return OnvifMatch(
    xaddrs: xaddrs,
    scopes: scopes,
    name: _scopeValue(scopes, 'name'),
    hardware: _scopeValue(scopes, 'hardware'),
  );
}
