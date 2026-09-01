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

part 'game_session_deal.dart';
part 'game_session_actions.dart';
part 'game_session_claims.dart';
part 'game_session_scoring.dart';
part 'game_session_views.dart';
part 'game_session_players.dart';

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

  void _broadcast(GameEvent event) {
    for (final p in _players.values) {
      p.notify(event);
    }
  }

  /// Seat order starting from [start], counter-clockwise.
  List<Seat> _seatOrderFrom(Seat start) {
    return [start, start.next, start.next.next, start.next.next.next];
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
