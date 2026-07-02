import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_engine/wall.dart';
import 'package:test/test.dart';

void main() {
  group('Wall', () {
    test('starts with 128 live + 16 dead = 144 tiles', () {
      final w = Wall(Rng(1));
      expect(w.remaining, 128);
      expect(w.deadRemaining, 16);
      expect(w.totalRemaining, 144);
    });

    test('same seed → identical draw sequence', () {
      final a = Wall(Rng(42));
      final b = Wall(Rng(42));
      for (var i = 0; i < 128; i++) {
        expect(a.draw(), b.draw());
      }
    });

    test('different seeds → different draw sequence', () {
      final a = Wall(Rng(1));
      final b = Wall(Rng(2));
      var diff = 0;
      for (var i = 0; i < 128; i++) {
        if (a.draw() != b.draw()) diff++;
      }
      expect(diff, greaterThan(0));
    });

    test('draw decrements live wall', () {
      final w = Wall(Rng(7));
      w.draw();
      expect(w.remaining, 127);
    });

    test('drawDead decrements dead wall', () {
      final w = Wall(Rng(7));
      w.drawDead();
      expect(w.deadRemaining, 15);
    });

    test('draw exhausts live wall after 128 draws', () {
      final w = Wall(Rng(7));
      for (var i = 0; i < 128; i++) {
        w.draw();
      }
      expect(w.remaining, 0);
      expect(w.isExhausted, isTrue);
      expect(() => w.draw(), throwsStateError);
    });

    test('drawDead keeps at least 1 tile', () {
      final w = Wall(Rng(7));
      for (var i = 0; i < 15; i++) {
        w.drawDead();
      }
      expect(w.deadRemaining, 1);
      expect(() => w.drawDead(), throwsStateError);
    });

    test('wall contains exactly 4 of each play tile + 8 flowers', () {
      final w = Wall(Rng(99));
      final all = <Tile>[];
      while (w.remaining > 0) {
        all.add(w.draw());
      }
      while (w.deadRemaining > 1) {
        all.add(w.drawDead());
      }
      // The last dead tile is reserved and never drawn.
      expect(w.deadRemaining, 1);
      final counts = <Tile, int>{};
      for (final t in all) {
        counts[t] = (counts[t] ?? 0) + 1;
      }
      for (final kind in Tile.playTiles) {
        expect(counts[kind], anyOf(equals(4), equals(3)),
            reason: 'Tile $kind should have 3 or 4 copies (one may be the reserved dead tile)');
      }
      for (final kind in Tile.flowerTiles) {
        expect(counts[kind], anyOf(equals(1), equals(0)),
            reason: 'Flower $kind may be the reserved dead tile');
      }
      // Guard against silent changes to the tile kind definitions.
      expect(Tile.playTiles.length, 34);
      expect(Tile.flowerTiles.length, 8);
      // Total drawn = 143 (144 minus the reserved last dead tile).
      expect(all.length, 143);
    });
  });

  group('Rng', () {
    test('same seed → same sequence', () {
      final a = Rng(123);
      final b = Rng(123);
      for (var i = 0; i < 100; i++) {
        expect(a.nextInt(1000), b.nextInt(1000));
      }
    });

    test('nextInt respects bound', () {
      final r = Rng(1);
      for (var i = 0; i < 100; i++) {
        final v = r.nextInt(10);
        expect(v, greaterThanOrEqualTo(0));
        expect(v, lessThan(10));
      }
    });
  });
}