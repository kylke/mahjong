part of 'game_session.dart';

extension _SessionViews on GameSession {
  // ---- View construction -------------------------------------------------

  View _buildView(Seat seat,
      {bool isClaimWindow = false, ClaimOptions? claims}) {
    final hand = _hands[seat]!;
    return View(
      seat: seat,
      concealed: [...hand.concealed],
      melds: [...hand.melds],
      flowers: [...hand.flowers],
      discards: _discards.map((k, v) => MapEntry(k, [...v])),
      allMelds: _hands.map((k, v) => MapEntry(k, [...v.melds])),
      wallRemaining: _wall.remaining,
      currentTurn: _currentTurn,
      lastDiscard: _lastDiscard,
      discarder: _discarder,
      claims: claims,
      lastDrawnTile:
          (seat == _currentTurn && !isClaimWindow) ? _lastDrawnTile : null,
      isMyTurn: _currentTurn == seat && !isClaimWindow,
      isClaimWindow: isClaimWindow,
    );
  }
}
