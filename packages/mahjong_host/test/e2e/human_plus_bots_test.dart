import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_host/hosted_game.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_session/view.dart';
import 'package:test/test.dart';

void main() {
  group('HostedGame — in-process (1 human + 3 bots)', () {
    test('hand terminates with valid result', () async {
      final receivedEvents = <GameEvent>[];

      final game = HostedGame(seats: {
        Seat.east: LocalHumanSeat(
          (view) => _scriptedRequestAction(view),
          (event) => receivedEvents.add(event),
        ),
        Seat.south: BotSeat(2),
        Seat.west: BotSeat(3),
        Seat.north: BotSeat(4),
      });

      final result = await game
          .runHand(
            dealerSeat: Seat.east,
            lianZhuangTai: 0,
            seed: 42,
          )
          .timeout(const Duration(seconds: 30));

      expect(
          result.winType,
          anyOf(
            equals(WinType.selfDraw),
            equals(WinType.dealIn),
            equals(WinType.draw),
          ));
    });

    test('payments sum to zero and tai ≤ 10 when someone wins', () async {
      for (final seed in [42, 100, 999]) {
        final game = HostedGame(seats: {
          Seat.east: LocalHumanSeat(
            (view) => _scriptedRequestAction(view),
            (_) {},
          ),
          Seat.south: BotSeat(seed + 2),
          Seat.west: BotSeat(seed + 3),
          Seat.north: BotSeat(seed + 4),
        });

        final result = await game
            .runHand(
              dealerSeat: Seat.east,
              lianZhuangTai: 0,
              seed: seed,
            )
            .timeout(const Duration(seconds: 30));

        if (result.winner != null && result.scoreResult != null) {
          final sum =
              result.scoreResult!.payments.values.fold(0, (s, v) => s + v);
          expect(sum, 0, reason: 'Payments must sum to zero (seed $seed)');
          expect(result.scoreResult!.totalTai, lessThanOrEqualTo(10),
              reason: 'Tai must be capped at 10 (seed $seed)');
        }
      }
    });

    test('human receives HandStarted and HandEnded events', () async {
      final receivedEvents = <GameEvent>[];

      final game = HostedGame(seats: {
        Seat.east: LocalHumanSeat(
          (view) => _scriptedRequestAction(view),
          (event) => receivedEvents.add(event),
        ),
        Seat.south: BotSeat(2),
        Seat.west: BotSeat(3),
        Seat.north: BotSeat(4),
      });

      await game
          .runHand(
            dealerSeat: Seat.east,
            lianZhuangTai: 0,
            seed: 42,
          )
          .timeout(const Duration(seconds: 30));

      expect(receivedEvents.whereType<HandStarted>(), isNotEmpty);
      expect(receivedEvents.whereType<HandEnded>(), isNotEmpty);
    });

    test('determinism: same seed → identical result', () async {
      Future<HandResult> runGame() async {
        final game = HostedGame(seats: {
          Seat.east: LocalHumanSeat(
            (view) => _scriptedRequestAction(view),
            (_) {},
          ),
          Seat.south: BotSeat(2),
          Seat.west: BotSeat(3),
          Seat.north: BotSeat(4),
        });
        return game
            .runHand(
              dealerSeat: Seat.east,
              lianZhuangTai: 0,
              seed: 42,
            )
            .timeout(const Duration(seconds: 30));
      }

      final result1 = await runGame();
      final result2 = await runGame();

      expect(result2, result1,
          reason: 'Same seeds must produce identical results');
    });
  });
}

/// A simple scripted action: hu when possible, otherwise discard first tile,
/// pass on claims.
Future<Action> _scriptedRequestAction(View view) async {
  if (view.isClaimWindow) {
    if (view.claims != null && view.claims!.canHu) {
      return const Hu();
    }
    return const Pass();
  }

  final hand = view.hand;
  if (const HuDetector().isWinning(hand)) {
    return const Hu();
  }

  if (view.concealed.isEmpty) return const Pass();
  return Discard(view.concealed.first);
}
