/// Finds small bright spots in a camera frame: infrared LEDs (which show as a
/// white or purple glow on many phone cameras in the dark) and the specular
/// glint of a camera lens under the torch.
///
/// Pure Dart on a luminance (Y) buffer, so it is unit tested without a camera.
library;

import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import 'verdict.dart';

/// Tuning for one kind of search.
class SpotParams {
  const SpotParams({
    required this.cell,
    required this.minPeak,
    required this.minContrast,
    required this.maxCells,
    this.maxSide = 5,
    this.maxSpots = 8,
  });

  /// Edge of a grid cell in pixels. The frame is reduced to a grid of cells.
  final int cell;

  /// Brightest pixel (0..255) a spot must reach.
  final int minPeak;

  /// How much brighter than its surroundings (0..255) the spot must be.
  final int minContrast;

  /// Largest area in cells. Bigger bright areas (windows, lamps) are ignored.
  final int maxCells;

  /// Longest side in cells.
  final int maxSide;
  final int maxSpots;

  /// IR LEDs in a dark room: small glowing dots.
  static const ir = SpotParams(cell: 6, minPeak: 200, minContrast: 70, maxCells: 12);

  /// Lens glint under the torch: very small, very bright, sharp.
  static const glint = SpotParams(cell: 4, minPeak: 245, minContrast: 110, maxCells: 6);
}

/// A bright spot. [x] and [y] are 0..1 in the frame's own orientation.
class Spot {
  const Spot({required this.x, required this.y, required this.size, required this.peak, required this.contrast});

  final double x;
  final double y;

  /// Longest side as a share of the frame's width.
  final double size;
  final int peak;
  final int contrast;
}

/// Finds spots in [luma] (one byte per pixel, rows [rowStride] bytes apart).
List<Spot> findSpots(Uint8List luma, int width, int height, int rowStride, SpotParams p) {
  final gw = width ~/ p.cell;
  final gh = height ~/ p.cell;
  if (gw < 3 || gh < 3 || luma.length < rowStride * (height - 1) + width) return const [];

  // 1. Reduce to the brightest pixel of each cell.
  final grid = Uint8List(gw * gh);
  final step = p.cell >= 4 ? 2 : 1;
  for (var gy = 0; gy < gh; gy++) {
    for (var gx = 0; gx < gw; gx++) {
      var m = 0;
      for (var y = gy * p.cell; y < (gy + 1) * p.cell; y += step) {
        final row = y * rowStride;
        for (var x = gx * p.cell; x < (gx + 1) * p.cell; x += step) {
          final v = luma[row + x];
          if (v > m) m = v;
        }
      }
      grid[gy * gw + gx] = m;
    }
  }

  // 2. Connected groups of hot cells.
  final seen = Uint8List(gw * gh);
  final spots = <Spot>[];
  for (var start = 0; start < grid.length; start++) {
    if (seen[start] != 0 || grid[start] < p.minPeak) continue;
    final queue = Queue<int>()..add(start);
    seen[start] = 1;
    final members = <int>[];
    var minX = gw, maxX = 0, minY = gh, maxY = 0, peak = 0;
    var tooBig = false;
    while (queue.isNotEmpty) {
      final i = queue.removeFirst();
      members.add(i);
      if (members.length > p.maxCells) tooBig = true;
      final cx = i % gw, cy = i ~/ gw;
      minX = math.min(minX, cx);
      maxX = math.max(maxX, cx);
      minY = math.min(minY, cy);
      maxY = math.max(maxY, cy);
      peak = math.max(peak, grid[i]);
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          final nx = cx + dx, ny = cy + dy;
          if (nx < 0 || ny < 0 || nx >= gw || ny >= gh) continue;
          final j = ny * gw + nx;
          if (seen[j] != 0 || grid[j] < p.minPeak) continue;
          seen[j] = 1;
          queue.add(j);
        }
      }
    }
    if (tooBig) continue;
    final w = maxX - minX + 1, h = maxY - minY + 1;
    if (w > p.maxSide || h > p.maxSide) continue;

    // 3. Contrast against the ring of cells around the group.
    final inGroup = members.toSet();
    var sum = 0, n = 0;
    for (var y = math.max(0, minY - 2); y <= math.min(gh - 1, maxY + 2); y++) {
      for (var x = math.max(0, minX - 2); x <= math.min(gw - 1, maxX + 2); x++) {
        final j = y * gw + x;
        if (inGroup.contains(j)) continue;
        sum += grid[j];
        n++;
      }
    }
    if (n == 0) continue;
    final contrast = peak - (sum / n).round();
    if (contrast < p.minContrast) continue;

    spots.add(Spot(
      x: (minX + maxX + 1) / 2 / gw,
      y: (minY + maxY + 1) / 2 / gh,
      size: math.max(w, h) / gw,
      peak: peak,
      contrast: contrast,
    ));
  }
  spots.sort((a, b) => b.contrast.compareTo(a.contrast));
  return spots.length > p.maxSpots ? spots.sublist(0, p.maxSpots) : spots;
}

/// Maps a point in the camera frame to the upright preview.
///
/// [sensorOrientation] is the clockwise rotation (0, 90, 180, 270) needed to
/// show the frame upright; [mirrored] is true for the front camera preview.
({double x, double y}) mapToPreview(double x, double y, {required int sensorOrientation, bool mirrored = false}) {
  late double px, py;
  switch (sensorOrientation % 360) {
    case 90:
      px = 1 - y;
      py = x;
    case 180:
      px = 1 - x;
      py = 1 - y;
    case 270:
      px = y;
      py = 1 - x;
    default:
      px = x;
      py = y;
  }
  if (mirrored) px = 1 - px;
  return (x: px, y: py);
}

/// A spot that has been seen in several frames in a row.
class TrackedSpot {
  TrackedSpot(this.spot) : hits = 1;

  Spot spot;
  int hits;
  int misses = 0;
}

/// Keeps only spots that persist across frames, so noise and single-frame
/// flashes do not flood the screen.
class SpotTracker {
  SpotTracker({this.minHits = 3, this.maxMisses = 2, this.radius = 0.05});

  final int minHits;
  final int maxMisses;

  /// How far (0..1 of the frame) a spot may move between frames and still be the same.
  final double radius;

  final List<TrackedSpot> _tracks = [];

  /// The most spots confirmed at the same time since the last [reset].
  int maxConfirmed = 0;

  List<Spot> get confirmed => [for (final t in _tracks) if (t.hits >= minHits && t.misses == 0) t.spot];

  void reset() {
    _tracks.clear();
    maxConfirmed = 0;
  }

  /// Feeds the spots of one frame. Returns the confirmed ones.
  List<Spot> update(List<Spot> spots) {
    final matched = <TrackedSpot>{};
    for (final s in spots) {
      TrackedSpot? best;
      var bestD = radius;
      for (final t in _tracks) {
        if (matched.contains(t)) continue;
        final d = math.sqrt(math.pow(t.spot.x - s.x, 2) + math.pow(t.spot.y - s.y, 2));
        if (d <= bestD) {
          bestD = d;
          best = t;
        }
      }
      if (best != null) {
        best
          ..spot = s
          ..hits += 1
          ..misses = 0;
        matched.add(best);
      } else {
        final t = TrackedSpot(s);
        _tracks.add(t);
        matched.add(t);
      }
    }
    for (final t in _tracks) {
      if (!matched.contains(t)) t.misses++;
    }
    _tracks.removeWhere((t) => t.misses > maxMisses);
    final c = confirmed;
    if (c.length > maxConfirmed) maxConfirmed = c.length;
    return c;
  }
}

/// Headline for a light-based scan ([what] e.g. `IR LED`), given the most
/// persistent spots seen and how long the user scanned.
ScanSummary summarizeLight({required int maxConfirmed, required int seconds, required String what}) {
  if (maxConfirmed > 0) {
    return ScanSummary(Verdict.review, '$maxConfirmed possible $what spot${maxConfirmed == 1 ? '' : 's'} to check');
  }
  if (seconds >= 20) return ScanSummary(Verdict.clear, 'Nothing flagged in $seconds s of scanning');
  return ScanSummary.none;
}
