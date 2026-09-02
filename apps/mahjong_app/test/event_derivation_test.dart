import 'package:flutter_test/flutter_test.dart';
import 'package:mahjong_app/game_controller.dart';
import 'package:mahjong_app/ui/opponent_zones.dart';
import 'package:mahjong_app/ui/table_river_widget.dart';
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/events.dart';

void main() {
  group('riverTilesFromEvents', () {
    test('empty events produce an empty river', () {
      expect(riverTilesFromEvents(const []), isEmpty);
    });

    test('discards add tiles in order with their discarder', () {
      final river = riverTilesFromEvents([
        Discarded(Seat.east, Tile.man1),
        Discarded(Seat.south, Tile.pin5),
      ]);
      expect(river.length, 2);
      expect(river[0].tile, Tile.man1);
      expect(river[0].discarder, Seat.east);
      expect(river[1].tile, Tile.pin5);
      expect(river[1].discarder, Seat.south);
    });

    test('a claim picks the discarded tile off the river', () {
      final river = riverTilesFromEvents([
        Discarded(Seat.east, Tile.man1),
        ClaimMade(Seat.south, ClaimPung(Tile.man1)),
        Discarded(Seat.south, Tile.pin5),
      ]);
      expect(river.length, 1);
      expect(river.last.tile, Tile.pin5);
      expect(river.last.discarder, Seat.south);
    });

    test('a deal-in hu removes the winning tile; a self-draw hu does not',
        () {
      final afterDealIn = riverTilesFromEvents([
        Discarded(Seat.east, Tile.fa),
        HuDeclared(Seat.south, WinType.dealIn, Seat.east),
      ]);
      expect(afterDealIn, isEmpty);

      final afterSelfDraw = riverTilesFromEvents([
        Discarded(Seat.east, Tile.fa),
        HuDeclared(Seat.east, WinType.selfDraw, null),
      ]);
      expect(afterSelfDraw.length, 1);
      expect(afterSelfDraw.last.tile, Tile.fa);
    });
  });

  group('extractDealer', () {
    test('returns the dealer seat from the latest HandStarted event', () {
      final state = GameState(
        pendingView: null,
        events: [HandStarted(Seat.east, 0), HandStarted(Seat.west, 1)],
        phase: GamePhase.waiting,
      );
      expect(extractDealer(state), Seat.west);
    });

    test('defaults to east when no HandStarted event exists', () {
      final state = GameState(
        pendingView: null,
        events: const [TurnStarted(Seat.south)],
        phase: GamePhase.waiting,
      );
      expect(extractDealer(state), Seat.east);
    });
  });
}
