part of 'game_session.dart';

extension _SessionDeal on GameSession {
  // ---- Dealing & drawing -------------------------------------------------

  Tile _drawTile(Seat seat) {
    final tile = _wall.draw();
    _hands[seat]!.add(tile);
    return tile;
  }

  /// Replace all flower tiles in [seat]'s concealed hand, drawing from the
  /// dead wall. Repeats until no flowers remain (chain replacement).
  ///
  /// Uses an iterative find-first-flower loop instead of pre-collecting all
  /// flowers, to avoid double-processing flowers introduced by recursive
  /// replacement.
  ///
  /// Returns the last replacement tile drawn, or null if no flowers were
  /// replaced.
  Tile? _replaceFlowers(Seat seat) {
    final hand = _hands[seat]!;
    Tile? lastReplacement;
    while (true) {
      // Find the first flower in the concealed hand.
      Tile? flower;
      for (final t in hand.concealed) {
        if (t.isFlower) {
          flower = t;
          break;
        }
      }
      if (flower == null) break; // No more flowers → done.

      hand.remove(flower);
      hand.addFlower(flower);
      _broadcast(FlowerDrawn(seat, flower));
      final replacement = _wall.drawDead();
      hand.add(replacement);
      lastReplacement = replacement;
      // If the replacement is also a flower, the while loop will catch it
      // on the next iteration (chain replacement, no recursion needed).
    }
    return lastReplacement;
  }
}
