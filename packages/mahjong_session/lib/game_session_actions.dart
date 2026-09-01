part of 'game_session.dart';

extension _SessionActions on GameSession {
  // ---- Actions -----------------------------------------------------------

  void _doDiscard(Seat seat, Tile tile) {
    final hand = _hands[seat]!;
    hand.remove(tile);
    _discards[seat]!.add(tile);
    _lastDiscard = tile;
    _discarder = seat;
    _broadcast(Discarded(seat, tile));
  }

  void _doDeclareKong(Seat seat, Tile tile) {
    final hand = _hands[seat]!;
    // Remove 4 copies from concealed.
    for (var i = 0; i < 4; i++) {
      hand.remove(tile);
    }
    hand.addMeld(Meld.kong(tile, KongVariant.concealed));
    _broadcast(KongDeclared(seat, tile, KongVariant.concealed));
    // Draw replacement from dead wall.
    final replacement = _wall.drawDead();
    hand.add(replacement);
    _lastDrawnTile = replacement;
    _broadcast(Drawn(seat));
    final flowerReplacement = _replaceFlowers(seat);
    if (flowerReplacement != null) {
      _lastDrawnTile = flowerReplacement;
    }
  }

  void _doAddKong(Seat seat, Tile tile) {
    final hand = _hands[seat]!;
    hand.remove(tile);
    hand.removePung(tile);
    // The old pung is replaced by a kong; added kong is exposed.
    hand.addMeld(Meld.kong(tile, KongVariant.added));
    _broadcast(KongDeclared(seat, tile, KongVariant.added));
    // Draw replacement from dead wall.
    final replacement = _wall.drawDead();
    hand.add(replacement);
    _lastDrawnTile = replacement;
    _broadcast(Drawn(seat));
    final flowerReplacement = _replaceFlowers(seat);
    if (flowerReplacement != null) {
      _lastDrawnTile = flowerReplacement;
    }
  }

  void _doClaimChow(Seat seat, Tile tile, List<Tile> meldTiles) {
    final hand = _hands[seat]!;
    // Remove the two non-claimed tiles from concealed.
    for (final t in meldTiles) {
      if (t != tile) hand.remove(t);
    }
    // The claimed tile was in the discard pile; remove it.
    _discards[_discarder!]!.removeLast();
    hand.addMeld(Meld.chow(meldTiles));
    _broadcast(ClaimMade(seat, ClaimChow(tile, meldTiles)));
  }

  void _doClaimPung(Seat seat, Tile tile) {
    final hand = _hands[seat]!;
    hand.remove(tile);
    hand.remove(tile);
    _discards[_discarder!]!.removeLast();
    hand.addMeld(Meld.pung(tile));
    _broadcast(ClaimMade(seat, ClaimPung(tile)));
  }

  void _doClaimKong(Seat seat, Tile tile) {
    final hand = _hands[seat]!;
    hand.remove(tile);
    hand.remove(tile);
    hand.remove(tile);
    _discards[_discarder!]!.removeLast();
    hand.addMeld(Meld.kong(tile, KongVariant.melded));
    _broadcast(ClaimMade(seat, ClaimKong(tile)));
    _broadcast(KongDeclared(seat, tile, KongVariant.melded));
    // Draw replacement from dead wall.
    final replacement = _wall.drawDead();
    hand.add(replacement);
    _lastDrawnTile = replacement;
    _broadcast(Drawn(seat));
    final flowerReplacement = _replaceFlowers(seat);
    if (flowerReplacement != null) {
      _lastDrawnTile = flowerReplacement;
    }
  }
}
