import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_bots/heuristic_bot.dart';
import 'package:mahjong_session/game_session.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:test/test.dart';

import '../helpers/instrumented_bot.dart';

void main() {
  group('fuzz: legal moves and invariants', () {
    test('100 hands hold invariants at every action', () async {
      var wins = 0;
      var draws = 0;
      var maxEvents = 0;
      var maxTai = 0;
      var minEvents = 9999;

      for (var i = 0; i < 100; i++) {
        final wallSeed = 1000 + i;
        final dealer = Seat.values[i % 4];
        final lianZhuang = i % 3;

        // Progress log: shows which hand is running. Dart's test runner
        // buffers print() output and only displays it on failure or with
        // `dart test --verbose` / `-r expanded`.
        print('  hand ${i + 1}/100: seed=$wallSeed dealer=$dealer '
            '連莊=$lianZhuang');

        final eventLog = EventLog(dealer: dealer);
        final players = [
          InstrumentedBot(
              seat: Seat.east,
              seed: i * 4 + 1,
              log: eventLog,
              checkView: checkViewInvariants,
              isRecorder: true),
          InstrumentedBot(
              seat: Seat.south,
              seed: i * 4 + 2,
              log: eventLog,
              checkView: checkViewInvariants),
          InstrumentedBot(
              seat: Seat.west,
              seed: i * 4 + 3,
              log: eventLog,
              checkView: checkViewInvariants),
          InstrumentedBot(
              seat: Seat.north,
              seed: i * 4 + 4,
              log: eventLog,
              checkView: checkViewInvariants),
        ];

        final session = GameSession(
          players: players,
          dealerSeat: dealer,
          lianZhuangTai: lianZhuang,
          seed: wallSeed,
        );

        final result = await session.runHand();
        final eventCount = eventLog.events.length;
        final tai = result.scoreResult?.totalTai ?? 0;

        if (result.winType == WinType.draw) {
          draws++;
        } else {
          wins++;
        }
        if (eventCount > maxEvents) maxEvents = eventCount;
        if (eventCount < minEvents) minEvents = eventCount;
        if (tai > maxTai) maxTai = tai;

        print('    → ${result.winType.name} '
            'winner=${result.winner ?? "-"} tai=$tai '
            'events=$eventCount');

        // Invariant 8: Move cap — a hand should never produce an excessive
        // number of events (typical: 150-200; 流局: ~200).
        expect(eventCount, lessThan(500),
            reason: 'Move cap exceeded (seed=$wallSeed): '
                '$eventCount events');

        checkHandEndInvariants(result, wallSeed);
      }

      print('  summary: $wins wins / $draws draws | '
          'events min=$minEvents max=$maxEvents | '
          'max tai=$maxTai');
    });

    test('determinism: 20 seeds produce identical HandResult', () async {
      Future<HandResult> runHand(int wallSeed) async {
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
          seed: wallSeed,
        );
        return session.runHand();
      }

      for (var i = 0; i < 20; i++) {
        final wallSeed = 2000 + i;
        final result1 = await runHand(wallSeed);
        final result2 = await runHand(wallSeed);
        expect(result2, result1,
            reason: 'Determinism broken (seed=$wallSeed): '
                'run1=$result1, run2=$result2');
      }
    });
  });
}