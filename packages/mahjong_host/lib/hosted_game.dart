import 'dart:async';

import 'package:mahjong_bots/heuristic_bot.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_host/local_human_player.dart';
import 'package:mahjong_host/net_client_player.dart';
import 'package:mahjong_host/seat_config.dart';
import 'package:mahjong_net/host_server.dart';
import 'package:mahjong_session/game_session.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_session/player.dart';

// Re-export SeatConfig types so existing consumers of hosted_game.dart
// don't need a separate import. New code should import seat_config.dart
// directly (or via the mahjong_host.dart barrel).
export 'package:mahjong_host/seat_config.dart';

/// Assembles a [GameSession] from a per-seat [SeatConfig] map and runs a hand.
///
/// Local seats (bot / local human) are created directly. Remote seats require
/// a running [HostServer] with clients already connected and assigned — pass
/// it via the [hostServer] parameter. The caller is responsible for starting
/// the [HostServer], accepting connections, and calling `assignSeat` for each
/// remote seat before calling [runHand].
///
/// For local-only games (no remote seats), prefer [LocalGame] which has no
/// `mahjong_net` dependency and is safe to use from contexts that must not
/// transitively import `dart:io` (e.g. a future web build).
class HostedGame {
  final Map<Seat, SeatConfig> _seats;
  final HostServer? hostServer;

  HostedGame({
    required Map<Seat, SeatConfig> seats,
    this.hostServer,
  }) : _seats = Map.of(seats);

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
          if (hostServer == null) {
            throw StateError('RemoteHumanSeat at $seat requires a HostServer');
          }
          if (!hostServer!.hasClient(seat)) {
            throw StateError(
                'RemoteHumanSeat at $seat has no connected client');
          }
          players.add(NetClientPlayer(seat, hostServer!));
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

    final substitutedSeats = <Seat>{};

    Player? substituteBot(Seat seat) {
      if (substitutedSeats.contains(seat)) return null;
      if (_seats[seat] is! RemoteHumanSeat) return null;
      substitutedSeats.add(seat);
      hostServer?.removeSeat(seat);
      final botSeed = seed + seat.index + 1;
      return HeuristicBot(seat, seed: botSeed);
    }

    session.onPlayerError = (seat, error) {
      if (substitutedSeats.contains(seat)) {
        // Already substituted by the onDisconnect listener. Return the
        // replacement that's already installed so _requestAction can retry
        // with it instead of rethrowing the stale error from the old player.
        return session.playerFor(seat);
      }
      final bot = substituteBot(seat);
      if (bot != null) return bot;
      return null;
    };

    StreamSubscription<Seat>? disconnectSub;
    if (hostServer != null) {
      disconnectSub = hostServer!.onDisconnect.listen((seat) {
        try {
          if (substitutedSeats.contains(seat)) return;
          if (_seats[seat] is! RemoteHumanSeat) return;
          final bot = substituteBot(seat);
          if (bot != null) {
            session.replacePlayer(seat, bot);
          }
        } catch (_) {
          // Ignore errors during substitution — onPlayerError will handle.
        }
      });
    }

    try {
      return await session.runHand();
    } finally {
      await disconnectSub?.cancel();
    }
  }
}
