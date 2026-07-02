import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:test/test.dart';

void main() {
  group('Tile', () {
    test('equality is by identity', () {
      expect(Tile.man1, same(Tile.man1));
      expect(Tile.man1 == Tile.man1, isTrue);
      expect(Tile.man1 == Tile.man2, isFalse);
    });

    test('hashCode is stable and consistent with equality', () {
      expect(Tile.man5.hashCode, Tile.man5.hashCode);
      expect(Tile.man5.hashCode, Tile.byId(4).hashCode);
    });

    test('playTiles has 34 kinds', () {
      expect(Tile.playTiles.length, 34);
    });

    test('flowerTiles has 8 kinds', () {
      expect(Tile.flowerTiles.length, 8);
    });

    test('allKinds has 42 kinds', () {
      expect(Tile.allKinds.length, 42);
    });

    test('byId round-trips', () {
      for (var i = 0; i < Tile.allKinds.length; i++) {
        expect(Tile.byId(i).id, i);
      }
    });

    test('byId throws on out-of-range id', () {
      expect(() => Tile.byId(-1), throwsRangeError);
      expect(() => Tile.byId(42), throwsRangeError);
    });

    test('byShortName round-trips', () {
      expect(Tile.byShortName('m1'), Tile.man1);
      expect(Tile.byShortName('p9'), Tile.pin9);
      expect(Tile.byShortName('s5'), Tile.sou5);
      expect(Tile.byShortName('E'), Tile.east);
      expect(Tile.byShortName('中'), Tile.zhong);
      expect(Tile.byShortName('f春'), Tile.spring);
      expect(Tile.byShortName('s梅'), Tile.plum);
      expect(Tile.byShortName('s蘭'), Tile.orchid);
      expect(Tile.byShortName('s菊'), Tile.chrysanthemum);
      expect(Tile.byShortName('s竹'), Tile.bamboo);
    });

    test('byShortName throws on unknown name', () {
      expect(() => Tile.byShortName('xxx'), throwsArgumentError);
    });

    test('classification', () {
      expect(Tile.man1.isSuit, isTrue);
      expect(Tile.man1.isHonor, isFalse);
      expect(Tile.man1.isFlower, isFalse);

      expect(Tile.east.isSuit, isFalse);
      expect(Tile.east.isHonor, isTrue);
      expect(Tile.east.isWind, isTrue);
      expect(Tile.east.isDragon, isFalse);

      expect(Tile.zhong.isDragon, isTrue);
      expect(Tile.fa.isDragon, isTrue);
      expect(Tile.bai.isDragon, isTrue);

      expect(Tile.spring.isFlower, isTrue);
      expect(Tile.spring.isPlayTile, isFalse);
    });

    test('suit and number', () {
      for (final t in Tile.playTiles.where((t) => t.isSuit)) {
        expect(t.number, inInclusiveRange(1, 9));
      }
      expect(Tile.man1.suit, Suit.manzu);
      expect(Tile.man1.number, 1);
      expect(Tile.pin1.number, 1);
      expect(Tile.sou1.number, 1);
      expect(Tile.man9.number, 9);
      expect(Tile.pin5.suit, Suit.pinzu);
      expect(Tile.pin5.number, 5);
      expect(Tile.sou9.suit, Suit.souzu);
      expect(Tile.sou9.number, 9);
    });

    test('suit throws for honors/flowers', () {
      expect(() => Tile.east.suit, throwsStateError);
      expect(() => Tile.spring.suit, throwsStateError);
    });

    test('honor getter', () {
      expect(Tile.east.honor, Honor.east);
      expect(Tile.zhong.honor, Honor.zhong);
    });

    test('matchesSeat for wind tiles', () {
      expect(Tile.east.matchesSeat(Seat.east), isTrue);
      expect(Tile.east.matchesSeat(Seat.south), isFalse);
      expect(Tile.south.matchesSeat(Seat.south), isTrue);
    });

    test('flowerMatchesSeat: 春→east, 夏→south, 秋→west, 冬→north', () {
      expect(Tile.spring.flowerMatchesSeat(Seat.east), isTrue);
      expect(Tile.summer.flowerMatchesSeat(Seat.south), isTrue);
      expect(Tile.autumn.flowerMatchesSeat(Seat.west), isTrue);
      expect(Tile.winter.flowerMatchesSeat(Seat.north), isTrue);
      expect(Tile.spring.flowerMatchesSeat(Seat.south), isFalse);
    });

    test('flowerMatchesSeat: 梅→east, 蘭→south, 菊→west, 竹→north', () {
      expect(Tile.plum.flowerMatchesSeat(Seat.east), isTrue);
      expect(Tile.orchid.flowerMatchesSeat(Seat.south), isTrue);
      expect(Tile.chrysanthemum.flowerMatchesSeat(Seat.west), isTrue);
      expect(Tile.bamboo.flowerMatchesSeat(Seat.north), isTrue);
      expect(Tile.plum.flowerMatchesSeat(Seat.west), isFalse);
      expect(Tile.bamboo.flowerMatchesSeat(Seat.east), isFalse);
    });

    test('flowerMatchesSeat: suit/honor tiles return false', () {
      expect(Tile.man1.flowerMatchesSeat(Seat.east), isFalse);
      expect(Tile.east.flowerMatchesSeat(Seat.east), isFalse);
      expect(Tile.zhong.flowerMatchesSeat(Seat.east), isFalse);
    });

    test('compareTo orders by id', () {
      expect(Tile.man1.compareTo(Tile.man2), lessThan(0));
      expect(Tile.man9.compareTo(Tile.pin1), lessThan(0));
      expect(Tile.east.compareTo(Tile.man9), greaterThan(0));
    });

    test('toString returns short name', () {
      expect(Tile.man1.toString(), 'm1');
      expect(Tile.east.toString(), 'E');
      expect(Tile.zhong.toString(), '中');
    });
  });
}