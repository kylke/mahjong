part of 'game_session.dart';

extension _SessionClaims on GameSession {
  // ---- Claim resolution --------------------------------------------------

  /// After a discard, poll other seats for claims. Returns true if a claim
  /// was made (pung/chow/kong) or a win occurred (hu); false if no claim.
  /// On a claim, sets [_currentTurn] and [_skipDraw] for the claimant.
  /// On a hu, sets [_handResult] and the caller should return it.
  Future<bool> _resolveClaims(Tile discardedTile, Seat discarder) async {
    const detector = HuDetector();

    // Build claim options for each seat (except the discarder).
    final options = <Seat, ClaimOptions>{};
    for (final s in Seat.values) {
      if (s == discarder) continue;
      final opts = claimsFor(
        _hands[s]!,
        discardedTile,
        discarder,
        huDetector: detector,
      );
      if (opts.canAny) options[s] = opts;
    }

    if (options.isEmpty) return false;

    // Ask each seat with options in priority order: 胡 > 槓 > 碰 > 吃.
    // In real mahjong, all seats are asked simultaneously; here we ask in
    // priority order and take the first non-Pass action.
    final priorityOrder = _claimPriority(options);

    for (final s in priorityOrder) {
      final opts = options[s]!;
      final view = _buildView(s, isClaimWindow: true, claims: opts);
      final action = await _requestClaimAction(s, view);

      if (action is Hu) {
        if (!opts.canHu) {
          throw StateError(
              '$s cannot hu on $discardedTile: not a winning claim');
        }
        // Add the discarded tile to the winner's hand, then score.
        _hands[s]!.add(discardedTile);
        // Remove the claimed tile from the discarder's pile, verifying it
        // is indeed the last-discarded tile.
        final pile = _discards[discarder]!;
        if (pile.isEmpty || pile.last != discardedTile) {
          throw StateError('Discard pile mismatch: expected $discardedTile '
              'at top of $discarder pile, got ${pile.isEmpty ? "empty" : pile.last}');
        }
        pile.removeLast();
        _broadcast(HuDeclared(s, WinType.dealIn, discarder));
        _handResult = _finishWin(s, WinType.dealIn, discarder);
        return true;
      }

      if (action is ClaimKong) {
        if (!opts.canKong) {
          throw StateError('$s cannot claim kong on $discardedTile');
        }
        _doClaimKong(s, discardedTile);
        _currentTurn = s;
        _skipDraw = true; // Kong replacement already drew; don't draw again.
        return true; // Claimant continues; the loop will ask them to discard.
      }

      if (action is ClaimPung) {
        if (!opts.canPung) {
          throw StateError('$s cannot claim pung on $discardedTile');
        }
        _doClaimPung(s, discardedTile);
        _currentTurn = s;
        _skipDraw = true; // Claimant already has 17 effective tiles.
        _lastDrawnTile = null; // No tile was drawn.
        return true;
      }

      if (action is ClaimChow) {
        if (!opts.canChow) {
          throw StateError('$s cannot claim chow on $discardedTile');
        }
        _doClaimChow(s, discardedTile, action.meld);
        _currentTurn = s;
        _skipDraw = true; // Claimant already has 17 effective tiles.
        _lastDrawnTile = null; // No tile was drawn.
        return true;
      }

      // Pass → continue to next seat.
    }

    return false; // No claim made.
  }

  /// Order seats by claim priority: Hu > Kong > Pung > Chow.
  /// Within the same priority level, the seat closer (counter-clockwise) to
  /// the discarder goes first.
  List<Seat> _claimPriority(Map<Seat, ClaimOptions> options) {
    int rank(ClaimOptions o) {
      if (o.canHu) return 0;
      if (o.canKong) return 1;
      if (o.canPung) return 2;
      if (o.canChow) return 3;
      return 4;
    }

    final seats = options.keys.toList();
    seats.sort((a, b) {
      final r = rank(options[a]!) - rank(options[b]!);
      if (r != 0) return r;
      // Same priority: closer to discarder (counter-clockwise) first.
      // Distance from discarder: 0 = next, 1 = across, 2 = previous.
      final distA = _distance(_discarder!, a);
      final distB = _distance(_discarder!, b);
      return distA - distB;
    });
    return seats;
  }

  /// Counter-clockwise distance from [from] to [to] (0=same, 1=next, 2=across, 3=previous).
  int _distance(Seat from, Seat to) {
    if (from == to) return 0;
    if (from.next == to) return 1;
    if (from.next.next == to) return 2;
    return 3;
  }
}
