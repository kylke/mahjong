import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:test/test.dart';

bool _eq(List<Tile> a, List<Tile> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

void main() {
  group('claimsFor — pung', () {
    test('can pung when holding 2 of the discarded tile', () {
      final h = Hand(Seat.east, concealed: [Tile.man1, Tile.man1, Tile.sou5]);
      final o = claimsFor(h, Tile.man1, Seat.south);
      expect(o.canPung, isTrue);
      expect(o.canKong, isFalse);
    });

    test('can kong when holding 3 of the discarded tile', () {
      final h = Hand(Seat.east, concealed: [Tile.man1, Tile.man1, Tile.man1]);
      final o = claimsFor(h, Tile.man1, Seat.south);
      expect(o.canPung, isTrue);
      expect(o.canKong, isTrue);
    });

    test('cannot pung with only 1 held', () {
      final h = Hand(Seat.east, concealed: [Tile.man1]);
      final o = claimsFor(h, Tile.man1, Seat.south);
      expect(o.canPung, isFalse);
    });
  });

  group('claimsFor — chow', () {
    test('can chow from previous player only', () {
      // East's previous is North.
      final h = Hand(Seat.east, concealed: [Tile.man1, Tile.man2]);
      final fromPrev = claimsFor(h, Tile.man3, Seat.north);
      expect(fromPrev.canChow, isTrue);

      final fromOther = claimsFor(h, Tile.man3, Seat.south);
      expect(fromOther.canChow, isFalse);
    });

    test('chow candidates respect suit boundaries', () {
      // Holding man8, man9; discard man7 → can chow 7-8-9.
      final h = Hand(Seat.south, concealed: [Tile.man8, Tile.man9]);
      final o = claimsFor(h, Tile.man7, Seat.east); // east is south's previous
      expect(o.canChow, isTrue);
      expect(o.chowMelds.length, 1);
      expect(_eq(o.chowMelds.first, [Tile.man7, Tile.man8, Tile.man9]), isTrue);
    });

    test('chow can produce multiple candidates', () {
      // Holding man2, man3, man4, man5; discard man3 → can form 1-2-3, 2-3-4, 3-4-5.
      // Wait: discard is man3, we need melds containing man3.
      // Held: man2, man4, man5 → candidates: 1-2-3 (need 1, no), 2-3-4 (yes), 3-4-5 (yes).
      final h = Hand(Seat.south, concealed: [Tile.man2, Tile.man4, Tile.man5]);
      final o = claimsFor(h, Tile.man3, Seat.east);
      expect(o.canChow, isTrue);
      expect(o.chowMelds.length, 2);
      expect(o.chowMelds.any((m) => _eq(m, [Tile.man2, Tile.man3, Tile.man4])), isTrue);
      expect(o.chowMelds.any((m) => _eq(m, [Tile.man3, Tile.man4, Tile.man5])), isTrue);
    });

    test('cannot chow on honor tile', () {
      final h = Hand(Seat.east, concealed: [Tile.east, Tile.south]);
      final o = claimsFor(h, Tile.west, Seat.north);
      expect(o.canChow, isFalse);
    });

    test('cannot chow at boundary (man9 + man8, discard man7 → ok; discard man9 + man8 need man7/10)', () {
      // man9 discarded, holding man7, man8 → chow 7-8-9 valid.
      final h = Hand(Seat.east, concealed: [Tile.man7, Tile.man8]);
      final o = claimsFor(h, Tile.man9, Seat.north);
      expect(o.canChow, isTrue);
      // man1 discarded, holding man2, man3 → chow 1-2-3 valid.
      final h2 = Hand(Seat.east, concealed: [Tile.man2, Tile.man3]);
      final o2 = claimsFor(h2, Tile.man1, Seat.north);
      expect(o2.canChow, isTrue);
      // man1 discarded, holding man3, man4 → need man2 for 1-2-3 or 0-1-2 (invalid).
      final h3 = Hand(Seat.east, concealed: [Tile.man3, Tile.man4]);
      final o3 = claimsFor(h3, Tile.man1, Seat.north);
      expect(o3.canChow, isFalse);
    });
  });

  group('claimsFor — canHu', () {
    const detector = HuDetector();

    test('canHu true when discard completes a winning hand', () {
      // Hand is 16 tiles, one away from winning. Discard is the missing tile.
      final h = Hand(Seat.east, concealed: [
        Tile.man1, Tile.man2, Tile.man3,
        Tile.man4, Tile.man5, Tile.man6,
        Tile.pin1, Tile.pin2, Tile.pin3,
        Tile.sou1, Tile.sou2, Tile.sou3,
        Tile.zhong, Tile.zhong, Tile.zhong,
        Tile.fa, // 16 tiles, waiting for 發
      ]);
      final o = claimsFor(h, Tile.fa, Seat.south, huDetector: detector);
      expect(o.canHu, isTrue);
    });

    test('canHu false when discard does not complete a win', () {
      final h = Hand(Seat.east, concealed: [
        Tile.man1, Tile.man2, Tile.man3,
        Tile.man4, Tile.man5, Tile.man6,
        Tile.pin1, Tile.pin2, Tile.pin3,
        Tile.sou1, Tile.sou2, Tile.sou3,
        Tile.zhong, Tile.zhong, Tile.zhong,
        Tile.fa,
      ]);
      final o = claimsFor(h, Tile.man9, Seat.south, huDetector: detector);
      expect(o.canHu, isFalse);
    });

    test('canHu false when no huDetector provided', () {
      final h = Hand(Seat.east, concealed: [
        Tile.man1, Tile.man2, Tile.man3,
        Tile.man4, Tile.man5, Tile.man6,
        Tile.pin1, Tile.pin2, Tile.pin3,
        Tile.sou1, Tile.sou2, Tile.sou3,
        Tile.zhong, Tile.zhong, Tile.zhong,
        Tile.fa,
      ]);
      final o = claimsFor(h, Tile.fa, Seat.south);
      expect(o.canHu, isFalse);
    });
  });

  group('claimsFor — flower', () {
    test('no claims on a flower discard', () {
      final h = Hand(Seat.east, concealed: [Tile.man1, Tile.man1]);
      final o = claimsFor(h, Tile.spring, Seat.south);
      expect(o.canAny, isFalse);
    });
  });

  group('claimsFor — kong from discard', () {
    test('can kong when holding 3 of the discarded tile', () {
      final h = Hand(Seat.east, concealed: [Tile.man1, Tile.man1, Tile.man1]);
      final o = claimsFor(h, Tile.man1, Seat.south);
      expect(o.canKong, isTrue);
      expect(o.canPung, isTrue); // 3 held also means pung is available
    });

    test('cannot kong with only 2 held', () {
      final h = Hand(Seat.east, concealed: [Tile.man1, Tile.man1]);
      final o = claimsFor(h, Tile.man1, Seat.south);
      expect(o.canKong, isFalse);
      expect(o.canPung, isTrue);
    });
  });

  group('canDeclareKong', () {
    test('true when holding all 4', () {
      final h = Hand(Seat.east, concealed: [Tile.zhong, Tile.zhong, Tile.zhong, Tile.zhong]);
      expect(canDeclareKong(h, Tile.zhong), isTrue);
    });
    test('false when holding 3', () {
      final h = Hand(Seat.east, concealed: [Tile.zhong, Tile.zhong, Tile.zhong]);
      expect(canDeclareKong(h, Tile.zhong), isFalse);
    });
  });

  group('canAddKong', () {
    test('true when melded pung exists and the 4th is in hand', () {
      final h = Hand(Seat.east,
          concealed: [Tile.zhong],
          melds: [Meld.pung(Tile.zhong)]);
      expect(canAddKong(h, Tile.zhong), isTrue);
    });
    test('false when no melded pung', () {
      final h = Hand(Seat.east, concealed: [Tile.zhong, Tile.zhong, Tile.zhong, Tile.zhong]);
      expect(canAddKong(h, Tile.zhong), isFalse);
    });
    test('false when pung exists but 4th not in concealed', () {
      final h = Hand(Seat.east,
          concealed: [Tile.man1],
          melds: [Meld.pung(Tile.zhong)]);
      expect(canAddKong(h, Tile.zhong), isFalse);
    });
  });
}