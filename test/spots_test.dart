import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:snoop/core/spots.dart';
import 'package:snoop/core/verdict.dart';

/// A [w] x [h] frame (row stride [stride]) filled with [bg].
Uint8List frame(int w, int h, int bg, {int? stride}) => Uint8List((stride ?? w) * h)..fillRange(0, (stride ?? w) * h, bg);

void paint(Uint8List f, int stride, int x0, int y0, int w, int h, int v) {
  for (var y = y0; y < y0 + h; y++) {
    for (var x = x0; x < x0 + w; x++) {
      f[y * stride + x] = v;
    }
  }
}

void main() {
  group('findSpots', () {
    test('finds one small bright dot on a dark frame', () {
      final f = frame(240, 180, 10);
      paint(f, 240, 120, 90, 8, 8, 255);
      final s = findSpots(f, 240, 180, 240, SpotParams.ir);
      expect(s, hasLength(1));
      expect(s.first.x, closeTo(124 / 240, 0.05));
      expect(s.first.y, closeTo(94 / 180, 0.06));
      expect(s.first.peak, 255);
      expect(s.first.contrast, greaterThan(200));
    });

    test('an empty dark frame has none', () {
      expect(findSpots(frame(240, 180, 10), 240, 180, 240, SpotParams.ir), isEmpty);
    });

    test('a large bright area (window, lamp) is ignored', () {
      final f = frame(240, 180, 10);
      paint(f, 240, 40, 40, 100, 80, 255);
      expect(findSpots(f, 240, 180, 240, SpotParams.ir), isEmpty);
    });

    test('a dot on a bright background lacks contrast', () {
      final f = frame(240, 180, 230);
      paint(f, 240, 120, 90, 8, 8, 255);
      expect(findSpots(f, 240, 180, 240, SpotParams.ir), isEmpty);
    });

    test('finds several dots and orders by contrast', () {
      final f = frame(240, 180, 10);
      paint(f, 240, 30, 30, 8, 8, 215);
      paint(f, 240, 180, 120, 8, 8, 255);
      final s = findSpots(f, 240, 180, 240, SpotParams.ir);
      expect(s, hasLength(2));
      expect(s.first.contrast, greaterThan(s.last.contrast));
    });

    test('respects the row stride (padding bytes are ignored)', () {
      const stride = 256;
      final f = frame(240, 180, 10, stride: stride);
      // Padding columns are bright; they must not be read as a spot.
      for (var y = 0; y < 180; y++) {
        for (var x = 240; x < stride; x++) {
          f[y * stride + x] = 255;
        }
      }
      paint(f, stride, 60, 60, 8, 8, 255);
      final s = findSpots(f, 240, 180, stride, SpotParams.ir);
      expect(s, hasLength(1));
      expect(s.first.x, lessThan(0.5));
    });

    test('glint needs a sharper, brighter peak than ir', () {
      final f = frame(240, 180, 10);
      paint(f, 240, 100, 80, 4, 4, 230);
      expect(findSpots(f, 240, 180, 240, SpotParams.glint), isEmpty);
      paint(f, 240, 100, 80, 4, 4, 255);
      expect(findSpots(f, 240, 180, 240, SpotParams.glint), hasLength(1));
    });

    test('limits the number of spots', () {
      final f = frame(480, 360, 10);
      for (var i = 0; i < 12; i++) {
        paint(f, 480, 20 + i * 36, 100, 8, 8, 255);
      }
      expect(findSpots(f, 480, 360, 480, SpotParams.ir).length, SpotParams.ir.maxSpots);
    });

    test('too small a buffer returns nothing instead of throwing', () {
      expect(findSpots(Uint8List(10), 240, 180, 240, SpotParams.ir), isEmpty);
    });
  });

  group('mapToPreview', () {
    test('rotations of the top-left corner', () {
      ({double x, double y}) m(int r, {bool mirrored = false}) =>
          mapToPreview(0, 0, sensorOrientation: r, mirrored: mirrored);
      expect(m(0), (x: 0.0, y: 0.0));
      expect(m(90), (x: 1.0, y: 0.0));
      expect(m(180), (x: 1.0, y: 1.0));
      expect(m(270), (x: 0.0, y: 1.0));
      expect(m(90, mirrored: true), (x: 0.0, y: 0.0));
    });

    test('back camera at 90: frame right edge becomes the preview bottom', () {
      final p = mapToPreview(1, 0.5, sensorOrientation: 90);
      expect(p.x, closeTo(0.5, 1e-9));
      expect(p.y, closeTo(1, 1e-9));
    });
  });

  group('SpotTracker', () {
    const dot = Spot(x: 0.5, y: 0.5, size: 0.03, peak: 255, contrast: 200);

    test('confirms a spot only after it persists', () {
      final t = SpotTracker(minHits: 3);
      expect(t.update([dot]), isEmpty);
      expect(t.update([dot]), isEmpty);
      expect(t.update([dot]), hasLength(1));
      expect(t.maxConfirmed, 1);
    });

    test('follows a slowly moving spot', () {
      final t = SpotTracker(minHits: 3);
      for (var i = 0; i < 4; i++) {
        t.update([Spot(x: 0.5 + i * 0.01, y: 0.5, size: 0.03, peak: 255, contrast: 200)]);
      }
      expect(t.confirmed, hasLength(1));
    });

    test('a one-frame flash never confirms and tracks expire', () {
      final t = SpotTracker(minHits: 3, maxMisses: 1);
      t.update([dot]);
      t.update(const []);
      t.update(const []);
      t.update([dot]);
      t.update([dot]);
      expect(t.confirmed, isEmpty);
    });

    test('keeps the peak count and reset clears it', () {
      final t = SpotTracker(minHits: 1);
      t.update([dot, const Spot(x: 0.1, y: 0.1, size: 0.03, peak: 255, contrast: 200)]);
      expect(t.maxConfirmed, 2);
      t.update(const []);
      expect(t.maxConfirmed, 2);
      t.reset();
      expect(t.maxConfirmed, 0);
    });
  });

  test('summarizeLight', () {
    expect(summarizeLight(maxConfirmed: 2, seconds: 5, what: 'IR LED').verdict, Verdict.review);
    expect(summarizeLight(maxConfirmed: 0, seconds: 30, what: 'IR LED').verdict, Verdict.clear);
    expect(summarizeLight(maxConfirmed: 0, seconds: 5, what: 'IR LED').verdict, Verdict.notRun);
  });
}
