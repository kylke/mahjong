import 'dart:async';

import 'package:mahjong_engine/action.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/view.dart';

/// Description of how a seat should be filled.
sealed class SeatConfig {
  const SeatConfig();
}

class BotSeat extends SeatConfig {
  final int seed;

  /// Minimum think delay per bot action.
  final Duration? delay;

  /// Upper bound for the per-action delay — the actual wait is uniform
  /// random in `[delay, maxDelay]`. Null means a fixed [delay]. Must be
  /// null or `>= delay` (asserted by [HeuristicBot] when building the bot).
  final Duration? maxDelay;
  const BotSeat(this.seed, {this.delay, this.maxDelay});
}

class LocalHumanSeat extends SeatConfig {
  final Future<Action> Function(View) requestAction;
  final void Function(GameEvent) onEvent;
  const LocalHumanSeat(this.requestAction, this.onEvent);
}

class RemoteHumanSeat extends SeatConfig {
  const RemoteHumanSeat();
}
