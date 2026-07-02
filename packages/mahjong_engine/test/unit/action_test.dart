import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:test/test.dart';

void main() {
  group('Action', () {
    test('each action has a unique tag', () {
      final tags = <String>{
        const Draw().tag,
        Discard(Tile.man1).tag,
        ClaimChow(Tile.man1, [Tile.man1, Tile.man2, Tile.man3]).tag,
        ClaimPung(Tile.man1).tag,
        ClaimKong(Tile.man1).tag,
        DeclareKong(Tile.man1).tag,
        AddKong(Tile.man1).tag,
        const Hu().tag,
        const Pass().tag,
      };
      expect(tags, containsAll([
        'Draw', 'Discard', 'ClaimChow', 'ClaimPung', 'ClaimKong',
        'DeclareKong', 'AddKong', 'Hu', 'Pass',
      ]));
      expect(tags.length, 9);
    });

    test('Discard equality', () {
      expect(Discard(Tile.man1), Discard(Tile.man1));
      expect(Discard(Tile.man1) == Discard(Tile.man2), isFalse);
    });

    test('ClaimChow equality', () {
      final a = ClaimChow(Tile.man2, [Tile.man1, Tile.man2, Tile.man3]);
      final b = ClaimChow(Tile.man2, [Tile.man1, Tile.man2, Tile.man3]);
      expect(a, b);
      expect(a == ClaimChow(Tile.man3, [Tile.man1, Tile.man2, Tile.man3]), isFalse);
      expect(a == ClaimChow(Tile.man2, [Tile.man1, Tile.man2, Tile.man4]), isFalse);
      expect(a == ClaimChow(Tile.man2, [Tile.man1, Tile.man2]), isFalse);
    });

    test('tile-based action equality', () {
      expect(ClaimPung(Tile.man1), ClaimPung(Tile.man1));
      expect(ClaimPung(Tile.man1) == ClaimPung(Tile.man2), isFalse);
      expect(ClaimPung(Tile.man1) == ClaimKong(Tile.man1), isFalse);
      expect(ClaimKong(Tile.man1), ClaimKong(Tile.man1));
      expect(ClaimKong(Tile.man1) == ClaimKong(Tile.man2), isFalse);
      expect(DeclareKong(Tile.man1), DeclareKong(Tile.man1));
      expect(DeclareKong(Tile.man1) == DeclareKong(Tile.man2), isFalse);
      expect(AddKong(Tile.man1), AddKong(Tile.man1));
      expect(AddKong(Tile.man1) == AddKong(Tile.man2), isFalse);
    });

    test('tagless action equality', () {
      expect(const Draw(), const Draw());
      expect(const Hu(), const Hu());
      expect(const Pass(), const Pass());
      expect(const Draw() == const Hu(), isFalse);
      expect(const Hu() == const Pass(), isFalse);
    });

    test('toString includes tile', () {
      expect(const Draw().toString(), 'Draw');
      expect(Discard(Tile.man5).toString(), 'Discard(m5)');
      expect(ClaimChow(Tile.man2, [Tile.man1, Tile.man2, Tile.man3]).toString(),
          'ClaimChow(m2, [m1, m2, m3])');
      expect(ClaimPung(Tile.man1).toString(), 'ClaimPung(m1)');
      expect(ClaimKong(Tile.man1).toString(), 'ClaimKong(m1)');
      expect(DeclareKong(Tile.man1).toString(), 'DeclareKong(m1)');
      expect(AddKong(Tile.man1).toString(), 'AddKong(m1)');
      expect(const Hu().toString(), 'Hu');
      expect(const Pass().toString(), 'Pass');
    });
  });
}