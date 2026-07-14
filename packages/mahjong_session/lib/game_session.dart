import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_engine/wall.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_session/player.dart';
import 'package:mahjong_session/view.dart';

/// Drives a full single hand (一局) of Taiwanese Mahjong.
///
/// Owns the wall, hands, discard piles, and turn state. Players are asked
/// for actions via the async [Player] interface. The session is the sole
/// rules authority — it validates every action against the engine.
class GameSession {
  final Map<Seat, Player> _players;
  final Seat dealerSeat;
  final int lianZhuangTai;
  final int _seed;

  /// Optional callback invoked when a player's [requestAction] throws.
  ///
  /// If the callback returns a replacement [Player], the session swaps it
  /// in via [replacePlayer] and retries the action. If it returns null,
  /// the error is rethrown (crashing the hand — current behavior).
  ///
  /// This keeps the session layer pure: it does not know about bots or
  /// networking. The host layer sets this callback to substitute a bot
  /// when a remote client disconnects.
  Player? Function(Seat seat, Object error)? onPlayerError;

  late final Wall _wall;
  late final Map<Seat, Hand> _hands;
  late final Map<Seat, List<Tile>> _discards;
  Seat _currentTurn = Seat.east;
  Tile? _lastDiscard;
  Seat? _discarder;
  Tile? _lastDrawnTile;
  bool _skipDraw = false;
  HandResult? _handResult;

  GameSession({
    required List<Player> players,
    required this.dealerSeat,
    required this.lianZhuangTai,
    required int seed,
  })  : _seed = seed,
        _players = {for (final p in players) p.seat: p};

  /// Replace the player at [seat] with [replacement].
  ///
  /// The replacement must report the same [Seat]. Used by the host layer
  /// to swap in a bot when a remote client disconnects mid-hand.
  void replacePlayer(Seat seat, Player replacement) {
    if (replacement.seat != seat) {
      throw StateError(
          'Cannot replace $seat with player whose seat is ${replacement.seat}');
    }
    _players[seat] = replacement;
  }

  /// The player currently occupying [seat]. Exposed so the host layer can
  /// retrieve an already-substituted bot when a stale error from the old
  /// player arrives after [replacePlayer] has already run.
  Player playerFor(Seat seat) => _players[seat]!;

  /// Run a complete hand and return the result.
  Future<HandResult> runHand() async {
    _wall = Wall(Rng(_seed));
    _hands = {for (final s in Seat.values) s: Hand(s)};
    _discards = {for (final s in Seat.values) s: []};
    _currentTurn = dealerSeat;
    _lastDiscard = null;
    _discarder = null;
    _lastDrawnTile = null;
    _skipDraw = false;
    _handResult = null;

    _broadcast(HandStarted(dealerSeat, lianZhuangTai));

    // Deal: each player draws 4 tiles per round, 4 rounds = 16 tiles.
    // Then dealer draws 1 extra (17 tiles) and starts.
    for (var round = 0; round < 4; round++) {
      for (final s in _seatOrderFrom(dealerSeat)) {
        for (var i = 0; i < 4; i++) {
          _drawTile(s);
        }
      }
    }
    // Replace flowers dealt in the initial hand.
    for (final s in Seat.values) {
      _replaceFlowers(s);
    }
    // Dealer draws the 17th tile.
    _lastDrawnTile = _drawTile(dealerSeat);
    final flowerReplacement = _replaceFlowers(dealerSeat);
    if (flowerReplacement != null) {
      _lastDrawnTile = flowerReplacement;
    }

    // Main turn loop.
    // Dealer starts with 17 tiles (already drawn) and acts first.
    // Each subsequent turn: the player draws 1 tile, then acts.
    // After a pung/chow claim, the claimant already has 17 effective tiles
    // and should skip the draw (just discard).
    var isFirstTurn = true;
    while (true) {
      _broadcast(TurnStarted(_currentTurn));

      if (!isFirstTurn && !_skipDraw) {
        // Check for wall exhaustion before drawing (流局).
        if (_wall.isExhausted) {
          return _finishDraw();
        }
        // Invariant: before a draw, the player must have exactly
        // 16 + kongCount effective tiles (each kong adds +1).
        _assertEffectiveSize(
            _currentTurn, 16 + _hands[_currentTurn]!.kongCount, 'before draw');
        // Draw a tile for the current player (except dealer's first turn
        // or after a pung/chow claim).
        _lastDrawnTile = _drawTile(_currentTurn);
        final flowerReplacement = _replaceFlowers(_currentTurn);
        if (flowerReplacement != null) {
          _lastDrawnTile = flowerReplacement;
        }
        _broadcast(Drawn(_currentTurn));
      } else {
        // Dealer's first turn: they already have 17 tiles (drawn during deal).
        // _lastDrawnTile was set during the dealing phase (the 17th tile).
        // After a claim or kong: player already has 17+ effective tiles, no draw.
        // _lastDrawnTile was already set by the kong replacement or cleared
        // by the claim.
      }
      // Invariant: after draw (or skip-draw), the player must have exactly
      // 17 + kongCount effective tiles before they act (each kong adds +1).
      _assertEffectiveSize(
          _currentTurn, 17 + _hands[_currentTurn]!.kongCount, 'before action');
      isFirstTurn = false;
      _skipDraw = false;

      final action = await _requestAction(_currentTurn);

      if (action is Hu) {
        final result = _finishWin(_currentTurn, WinType.selfDraw, null);
        return result;
      }

      if (action is DeclareKong) {
        _doDeclareKong(_currentTurn, action.tile);
        _skipDraw = true; // Kong replacement already drew; don't draw again.
        continue; // After kong replacement, same player acts again.
      }

      if (action is AddKong) {
        _doAddKong(_currentTurn, action.tile);
        _skipDraw = true; // Kong replacement already drew; don't draw again.
        continue; // Same player acts again after replacement.
      }

      if (action is Discard) {
        _doDiscard(_currentTurn, action.tile);
        _lastDrawnTile = null; // drawn tile is consumed by the discard

        // Claim window: poll other seats for claims.
        final claimMade = await _resolveClaims(action.tile, _currentTurn);
        if (claimMade) {
          if (_handResult != null) {
            return _handResult!;
          }
          // A non-hu claim was made; _currentTurn and _skipDraw are already
          // set by _resolveClaims. The claimant will act next.
          continue;
        }
        // No claim → next seat's turn.
        _currentTurn = _currentTurn.next;
        continue;
      }

      throw StateError('Unexpected action from $_currentTurn: $action');
    }
  }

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

  // ---- Win & scoring -----------------------------------------------------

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

  // ---- Player interaction ------------------------------------------------

  Future<Action> _requestAction(Seat seat) async {
    final view = _buildView(seat, isClaimWindow: false);
    try {
      final action = await _players[seat]!.requestAction(view);
      _validateAction(seat, action);
      return action;
    } catch (e) {
      final replacement = await _tryReplacePlayer(seat, e);
      if (replacement == null) rethrow;
      final action = await replacement.requestAction(view);
      _validateAction(seat, action);
      return action;
    }
  }

  Future<Action> _requestClaimAction(Seat seat, View view) async {
    try {
      return await _players[seat]!.requestAction(view);
    } catch (e) {
      final replacement = await _tryReplacePlayer(seat, e);
      if (replacement == null) rethrow;
      return await replacement.requestAction(view);
    }
  }

  Future<Player?> _tryReplacePlayer(Seat seat, Object error) async {
    final callback = onPlayerError;
    if (callback == null) return null;
    try {
      final replacement = callback(seat, error);
      if (replacement == null) return null;
      replacePlayer(seat, replacement);
      return replacement;
    } catch (_) {
      return null;
    }
  }

  void _validateAction(Seat seat, Action action) {
    final hand = _hands[seat]!;

    if (action is Discard) {
      if (!hand.hasConcealed(action.tile)) {
        throw StateError('$seat cannot discard ${action.tile}: not in hand');
      }
      return;
    }

    if (action is DeclareKong) {
      if (!canDeclareKong(hand, action.tile)) {
        throw StateError('$seat cannot declare kong of ${action.tile}');
      }
      return;
    }

    if (action is AddKong) {
      if (!canAddKong(hand, action.tile)) {
        throw StateError('$seat cannot add kong of ${action.tile}');
      }
      return;
    }

    if (action is Hu) {
      if (!const HuDetector().isWinning(hand)) {
        throw StateError('$seat cannot hu: not a winning hand');
      }
      return;
    }

    if (action is Draw || action is Pass) return;

    throw StateError('Unexpected action from $seat: $action');
  }

  // ---- Helpers -----------------------------------------------------------

  /// Seat order starting from [start], counter-clockwise.
  List<Seat> _seatOrderFrom(Seat start) {
    return [start, start.next, start.next.next, start.next.next.next];
  }

  void _broadcast(GameEvent event) {
    for (final p in _players.values) {
      p.notify(event);
    }
  }

  void _assertEffectiveSize(Seat seat, int expected, String when) {
    final hand = _hands[seat]!;
    final actual = hand.effectiveSize;
    if (actual != expected) {
      throw StateError('$seat effective size $actual $when, expected $expected '
          '(concealed=${hand.concealed.length}, melds=${hand.melds.length}, '
          'kongs=${hand.kongCount})');
    }
  }
}
