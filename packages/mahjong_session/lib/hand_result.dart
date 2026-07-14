import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';

/// Result of a completed hand.
class HandResult {
  /// The winning seat, or null if 流局 (draw).
  final Seat? winner;

  /// How the hand ended.
  final WinType winType;

  /// Score breakdown (null if draw).
  final ScoreResult? scoreResult;

  /// The dealer for the next hand.
  final Seat nextDealer;

  /// 連莊台 carried into the next hand (must be >= 0).
  final int nextLianZhuangTai;

  HandResult({
    required this.winner,
    required this.winType,
    this.scoreResult,
    required this.nextDealer,
    required this.nextLianZhuangTai,
  })  : assert(
          (winType == WinType.draw) == (winner == null),
          'winner must be null iff winType is draw',
        ),
        assert(
          (winType == WinType.draw) == (scoreResult == null),
          'scoreResult must be null iff winType is draw',
        ),
        assert(
            nextLianZhuangTai >= 0, 'nextLianZhuangTai must not be negative');

  @override
  bool operator ==(Object other) =>
      other is HandResult &&
      winner == other.winner &&
      winType == other.winType &&
      scoreResult == other.scoreResult &&
      nextDealer == other.nextDealer &&
      nextLianZhuangTai == other.nextLianZhuangTai;

  @override
  int get hashCode =>
      Object.hash(winner, winType, scoreResult, nextDealer, nextLianZhuangTai);

  @override
  String toString() => 'HandResult(winner=$winner, type=$winType, '
      'tai=${scoreResult?.totalTai ?? 0}, nextDealer=$nextDealer, '
      'next連莊=$nextLianZhuangTai)';
}
