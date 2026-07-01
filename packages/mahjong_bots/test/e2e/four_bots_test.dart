import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_bots/heuristic_bot.dart';
import 'package:mahjong_session/game_session.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:test/test.dart';

void main() {
  group('HeuristicBot — four bots e2e', () {
    test('hand terminates and produces a valid result', () async {
      final players = [
        HeuristicBot(Seat.east, seed: 1),
        HeuristicBot(Seat.south, seed: 2),
        HeuristicBot(Seat.west, seed: 3),
        HeuristicBot(Seat.north, seed: 4),
      ];

      final session = GameSession(
        players: players,
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 1000,
      );

      final result = await session.runHand();

      // Hand must terminate with a valid outcome.
      expect(result.winType, anyOf(
        equals(WinType.selfDraw),
        equals(WinType.dealIn),
        equals(WinType.draw),
      ));
    });

    test('determinism: same seeds produce identical HandResult', () async {
      Future<HandResult> runGame() async {
        final players = [
          HeuristicBot(Seat.east, seed: 1),
          HeuristicBot(Seat.south, seed: 2),
          HeuristicBot(Seat.west, seed: 3),
          HeuristicBot(Seat.north, seed: 4),
        ];
        final session = GameSession(
          players: players,
          dealerSeat: Seat.east,
          lianZhuangTai: 0,
          seed: 1000,
        );
        return session.runHand();
      }

      final result1 = await runGame();
      final result2 = await runGame();

      expect(result2, result1, reason: 'Same seeds must produce identical results');
    });

    test('payments sum to zero when someone wins', () async {
      final players = [
        HeuristicBot(Seat.east, seed: 1),
        HeuristicBot(Seat.south, seed: 2),
        HeuristicBot(Seat.west, seed: 3),
        HeuristicBot(Seat.north, seed: 4),
      ];

      final session = GameSession(
        players: players,
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 1000,
      );

      final result = await session.runHand();

      if (result.winner != null && result.scoreResult != null) {
        final sum = result.scoreResult!.payments.values.fold(0, (s, v) => s + v);
        expect(sum, 0, reason: 'Payments must sum to zero');
      }
    });

    test('winner tai ≤ 10', () async {
      final players = [
        HeuristicBot(Seat.east, seed: 1),
        HeuristicBot(Seat.south, seed: 2),
        HeuristicBot(Seat.west, seed: 3),
        HeuristicBot(Seat.north, seed: 4),
      ];

      final session = GameSession(
        players: players,
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 1000,
      );

      final result = await session.runHand();

      if (result.scoreResult != null) {
        expect(result.scoreResult!.totalTai, lessThanOrEqualTo(10),
            reason: 'Tai must be capped at 10');
      }
    });

    test('different seeds produce potentially different results', () async {
      // Two games with different wall seeds. They might produce the same
      // result by coincidence, but with different wall deals the bot
      // decisions should diverge. We just verify no crash.
      final players1 = [
        HeuristicBot(Seat.east, seed: 1),
        HeuristicBot(Seat.south, seed: 2),
        HeuristicBot(Seat.west, seed: 3),
        HeuristicBot(Seat.north, seed: 4),
      ];
      final session1 = GameSession(
        players: players1, dealerSeat: Seat.east, lianZhuangTai: 0, seed: 500);
      final result1 = await session1.runHand();

      final players2 = [
        HeuristicBot(Seat.east, seed: 10),
        HeuristicBot(Seat.south, seed: 20),
        HeuristicBot(Seat.west, seed: 30),
        HeuristicBot(Seat.north, seed: 40),
      ];
      final session2 = GameSession(
        players: players2, dealerSeat: Seat.east, lianZhuangTai: 0, seed: 999);
      final result2 = await session2.runHand();

      // Both must produce valid outcomes.
      expect(result1.winType, anyOf(
        equals(WinType.selfDraw), equals(WinType.dealIn), equals(WinType.draw)));
      expect(result2.winType, anyOf(
        equals(WinType.selfDraw), equals(WinType.dealIn), equals(WinType.draw)));
    });

    test('bot with high seed completes without errors (stress)', () async {
      // Run a few games to catch edge cases.
      for (var seed = 1; seed <= 5; seed++) {
        final players = [
          HeuristicBot(Seat.east, seed: seed),
          HeuristicBot(Seat.south, seed: seed + 10),
          HeuristicBot(Seat.west, seed: seed + 20),
          HeuristicBot(Seat.north, seed: seed + 30),
        ];
        final session = GameSession(
          players: players, dealerSeat: Seat.east, lianZhuangTai: 0,
          seed: seed * 100);
        final result = await session.runHand();
        expect(result.winType, anyOf(
          equals(WinType.selfDraw), equals(WinType.dealIn), equals(WinType.draw)),
          reason: 'Game $seed with seed ${seed * 100} failed');
      }
    });
  });
}