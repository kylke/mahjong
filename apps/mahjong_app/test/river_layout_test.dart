import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mahjong_app/ui/river_layout.dart';

void main() {
  group('RiverLayout', () {
    test('cells tile the whole section — none are excluded', () {
      const sizes = [(320.0, 200.0), (480.0, 260.0), (200.0, 150.0)];
      for (final (w, h) in sizes) {
        for (var hand = 1; hand < 5; hand++) {
          final cells = RiverLayout.compute(w, h, hand);
          final cols =
              math.max(2, ((w - 8) / (RiverLayout.tileWidth + 6)).floor());
          final rows =
              math.max(2, ((h - 8) / (RiverLayout.tileHeight + 6)).floor());
          expect(cells.length, cols * rows,
              reason: 'every grid cell is handed out at ${w}x$h');
          for (final cell in cells) {
            expect(cell.rect.left, greaterThanOrEqualTo(0));
            expect(cell.rect.top, greaterThanOrEqualTo(0));
            expect(cell.rect.right, lessThanOrEqualTo(w));
            expect(cell.rect.bottom, lessThanOrEqualTo(h));
          }
        }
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
  });
}