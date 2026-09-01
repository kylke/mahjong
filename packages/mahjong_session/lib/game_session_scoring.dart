part of 'game_session.dart';

extension _SessionScoring on GameSession {
  // ---- Win & scoring -----------------------------------------------------

  /// End the hand as a 流局 (draw).
  HandResult _finishDraw() {
    final result = HandResult(
      winner: null,
      winType: WinType.draw,
      scoreResult: null,
      nextDealer: dealerSeat, // 連莊 on draw.
      nextLianZhuangTai: lianZhuangTai + 1, // +1 on draw.
    );
    _broadcast(HandEnded(result));
    return result;
  }

  HandResult _finishWin(Seat winner, WinType winType, Seat? discarder) {
    final hand = _hands[winner]!;
    final decomps = const HuDetector().decompositions(hand);
    if (decomps.isEmpty) {
      throw StateError('$winner cannot hu: not a winning hand ($hand)');
    }
    final decomp = decomps.first;

    final ctx = WinContext(
      winnerSeat: winner,
      dealerSeat: dealerSeat,
      winType: winType,
      discarderSeat: discarder,
      lianZhuangTai: lianZhuangTai,
      hand: hand,
      decomposition: decomp,
    );

    final score = const Scorer(base: 1).score(ctx);

    final result = HandResult(
      winner: winner,
      winType: winType,
      scoreResult: score,
      nextDealer: _nextDealer(winner, winType),
      nextLianZhuangTai: _nextLianZhuangTai(winner, winType),
    );

    _broadcast(HandEnded(result));
    return result;
  }

  Seat _nextDealer(Seat winner, WinType winType) {
    if (winType == WinType.draw) return dealerSeat; // 連莊 on draw.
    if (winner == dealerSeat) return dealerSeat; // Dealer wins → stays.
    return dealerSeat.next; // Someone else wins → rotate.
  }

  int _nextLianZhuangTai(Seat winner, WinType winType) {
    if (winType == WinType.draw) return lianZhuangTai + 1; // 流局 → +1.
    if (winner == dealerSeat) return lianZhuangTai + 1; // Dealer wins → +1.
    return 0; // Someone else wins → reset.
  }
}
