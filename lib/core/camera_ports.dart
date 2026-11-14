/// TCP ports that IP cameras, DVRs and NVRs commonly answer on.
library;

class CameraPort {
  const CameraPort(this.port, this.label, this.weight);

  final int port;

  /// Short human name, e.g. `RTSP video stream`.
  final String label;

  /// How strongly an open port suggests a camera (0..100). Plain web ports
  /// are weak because routers, printers and TVs use them too.
  final int weight;
}

const cameraPorts = <CameraPort>[
  CameraPort(554, 'RTSP video stream', 55),
  CameraPort(8554, 'RTSP video stream (alternate)', 55),
  CameraPort(80, 'Web interface', 5),
  CameraPort(8080, 'Web interface (alternate)', 5),
  CameraPort(8000, 'Web / SDK port (Hikvision style)', 10),
  CameraPort(37777, 'Dahua / Amcrest control port', 60),
  CameraPort(34567, 'XMEye / Sofia DVR port', 60),
  CameraPort(8899, 'ONVIF (cheap IP cameras)', 25),
  CameraPort(1935, 'RTMP video stream', 30),
];

/// Just the port numbers, in probe order.
final List<int> probePorts = [for (final p in cameraPorts) p.port];

CameraPort? portInfo(int port) {
  for (final p in cameraPorts) {
    if (p.port == port) return p;
  }
  return null;
}

/// Ports on which an HTTP page is worth fetching for camera hints.
const httpPorts = <int>[80, 8080, 8000];

/// Ports on which an RTSP `OPTIONS` request is sent.
const rtspPorts = <int>[554, 8554];
