import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mahjong_app/ui/river_layout.dart';

void main() {
  group('RiverLayout', () {
    test('no cell overlaps the center exclusion zones', () {
      const sizes = [(320.0, 200.0), (480.0, 260.0), (200.0, 150.0)];
      for (final (w, h) in sizes) {
        for (var hand = 1; hand < 5; hand++) {
          final cells = RiverLayout.compute(w, h, hand);
          final excluded = RiverLayout.exclusionRects(w, h);
          for (final cell in cells) {
            for (final zone in excluded) {
              expect(
                zone.overlaps(cell.rect),
                isFalse,
                reason: 'cell ${cell.rect} overlaps zone $zone',
              );
            }
          }
        }
      }
    });

    test('cells fill the area around the center tile', () {
      final cells = RiverLayout.compute(320, 200, 42);
      expect(cells.length, greaterThan(15));
      for (final cell in cells) {
        expect(cell.rect.left, greaterThanOrEqualTo(0));
        expect(cell.rect.top, greaterThanOrEqualTo(0));
        expect(cell.rect.right, lessThanOrEqualTo(320));
        expect(cell.rect.bottom, lessThanOrEqualTo(200));
      }
    });

    test('tilts stay within ±45°', () {
      for (var hand = 0; hand < 20; hand++) {
        for (final cell in RiverLayout.compute(320, 200, hand)) {
          expect(cell.rotation.abs(), lessThanOrEqualTo(math.pi / 4));
        }
      }
    });

    test('layout is deterministic within a hand, differs across hands', () {
      final a = RiverLayout.compute(320, 200, 7);
      final aAgain = RiverLayout.compute(320, 200, 7);
      expect(aAgain.length, a.length);
      for (var i = 0; i < a.length; i++) {
        expect(aAgain[i].rect, a[i].rect);
        expect(aAgain[i].rotation, a[i].rotation);
      }
      final b = RiverLayout.compute(320, 200, 8);
      var anyDifferent = a.length != b.length;
      for (var i = 0;
          i < math.min(a.length, b.length) && !anyDifferent;
          i++) {
        if (a[i].rect != b[i].rect || a[i].rotation != b[i].rotation) {
          anyDifferent = true;
        }
      }
      expect(anyDifferent, isTrue);
    });

    test('tiny center sections fall back to all cells (overlaps allowed)',
        () {
      final cells = RiverLayout.compute(80, 90, 1);
      expect(cells, isNotEmpty);
      final excluded = RiverLayout.exclusionRects(80, 90);
      var hasOverlap = false;
      for (final cell in cells) {
        expect(cell.rotation.abs(), lessThanOrEqualTo(math.pi / 4));
        if (excluded.any((e) => e.overlaps(cell.rect))) hasOverlap = true;
      }
      expect(hasOverlap, isTrue,
          reason: 'fallback should include overlapping cells');
    });
  });
}