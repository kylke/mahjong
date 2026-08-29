import 'dart:math';

import 'package:mahjong_bots/heuristic_bot.dart';
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/view.dart';
import 'package:test/test.dart';

void main() {
  group('HeuristicBot — random think delay', () {
    test('randomBetween draws within [min, max]', () {
      final rng = Random(7);
      const min = Duration(milliseconds: 100);
      const max = Duration(seconds: 1);
      final draws = [
        for (var i = 0; i < 1000; i++)
          HeuristicBot.randomBetween(min, max, rng),
      ];
      for (final d in draws) {
        expect(d, greaterThanOrEqualTo(min));
        expect(d, lessThanOrEqualTo(max));
      }
      // 1000 draws over a 901-cell grid must hit many distinct values.
      expect(draws.toSet().length, greaterThan(100));
    });

    test('randomBetween with max <= min returns the fixed minimum', () {
      final rng = Random(3);
      const min = Duration(milliseconds: 500);
      expect(HeuristicBot.randomBetween(min, min, rng), min);
      expect(
        HeuristicBot.randomBetween(min, min - const Duration(seconds: 1), rng),
        min,
      );
    });

    test('random delay never perturbs the chosen action', () async {
      final view = View(
        seat: Seat.east,
        concealed: [Tile.man1, Tile.man5, Tile.man9, Tile.pin2, Tile.sou8],
        melds: [],
        flowers: [],
        discards: {},
        allMelds: {},
        wallRemaining: 60,
        currentTurn: Seat.east,
        isMyTurn: true,
      );

      final plain = await HeuristicBot(Seat.east, seed: 42).requestAction(view);
      final paced = await HeuristicBot(
        Seat.east,
        seed: 42,
        delay: const Duration(milliseconds: 50),
        maxDelay: const Duration(milliseconds: 500),
        delayRng: Random(9),
      ).requestAction(view);

      expect(paced, plain);
      expect(paced, isA<Discard>());
    });
  });
}
