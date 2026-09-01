import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mahjong_engine/tiles.dart';

import 'package:mahjong_app/ui/tile_image.dart';

void main() {
  group('tileAssetName', () {
    test('maps every tile kind to a unique non-empty ASCII asset name', () {
      final names = Tile.allKinds.map(tileAssetName).toList();
      expect(names, hasLength(Tile.allKinds.length));
      for (final name in names) {
        expect(name, isNotEmpty);
        expect(RegExp(r'^[A-Za-z0-9]+$').hasMatch(name), isTrue,
            reason: 'asset name must be ASCII: $name');
      }
      expect(names.toSet(), hasLength(names.length));
    });

    test('spot-checks the mapping', () {
      expect(tileAssetName(Tile.man1), 'm1');
      expect(tileAssetName(Tile.man9), 'm9');
      expect(tileAssetName(Tile.pin5), 'p5');
      expect(tileAssetName(Tile.sou1), 's1');
      expect(tileAssetName(Tile.east), 'E');
      expect(tileAssetName(Tile.north), 'N');
      expect(tileAssetName(Tile.zhong), 'zhong');
      expect(tileAssetName(Tile.fa), 'fa');
      expect(tileAssetName(Tile.bai), 'bai');
      expect(tileAssetName(Tile.spring), 'spring');
      expect(tileAssetName(Tile.plum), 'plum');
      expect(tileAssetName(Tile.bamboo), 'bamboo');
      expect(tileAssetName(Tile.chrysanthemum), 'chrysanthemum');
    });

    test('asset paths point into assets/tiles/', () {
      expect(tileAssetPath(Tile.man1), 'assets/tiles/m1.png');
      expect(tileAssetPath(Tile.zhong), 'assets/tiles/zhong.png');
    });
  });

  group('TileImage', () {
    testWidgets('renders the artwork image with a semantics label',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(child: TileImage(tile: Tile.man1, width: 46)),
          ),
        ),
      );

      expect(find.byType(Image), findsOneWidget);
      expect(find.bySemanticsLabel('一萬'), findsOneWidget);
    });

    testWidgets('accepts an explicit context-unique key', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TileImage(
              key: const ValueKey('center-m1'),
              tile: Tile.man1,
              width: 60,
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('center-m1')), findsOneWidget);
      expect(find.byKey(const ValueKey('tile-m1')), findsNothing,
          reason: 'no default key — identical tile kinds may repeat as '
              'siblings');
    });

    testWidgets('drawn hand tile carries the tile-drawn marker key',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: HandTile(
                tile: Tile.man2,
                isDrawn: true,
                onTap: () {},
              ),
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('tile-drawn-m2')), findsOneWidget);
      expect(
          find.byWidgetPredicate((w) => w is TileImage && w.tile == Tile.man2),
          findsOneWidget);
    });

    testWidgets('selected hand tile draws the secondary border',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: HandTile(
                tile: Tile.man1,
                isSelected: true,
                onTap: () {},
              ),
            ),
          ),
        ),
      );

      final scheme =
          Theme.of(tester.element(find.byType(HandTile))).colorScheme;
      expect(
        find.byWidgetPredicate((w) {
          if (w is! Container) return false;
          // The border is painted via foregroundDecoration so selection
          // never changes the tile's layout size.
          final d = w.foregroundDecoration;
          return d is BoxDecoration &&
              d.border?.top.color == scheme.secondary &&
              d.border?.top.width == 2;
        }),
        findsOneWidget,
      );
    });
  });
}
