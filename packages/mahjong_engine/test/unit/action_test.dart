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
    });

    test('toString includes tile', () {
      expect(Discard(Tile.man5).toString(), 'Discard(m5)');
      expect(const Hu().toString(), 'Hu');
    });
  });
}