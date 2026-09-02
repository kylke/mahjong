import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/hand_result.dart';

/// Events emitted by [GameSession] and broadcast to all [Player]s via
/// [Player.notify]. Events for other seats contain only public information.
sealed class GameEvent {
  const GameEvent();
}

class HandStarted extends GameEvent {
  final Seat dealerSeat;
  final int lianZhuangTai;
  const HandStarted(this.dealerSeat, this.lianZhuangTai);

  @override
  bool operator ==(Object other) =>
      other is HandStarted &&
      dealerSeat == other.dealerSeat &&
      lianZhuangTai == other.lianZhuangTai;

  @override
  int get hashCode => Object.hash(dealerSeat, lianZhuangTai);

  @override
  String toString() => 'HandStarted(dealer=$dealerSeat, 連莊=$lianZhuangTai)';
}

class TurnStarted extends GameEvent {
  final Seat seat;
  const TurnStarted(this.seat);

  @override
  bool operator ==(Object other) => other is TurnStarted && seat == other.seat;

  @override
  int get hashCode => seat.hashCode;

  @override
  String toString() => 'TurnStarted($seat)';
}

class Drawn extends GameEvent {
  final Seat seat;
  const Drawn(this.seat);

  @override
  bool operator ==(Object other) => other is Drawn && seat == other.seat;

  @override
  int get hashCode => seat.hashCode;

  @override
  String toString() => 'Drawn($seat)';
}

class Discarded extends GameEvent {
  final Seat seat;
  final Tile tile;
  const Discarded(this.seat, this.tile);

  @override
  bool operator ==(Object other) =>
      other is Discarded && seat == other.seat && tile == other.tile;

  @override
  int get hashCode => Object.hash(seat, tile);

  @override
  String toString() => 'Discarded($seat, $tile)';
}

class ClaimMade extends GameEvent {
  final Seat seat;
  final Action claim;
  const ClaimMade(this.seat, this.claim);

  @override
  bool operator ==(Object other) =>
      other is ClaimMade && seat == other.seat && claim == other.claim;

  @override
  int get hashCode => Object.hash(seat, claim);

  @override
  String toString() => 'ClaimMade($seat, $claim)';
}

class FlowerDrawn extends GameEvent {
  final Seat seat;
  final Tile flower;
  const FlowerDrawn(this.seat, this.flower);

  @override
  bool operator ==(Object other) =>
      other is FlowerDrawn && seat == other.seat && flower == other.flower;

  @override
  int get hashCode => Object.hash(seat, flower);

  @override
  String toString() => 'FlowerDrawn($seat, $flower)';
}

class KongDeclared extends GameEvent {
  final Seat seat;
  final Tile tile;
  final KongVariant variant;
  const KongDeclared(this.seat, this.tile, this.variant);

  @override
  bool operator ==(Object other) =>
      other is KongDeclared &&
      seat == other.seat &&
      tile == other.tile &&
      variant == other.variant;

  @override
  int get hashCode => Object.hash(seat, tile, variant);

  @override
  String toString() => 'KongDeclared($seat, $tile, $variant)';
}

class HuDeclared extends GameEvent {
  final Seat seat;
  final WinType winType;
  final Seat? discarder;
  HuDeclared(this.seat, this.winType, this.discarder)
      : assert((winType == WinType.dealIn) == (discarder != null),
            'discarder must be non-null iff winType is dealIn');

  @override
  bool operator ==(Object other) =>
      other is HuDeclared &&
      seat == other.seat &&
      winType == other.winType &&
      discarder == other.discarder;

  @override
  int get hashCode => Object.hash(seat, winType, discarder);

  @override
  String toString() => 'HuDeclared($seat, $winType, discarder=$discarder)';
}

class HandEnded extends GameEvent {
  final HandResult result;
  HandEnded(this.result);

  @override
  bool operator ==(Object other) =>
      other is HandEnded && result == other.result;

  @override
  int get hashCode => result.hashCode;

  @override
  String toString() => 'HandEnded($result)';
}
