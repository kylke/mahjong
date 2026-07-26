import 'package:mahjong_bots/heuristic_bot.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_host/local_human_player.dart';
import 'package:mahjong_host/seat_config.dart';
import 'package:mahjong_session/game_session.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_session/player.dart';

/// Assembles a [GameSession] from a per-seat [SeatConfig] map and runs a
/// hand, supporting only local seats ([BotSeat] and [LocalHumanSeat]).
///
/// Unlike [HostedGame], this class has no [HostServer] dependency and does
/// not import `mahjong_net` — making it safe to use from contexts that must
/// not transitively import `dart:io` (e.g. a future web build of the
/// Flutter app). Remote seats ([RemoteHumanSeat]) are not supported and
/// will throw if passed.
class LocalGame {
  final Map<Seat, SeatConfig> _seats;

  LocalGame({required Map<Seat, SeatConfig> seats}) : _seats = Map.of(seats);

  List<Player> _buildPlayers() {
    final players = <Player>[];
    for (final seat in Seat.values) {
      final config = _seats[seat];
      if (config == null) {
        throw StateError('No seat config provided for $seat');
      }
      switch (config) {
        case BotSeat(:final seed):
          players.add(HeuristicBot(seat, seed: seed));
        case LocalHumanSeat(:final requestAction, :final onEvent):
          players.add(LocalHumanPlayer(
            seat: seat,
            requestAction: requestAction,
            onEvent: onEvent,
          ));
        case RemoteHumanSeat():
          throw StateError(
              'RemoteHumanSeat at $seat is not supported by LocalGame. '
              'Use HostedGame with a HostServer instead.');
      }
    }
    return players;
  }

  Future<HandResult> runHand({
    required Seat dealerSeat,
    required int lianZhuangTai,
    required int seed,
  }) async {
    final players = _buildPlayers();
    final session = GameSession(
      players: players,
      dealerSeat: dealerSeat,
      lianZhuangTai: lianZhuangTai,
      seed: seed,
    );
    return await session.runHand();
  }
}