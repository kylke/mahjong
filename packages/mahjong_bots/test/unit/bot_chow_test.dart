import 'package:mahjong_bots/heuristic_bot.dart';
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/view.dart';
import 'package:test/test.dart';

/// Claim-window view builder: the bot (east) is offered a discarded tile.
View _claimView({
  required List<Tile> concealed,
  required Tile discarded,
  required ClaimOptions claims,
}) {
  return View(
    seat: Seat.east,
    concealed: concealed,
    melds: [],
    flowers: [],
    discards: {},
    allMelds: {},
    wallRemaining: 50,
    currentTurn: Seat.south,
    lastDiscard: discarded,
    discarder: Seat.south,
    claims: claims,
    isClaimWindow: true,
  );
}

void main() {
  group('HeuristicBot — chow threshold', () {
    test('claims a chow that clearly improves the hand', () async {
      // Junk hand: everything is isolated or a loose honor; the offered
      // man3 completes man3-man4-man5 with two loose tiles.
      final bot = HeuristicBot(Seat.east, seed: 1);
      final view = _claimView(
        concealed: [
          Tile.man4,
          Tile.man5,
          Tile.sou1,
          Tile.sou5,
          Tile.sou9,
          Tile.pin2,
          Tile.pin8,
          Tile.south,
          Tile.west,
          Tile.north,
          Tile.zhong,
          Tile.fa,
          Tile.bai,
          Tile.sou3,
          Tile.east,
          Tile.east,
        ],
        discarded: Tile.man3,
        claims: const ClaimOptions(
          canChow: true,
          chowMelds: [
            [Tile.man3, Tile.man4, Tile.man5],
          ],
          canPung: false,
          canKong: false,
          canHu: false,
        ),
      );

      final action = await bot.requestAction(view);
      expect(action, isA<ClaimChow>());
      final chow = action as ClaimChow;
      expect(chow.tile, Tile.man3);
      expect(chow.meld, [Tile.man3, Tile.man4, Tile.man5]);
    });

    test('passes on a chow that would fragment a connected hand', () async {
      // The hand is already a set of connected runs (man1-man6, pin1-pin3,
      // sou1-sou3) plus keepers; breaking man1-man6 for the man3 chow is
      // not an improvement.
      final bot = HeuristicBot(Seat.east, seed: 1);
      final view = _claimView(
        concealed: [
          Tile.man1,
          Tile.man2,
          Tile.man3,
          Tile.man4,
          Tile.man5,
          Tile.man6,
          Tile.pin1,
          Tile.pin2,
          Tile.pin3,
          Tile.sou1,
          Tile.sou2,
          Tile.sou3,
          Tile.zhong,
          Tile.fa,
          Tile.bai,
          Tile.west,
        ],
        discarded: Tile.man3,
        claims: const ClaimOptions(
          canChow: true,
          chowMelds: [
            [Tile.man1, Tile.man2, Tile.man3],
            [Tile.man2, Tile.man3, Tile.man4],
            [Tile.man3, Tile.man4, Tile.man5],
          ],
          canPung: false,
          canKong: false,
          canHu: false,
        ),
      );

      expect(await bot.requestAction(view), const Pass());
    });

    test('deterministic across runs for the same view', () async {
      final view = _claimView(
        concealed: [
          Tile.man4,
          Tile.man5,
          Tile.sou1,
          Tile.sou5,
          Tile.sou9,
          Tile.pin2,
          Tile.pin8,
          Tile.south,
          Tile.west,
          Tile.north,
          Tile.zhong,
          Tile.fa,
          Tile.bai,
          Tile.sou3,
          Tile.east,
          Tile.east,
        ],
        discarded: Tile.man3,
        claims: const ClaimOptions(
          canChow: true,
          chowMelds: [
            [Tile.man3, Tile.man4, Tile.man5],
          ],
          canPung: false,
          canKong: false,
          canHu: false,
        ),
      );

      final a = await HeuristicBot(Seat.east, seed: 7).requestAction(view);
      final b = await HeuristicBot(Seat.east, seed: 12345).requestAction(view);
      expect(a, b);
    });
  });
}
