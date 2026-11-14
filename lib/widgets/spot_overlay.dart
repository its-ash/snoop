import 'package:flutter/material.dart';

import '../core/spots.dart';

/// Rings around bright spots on top of the camera preview. [Spot.x] and
/// [Spot.y] are already in preview coordinates (0..1).
class SpotOverlay extends StatelessWidget {
  const SpotOverlay({super.key, required this.spots, required this.color});

  final List<Spot> spots;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        painter: _SpotPainter(spots, color),
        size: Size.infinite,
      ),
    );
  }
}

class _SpotPainter extends CustomPainter {
  _SpotPainter(this.spots, this.color);

  final List<Spot> spots;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final ring = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    for (final s in spots) {
      final c = Offset(s.x * size.width, s.y * size.height);
      final r = (s.size * size.width * 1.2).clamp(0.0, 80.0) + 16;
      canvas.drawCircle(c, r, ring);
    }
  }

  @override
  bool shouldRepaint(_SpotPainter old) => old.spots != spots || old.color != color;
}
