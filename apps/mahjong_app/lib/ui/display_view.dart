import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/view.dart';

/// The result of one [deriveDisplayView] call.
///
/// [afterKong] must be threaded back into the next call: controllers push
/// one [GameEvent] per snapshot, so the pairing between a KongDeclared
/// broadcast and its dead-wall replacement Drawn spans separate calls.
typedef DerivedView = ({View view, bool afterKong});

/// Rebuilds the display [View] by applying the [GameEvent]s that arrived
/// after it was built.
///
/// The session only builds a [View] when it asks a seat to act; between
/// action requests the controllers broadcast event-only snapshots. Rendering
/// the cached view verbatim during that stretch would show a stale table —
/// the discarded tile stays in the hand until the next draw, opponent melds
/// appear late, and the wall count freezes.
///
/// The events determine everything except the identity of drawn replacement
/// tiles (not in any event — those appear with the next real view):
///
/// - own discards leave the hand and clear the drawn-tile marker (the
///   session consumes the drawn tile on any discard);
/// - claims and kong declarations move tiles from the hand into melds (own
///   seat) or update `allMelds` (opponents). A melded kong arrives as a
///   ClaimMade + KongDeclared pair — only the ClaimMade adds the meld;
/// - flower replacements move the flower to the flowers row;
/// - the live wall ticks down once per normal draw. Replacement draws come
///   from the dead wall; they are recognizable because their Drawn event
///   immediately follows a KongDeclared broadcast — [afterKong] carries that
///   context across incremental calls;
/// - TurnStarted keeps `currentTurn` current;
/// - the claimed tile is picked off the discarder's pile.
DerivedView deriveDisplayView(
  View view,
  List<GameEvent> events, {
  required Seat mySeat,
  bool afterKong = false,
}) {
  final concealed = [...view.concealed];
  final melds = [...view.melds];
  final flowers = [...view.flowers];
  final discards = {
    for (final e in view.discards.entries) e.key: [...e.value],
  };
  final allMelds = {
    for (final e in view.allMelds.entries) e.key: [...e.value],
  };
  var wallRemaining = view.wallRemaining;
  var currentTurn = view.currentTurn;
  var lastDiscard = view.lastDiscard;
  var discarder = view.discarder;
  var lastDrawnTile = view.lastDrawnTile;
  var kongDraw = afterKong;

  void addOpponentMeld(Seat seat, Meld meld) {
    allMelds.putIfAbsent(seat, () => []).add(meld);
  }

  bool promotePungToKong(List<Meld> meldList, Tile tile, KongVariant variant) {
    for (var i = 0; i < meldList.length; i++) {
      final m = meldList[i];
      if (m.kind == MeldKind.pung && m.tiles.first == tile && !m.concealed) {
        meldList[i] = Meld.kong(tile, variant);
        return true;
      }
    }
    return false;
  }

  for (final event in events) {
    switch (event) {
      case HandStarted():
      case HuDeclared():
      case HandEnded():
        break;
      case TurnStarted(:final seat):
        currentTurn = seat;
      case Drawn():
        if (!kongDraw && wallRemaining > 0) wallRemaining--;
      case FlowerDrawn(:final seat, :final flower):
        if (seat == mySeat) {
          final i = concealed.indexOf(flower);
          if (i >= 0) concealed.removeAt(i);
          flowers.add(flower);
        }
      case Discarded(:final seat, :final tile):
        discards.putIfAbsent(seat, () => []).add(tile);
        lastDiscard = tile;
        discarder = seat;
        if (seat == mySeat) {
          final i = concealed.indexOf(tile);
          if (i >= 0) concealed.removeAt(i);
          lastDrawnTile = null;
        }
      case ClaimMade(:final seat, :final claim):
        switch (claim) {
          case ClaimPung(:final tile):
            final meld = Meld.pung(tile);
            if (seat == mySeat) {
              concealed.remove(tile);
              concealed.remove(tile);
              melds.add(meld);
            } else {
              addOpponentMeld(seat, meld);
            }
          case ClaimChow(:final tile, :final meld):
            if (seat == mySeat) {
              for (final t in meld) {
                if (t != tile) concealed.remove(t);
              }
              melds.add(Meld.chow(meld));
            } else {
              addOpponentMeld(seat, Meld.chow(meld));
            }
          case ClaimKong(:final tile):
            final meld = Meld.kong(tile, KongVariant.melded);
            if (seat == mySeat) {
              concealed.remove(tile);
              concealed.remove(tile);
              concealed.remove(tile);
              melds.add(meld);
            } else {
              addOpponentMeld(seat, meld);
            }
          default:
            break;
        }
        if (discarder != null) discards[discarder]?.removeLast();
        if (seat == mySeat) lastDrawnTile = null;
      case KongDeclared(:final seat, :final tile, :final variant):
        switch (variant) {
          case KongVariant.concealed:
            final meld = Meld.kong(tile, variant);
            if (seat == mySeat) {
              concealed.remove(tile);
              concealed.remove(tile);
              concealed.remove(tile);
              concealed.remove(tile);
              melds.add(meld);
            } else {
              addOpponentMeld(seat, meld);
            }
          case KongVariant.added:
            if (seat == mySeat) {
              if (promotePungToKong(melds, tile, variant)) {
                concealed.remove(tile);
              }
            } else {
              promotePungToKong(
                allMelds.putIfAbsent(seat, () => []),
                tile,
                variant,
              );
            }
          case KongVariant.melded:
            break; // Already applied via the paired ClaimMade event.
        }
    }
    kongDraw = event is KongDeclared;
  }

  return (
    view: View(
      seat: view.seat,
      concealed: concealed,
      melds: melds,
      flowers: flowers,
      discards: discards,
      allMelds: allMelds,
      wallRemaining: wallRemaining,
      currentTurn: currentTurn,
      lastDiscard: lastDiscard,
      discarder: discarder,
      claims: null,
      lastDrawnTile: lastDrawnTile,
      isMyTurn: false,
      isClaimWindow: false,
      actionTimeoutSeconds: view.actionTimeoutSeconds,
    ),
    afterKong: kongDraw,
  );
}
