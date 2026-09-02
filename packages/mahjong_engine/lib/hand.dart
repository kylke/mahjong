import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';

/// A meld (面子) — a pung, kong, or chow.
///
/// Kongs count as 4 tiles but still occupy one meld slot.
class Meld {
  final MeldKind kind;
  final List<Tile> tiles;

  /// Whether the meld was formed from the player's own draws (暗) or from
  /// claimed discards (明). Concealed kongs count as concealed; chows/pungs
  /// claimed from discards are exposed; added kongs are exposed.
  final bool concealed;

  const Meld._(this.kind, this.tiles, this.concealed);

  factory Meld.chow(List<Tile> tiles) {
    _assertChow(tiles);
    return Meld._(MeldKind.chow, List.unmodifiable(tiles), false);
  }
  factory Meld.pung(Tile t, {bool concealed = false}) {
    return Meld._(MeldKind.pung, List.unmodifiable([t, t, t]), concealed);
  }
  factory Meld.kong(Tile t, KongVariant variant) {
    final concealed = variant == KongVariant.concealed;
    return Meld._(MeldKind.kong, List.unmodifiable([t, t, t, t]), concealed);
  }

  /// Number of tiles this meld occupies in the 17-tile hand.
  int get size => tiles.length;

  Tile get first => tiles.first;

  /// Is this meld a triplet (pung or kong)?
  bool get isTriplet => kind == MeldKind.pung || kind == MeldKind.kong;

  /// Is this meld a kong?
  bool get isKong => kind == MeldKind.kong;

  /// The triplet tile if [isTriplet], else null.
  Tile? get tripletTile => isTriplet ? tiles.first : null;

  static void _assertChow(List<Tile> tiles) {
    if (tiles.length != 3) throw ArgumentError('Chow must be 3 tiles');
    final a = tiles[0], b = tiles[1], c = tiles[2];
    if (!a.isSuit || !b.isSuit || !c.isSuit) {
      throw ArgumentError('Chow must be suit tiles');
    }
    if (a.suit != b.suit || b.suit != c.suit) {
      throw ArgumentError('Chow must be same suit');
    }
    if (b.number != a.number + 1 || c.number != b.number + 1) {
      throw ArgumentError('Chow must be 3 consecutive tiles');
    }
  }

  @override
  String toString() {
    final c = concealed ? ' concealed' : '';
    return '${kind.name}($tiles)$c';
  }

  @override
  bool operator ==(Object other) =>
      other is Meld &&
      kind == other.kind &&
      concealed == other.concealed &&
      _listEq(tiles, other.tiles);

  @override
  int get hashCode => Object.hash(kind, concealed, Object.hashAll(tiles));

  static bool _listEq(List<Tile> a, List<Tile> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

enum MeldKind { chow, pung, kong }

/// A pair (將眼) — two identical tiles.
class Pair {
  final Tile tile;
  const Pair(this.tile);

  Tile get first => tile;
  int get size => 2;

  @override
  bool operator ==(Object other) => other is Pair && tile == other.tile;
  @override
  int get hashCode => tile.hashCode;
  @override
  String toString() => 'Pair($tile, $tile)';
}

/// A player's hand: concealed tiles, melded sets, and collected flowers.
///
/// Effective size = concealed.length + sum(meld sizes). Each kong adds +1
/// tile beyond the 13/14/16/17 baseline. For a 16-tile Taiwanese hand:
///   - Waiting (before draw):  effectiveSize == 16 + kongCount
///   - After draw / winning:   effectiveSize == 17 + kongCount
class Hand {
  /// Concealed tiles held in hand (not yet melded), in no particular order.
  final List<Tile> concealed;

  /// Melded/exposed sets (pungs, kongs, chows) visible on the table.
  final List<Meld> melds;

  /// Flowers collected (set aside; not part of the 16-tile count).
  final List<Tile> flowers;

  /// The seat this hand belongs to (for seat-wind matching).
  final Seat seat;

  Hand(this.seat,
      {List<Tile>? concealed, List<Meld>? melds, List<Tile>? flowers})
      : concealed = concealed != null ? List.of(concealed) : [],
        melds = melds != null ? List.of(melds) : [],
        flowers = flowers != null ? List.of(flowers) : [];

  Hand copy() => Hand(seat,
      concealed: [...concealed], melds: [...melds], flowers: [...flowers]);

  /// Count of kongs in [melds].
  int get kongCount => melds.where((m) => m.isKong).length;

  /// Effective hand size including kong extras.
  /// Should equal 16 + kongCount when the hand is "complete" (after a discard
  /// or after a draw, before the next discard).
  int get effectiveSize =>
      concealed.length + melds.fold(0, (s, m) => s + m.size);

  /// All triplet melds.
  Iterable<Meld> get triplets => melds.where((m) => m.isTriplet);

  /// All kong melds.
  Iterable<Meld> get kongs => melds.where((m) => m.isKong);

  /// All concealed melds (暗槓 only, since chows/pungs are exposed).
  Iterable<Meld> get concealedMelds => melds.where((m) => m.concealed);

  /// Whether the hand has no melded/exposed sets (門清).
  /// A concealed kong (暗槓) still counts as concealed for this purpose.
  bool get isConcealed => melds.every((m) => m.concealed);

  // ---- Mutation helpers --------------------------------------------------

  void add(Tile t) => concealed.add(t);

  void remove(Tile t) {
    final i = concealed.indexOf(t);
    if (i < 0) throw StateError('Tile $t not in hand');
    concealed.removeAt(i);
  }

  void addFlower(Tile t) {
    if (!t.isFlower) throw ArgumentError('$t is not a flower');
    flowers.add(t);
  }

  void addMeld(Meld m) => melds.add(m);

  /// Remove the melded pung of [t] (used when promoting a pung to a kong via
  /// 加槓). Throws if no such pung exists.
  Meld removePung(Tile t) {
    for (var i = 0; i < melds.length; i++) {
      final m = melds[i];
      if (m.kind == MeldKind.pung && m.tiles.first == t && !m.concealed) {
        return melds.removeAt(i);
      }
    }
    throw StateError('No exposed pung of $t to remove');
  }

  // ---- Queries used by claims / hu / bot --------------------------------

  /// Count of concealed copies of [t].
  int countConcealed(Tile t) {
    var n = 0;
    for (final x in concealed) {
      if (x == t) n++;
    }
    return n;
  }

  /// Does the hand contain [t] in the concealed area?
  bool hasConcealed(Tile t) => countConcealed(t) > 0;

  @override
  String toString() =>
      'Hand($seat, concealed=$concealed, melds=$melds, flowers=$flowers)';
}
