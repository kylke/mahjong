import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_host/local_game.dart';
import 'package:mahjong_host/seat_config.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:test/test.dart';

void main() {
  group('LocalGame', () {
    test('4 bots: hand completes with valid result', () async {
      final game = LocalGame(seats: {
        Seat.east: BotSeat(1),
        Seat.south: BotSeat(2),
        Seat.west: BotSeat(3),
        Seat.north: BotSeat(4),
      });

      final result = await game.runHand(
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 42,
      );

      expect(result.winType, anyOf(WinType.selfDraw, WinType.dealIn, WinType.draw));
      if (result.scoreResult != null) {
        expect(result.scoreResult!.totalTai, lessThanOrEqualTo(10));
        final sum =
            result.scoreResult!.payments.values.fold(0, (a, b) => a + b);
        expect(sum, 0);
      }
    });

    test('throws StateError when a seat config is missing', () async {
      final game = LocalGame(seats: {
        Seat.east: BotSeat(1),
        Seat.south: BotSeat(2),
        Seat.west: BotSeat(3),
      });

      expect(
        () => game.runHand(
          dealerSeat: Seat.east,
          lianZhuangTai: 0,
          seed: 42,
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('throws StateError for RemoteHumanSeat', () async {
      final game = LocalGame(seats: {
        Seat.east: BotSeat(1),
        Seat.south: const RemoteHumanSeat(),
        Seat.west: BotSeat(3),
        Seat.north: BotSeat(4),
      });

      expect(
        () => game.runHand(
          dealerSeat: Seat.east,
          lianZhuangTai: 0,
          seed: 42,
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('determinism: same seed produces identical result', () async {
      final seats = {
        Seat.east: BotSeat(1),
        Seat.south: BotSeat(2),
        Seat.west: BotSeat(3),
        Seat.north: BotSeat(4),
      };

      final result1 = await LocalGame(seats: seats).runHand(
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 999,
      );
      final result2 = await LocalGame(seats: seats).runHand(
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 999,
      );

      expect(result2, result1);
    });
  });
}