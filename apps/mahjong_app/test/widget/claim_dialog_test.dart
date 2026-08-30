import 'package:flutter/material.dart' hide Action, View;
import 'package:flutter_test/flutter_test.dart';
import 'package:mahjong_engine/action.dart' as engine;
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';

import 'package:mahjong_app/ui/claim_dialog.dart';
import 'package:mahjong_app/ui/tile_image.dart';

/// Finds every rendered [TileImage] for [tile].
Finder tileImage(Tile tile) =>
    find.byWidgetPredicate((w) => w is TileImage && w.tile == tile);

void main() {
  group('ClaimDialog', () {
    late ClaimOptions claims;

    setUp(() {
      claims = const ClaimOptions(
        canChow: true,
        chowMelds: [
          [Tile.pin4, Tile.pin5, Tile.pin6],
          [Tile.pin5, Tile.pin6, Tile.pin7],
        ],
        canPung: true,
        canKong: true,
        canHu: false,
      );
    });

    testWidgets('title reads "<discarder> discarded" first, tile image second',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: ClaimDialog(
          claims: claims,
          tile: Tile.pin5,
          discarder: Seat.north,
        ),
      ));

      expect(find.text('north discarded'), findsOneWidget);
      expect(find.byKey(const ValueKey('claim-discard-p5')), findsOneWidget);

      // Order regression: the text precedes the tile inside the title row.
      final rows = tester
          .widgetList<Row>(find.descendant(
              of: find.byType(AlertDialog), matching: find.byType(Row)))
          .toList();
      final titleRow = rows.firstWhere((r) =>
          r.children.length == 3 &&
          r.children.first is Expanded &&
          r.children.last is TileImage);
      expect((titleRow.children.first as Expanded).child, isA<Text>());
      expect(((titleRow.children.first as Expanded).child as Text).data,
          'north discarded');
      expect((titleRow.children.last as TileImage).tile, Tile.pin5);
    });

    testWidgets('claim rows carry no letter prefixes', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: ClaimDialog(
          claims: claims,
          tile: Tile.pin5,
          discarder: Seat.north,
        ),
      ));

      expect(find.text('P'), findsNothing);
      expect(find.text('K'), findsNothing);
      expect(find.text('C0'), findsNothing);
      expect(find.text('C1'), findsNothing);
      expect(find.text('Pung (碰)'), findsOneWidget);
      expect(find.text('Kong (槓)'), findsOneWidget);
      expect(find.text('Chow (吃)'), findsNWidgets(2));
      // The two chow options show their three meld tiles each.
      expect(tileImage(Tile.pin4), findsOneWidget);
      expect(tileImage(Tile.pin7), findsOneWidget);
      expect(tileImage(Tile.pin5), findsNWidgets(3),
          reason: 'title + both chow melds render pin5');
    });

    testWidgets('tapping a row pops the corresponding action', (tester) async {
      engine.Action? popped;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              popped = await showDialog<engine.Action>(
                context: context,
                builder: (_) => ClaimDialog(
                  claims: claims,
                  tile: Tile.pin5,
                  discarder: Seat.north,
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ));

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pung (碰)'));
      await tester.pumpAndSettle();

      expect(popped, isA<engine.ClaimPung>());
      expect((popped as engine.ClaimPung).tile, Tile.pin5);

      // Re-open and take the first chow option (closure-capture regression
      // for the index-free loop).
      popped = null;
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chow (吃)').first);
      await tester.pumpAndSettle();

      expect(popped, isA<engine.ClaimChow>());
      expect((popped! as engine.ClaimChow).tile, Tile.pin5);
      expect((popped! as engine.ClaimChow).meld,
          [Tile.pin4, Tile.pin5, Tile.pin6]);
    });
  });
}
