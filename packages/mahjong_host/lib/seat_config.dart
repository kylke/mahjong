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
  final Duration? delay;
  const BotSeat(this.seed, {this.delay});
}

class LocalHumanSeat extends SeatConfig {
  final Future<Action> Function(View) requestAction;
  final void Function(GameEvent) onEvent;
  const LocalHumanSeat(this.requestAction, this.onEvent);
}

class RemoteHumanSeat extends SeatConfig {
  const RemoteHumanSeat();
}