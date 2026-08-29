import 'package:mahjong_bots/heuristic_bot.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_host/local_human_player.dart';
import 'package:mahjong_host/seat_config.dart';
import 'package:mahjong_session/player.dart';

/// Builds a [Player] for a local seat ([BotSeat] or [LocalHumanSeat]).
///
/// Returns `null` for [RemoteHumanSeat] — the caller must handle remote
/// seats (e.g. by creating a [NetClientPlayer] via [HostServer]).
///
/// Shared by [LocalGame] and [HostedGame] to avoid duplicating the
/// BotSeat/LocalHumanSeat construction logic.
Player? buildLocalPlayer(Seat seat, SeatConfig config) {
  switch (config) {
    case BotSeat(:final seed, :final delay, :final maxDelay):
      return HeuristicBot(seat, seed: seed, delay: delay, maxDelay: maxDelay);
    case LocalHumanSeat(:final requestAction, :final onEvent):
      return LocalHumanPlayer(
        seat: seat,
        requestAction: requestAction,
        onEvent: onEvent,
      );
    case RemoteHumanSeat():
      return null;
  }
}
