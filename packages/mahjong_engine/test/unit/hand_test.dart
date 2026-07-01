import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:test/test.dart';

void main() {
  group('Meld', () {
    test('chow requires 3 consecutive same-suit tiles', () {
      expect(() => Meld.chow([Tile.man1, Tile.man2, Tile.pin3]), throwsArgumentError);
      expect(() => Meld.chow([Tile.man1, Tile.man2, Tile.man4]), throwsArgumentError);
      expect(() => Meld.chow([Tile.man1, Tile.man2]), throwsArgumentError);
      expect(Meld.chow([Tile.man1, Tile.man2, Tile.man3]).size, 3);
    });

    test('pung is 3 identical', () {
      final m = Meld.pung(Tile.man5);
      expect(m.size, 3);
      expect(m.kind, MeldKind.pung);
      expect(m.isTriplet, isTrue);
      expect(m.isKong, isFalse);
      expect(m.tripletTile, Tile.man5);
    });

    test('kong is 4 identical and counts as 4', () {
      final m = Meld.kong(Tile.zhong, KongVariant.concealed);
      expect(m.size, 4);
      expect(m.isKong, isTrue);
      expect(m.isTriplet, isTrue);
      expect(m.concealed, isTrue);
    });

    test('added kong is not concealed', () {
      final m = Meld.kong(Tile.zhong, KongVariant.added);
      expect(m.concealed, isFalse);
    });
  });

  group('Pair', () {
    test('equality', () {
      expect(Pair(Tile.man1), Pair(Tile.man1));
      expect(Pair(Tile.man1) == Pair(Tile.man2), isFalse);
    });
    test('size is 2', () {
      expect(Pair(Tile.man1).size, 2);
    });
  });

  group('Hand', () {
    test('starts empty', () {
      final h = Hand(Seat.east);
      expect(h.concealed, isEmpty);
      expect(h.melds, isEmpty);
      expect(h.flowers, isEmpty);
      expect(h.effectiveSize, 0);
      expect(h.kongCount, 0);
      expect(h.isConcealed, isTrue);
    });

    test('add/remove from concealed', () {
      final h = Hand(Seat.east);
      h.add(Tile.man1);
      h.add(Tile.man1);
      expect(h.countConcealed(Tile.man1), 2);
      h.remove(Tile.man1);
      expect(h.countConcealed(Tile.man1), 1);
      expect(() => h.remove(Tile.pin9), throwsStateError);
    });

    test('effectiveSize with melds and kong', () {
      final h = Hand(Seat.east, concealed: [
        Tile.man1, Tile.man1, Tile.man2, Tile.man3,
        Tile.pin4, Tile.pin5, Tile.pin6,
        Tile.sou7, Tile.sou8, Tile.sou9,
        Tile.east, Tile.east, // pair
      ], melds: [
        Meld.pung(Tile.zhong),
        Meld.kong(Tile.fa, KongVariant.concealed),
      ]);
      // concealed 12 + pung 3 + kong 4 = 19
      expect(h.effectiveSize, 19);
      expect(h.kongCount, 1);
    });

    test('isConcealed is true for concealed kong only', () {
      final h = Hand(Seat.east, melds: [
        Meld.kong(Tile.fa, KongVariant.concealed),
      ]);
      expect(h.isConcealed, isTrue);
    });

    test('isConcealed is false for chow/pung', () {
      final h = Hand(Seat.east, melds: [
        Meld.pung(Tile.zhong),
      ]);
      expect(h.isConcealed, isFalse);
    });

    test('addFlower rejects non-flower', () {
      final h = Hand(Seat.east);
      expect(() => h.addFlower(Tile.man1), throwsArgumentError);
      h.addFlower(Tile.spring);
      expect(h.flowers, [Tile.spring]);
    });

    test('removePung removes a melded pung', () {
      final h = Hand(Seat.east, melds: [
        Meld.pung(Tile.zhong),
        Meld.pung(Tile.man1),
      ]);
      final removed = h.removePung(Tile.man1);
      expect(removed.tripletTile, Tile.man1);
      expect(h.melds.length, 1);
    });

    test('removePung throws if not present', () {
      final h = Hand(Seat.east);
      expect(() => h.removePung(Tile.man1), throwsStateError);
    });

    test('copy produces an independent clone', () {
      final h = Hand(Seat.east, concealed: [Tile.man1]);
      final c = h.copy();
      c.add(Tile.man2);
      expect(h.concealed.length, 1);
      expect(c.concealed.length, 2);
    });
  });
}