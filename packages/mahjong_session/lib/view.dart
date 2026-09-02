import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';

/// A snapshot of game state visible to a single seat.
///
/// **Never** includes other seats' concealed tiles. The session constructs
/// a [View] each time it calls [Player.requestAction].
class View {
  /// This player's seat.
  final Seat seat;

  /// This player's concealed tiles.
  final List<Tile> concealed;

  /// This player's melded sets.
  final List<Meld> melds;

  /// This player's collected flowers.
  final List<Tile> flowers;

  /// Discard piles for all seats (including this seat's own discards).
  final Map<Seat, List<Tile>> discards;

  /// Melded sets visible on the table for all seats.
  final Map<Seat, List<Meld>> allMelds;

  /// Tiles remaining in the live wall.
  final int wallRemaining;

  /// Whose turn it is.
  final Seat currentTurn;

  /// The last discarded tile (if any), and who discarded it.
  final Tile? lastDiscard;
  final Seat? discarder;

  /// What claims this seat can make on [lastDiscard] (if [lastDiscard] is set
  /// and the claim window is open for this seat).
  final ClaimOptions? claims;

  /// The tile this player just drew (if any). Only set for the player whose
  /// turn it is, after a draw. Null for other players or during claim windows.
  /// Useful for UIs to highlight the newly drawn tile.
  final Tile? lastDrawnTile;

  /// Whether it's this seat's turn to act (draw/discard/declare).
  final bool isMyTurn;

  /// Whether this seat is being asked to respond to a claim window.
  final bool isClaimWindow;

  /// Seconds remaining before the host times out this player's action
  /// (null for local/bot players with no deadline). Set by
  /// [NetClientPlayer] when sending the view to a remote client so the
  /// UI can show a countdown. Null means no timeout applies.
  final int? actionTimeoutSeconds;

  View({
    required this.seat,
    required List<Tile> concealed,
    required List<Meld> melds,
    required List<Tile> flowers,
    required Map<Seat, List<Tile>> discards,
    required Map<Seat, List<Meld>> allMelds,
    required this.wallRemaining,
    required this.currentTurn,
    this.lastDiscard,
    this.discarder,
    this.claims,
    this.lastDrawnTile,
    this.isMyTurn = false,
    this.isClaimWindow = false,
    this.actionTimeoutSeconds,
  })  : concealed = List.unmodifiable(List.of(concealed)),
        melds = List.unmodifiable(List.of(melds)),
        flowers = List.unmodifiable(List.of(flowers)),
        discards = Map.unmodifiable({
          for (final e in discards.entries)
            e.key: List<Tile>.unmodifiable(e.value),
        }),
        allMelds = Map.unmodifiable({
          for (final e in allMelds.entries)
            e.key: List<Meld>.unmodifiable(e.value),
        });

  /// The effective hand (concealed + melds) for this seat.
  Hand get hand =>
      Hand(seat, concealed: concealed, melds: melds, flowers: flowers);

  /// Returns a copy of this view with [actionTimeoutSeconds] set to
  /// [timeoutSeconds]. Used by [NetClientPlayer] to inject the host-side
  /// timeout into the view before sending it to a remote client.
  View withTimeoutSeconds(int timeoutSeconds) => View(
        seat: seat,
        concealed: concealed,
        melds: melds,
        flowers: flowers,
        discards: discards,
        allMelds: allMelds,
        wallRemaining: wallRemaining,
        currentTurn: currentTurn,
        lastDiscard: lastDiscard,
        discarder: discarder,
        claims: claims,
        lastDrawnTile: lastDrawnTile,
        isMyTurn: isMyTurn,
        isClaimWindow: isClaimWindow,
        actionTimeoutSeconds: timeoutSeconds,
      );

  @override
  String toString() => 'View(seat=$seat, turn=$currentTurn, '
      'concealed=${concealed.length}, wall=$wallRemaining, '
      'lastDiscard=$lastDiscard by $discarder)';

  @override
  bool operator ==(Object other) =>
      other is View &&
      seat == other.seat &&
      _listEq(concealed, other.concealed) &&
      _listEq(melds, other.melds) &&
      _listEq(flowers, other.flowers) &&
      _mapListEq(discards, other.discards) &&
      _mapListEq(allMelds, other.allMelds) &&
      wallRemaining == other.wallRemaining &&
      currentTurn == other.currentTurn &&
      lastDiscard == other.lastDiscard &&
      discarder == other.discarder &&
      claims == other.claims &&
      lastDrawnTile == other.lastDrawnTile &&
      isMyTurn == other.isMyTurn &&
      isClaimWindow == other.isClaimWindow &&
      actionTimeoutSeconds == other.actionTimeoutSeconds;

  @override
  int get hashCode => Object.hash(
        seat,
        Object.hashAll(concealed),
        Object.hashAll(melds),
        Object.hashAll(flowers),
        Object.hashAllUnordered(discards.entries
            .map((e) => Object.hash(e.key, Object.hashAll(e.value)))),
        Object.hashAllUnordered(allMelds.entries
            .map((e) => Object.hash(e.key, Object.hashAll(e.value)))),
        wallRemaining,
        currentTurn,
        lastDiscard,
        discarder,
        claims,
        lastDrawnTile,
        isMyTurn,
        isClaimWindow,
        actionTimeoutSeconds,
      );

  static bool _listEq<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _mapListEq<V>(Map<Seat, List<V>> a, Map<Seat, List<V>> b) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (!b.containsKey(e.key)) return false;
      if (!_listEq(e.value, b[e.key]!)) return false;
    }
    return true;
  }
}
