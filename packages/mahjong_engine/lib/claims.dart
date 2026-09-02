import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';

/// Result of checking whether a [Hand] can claim a discarded [Tile].
class ClaimOptions {
  final bool canChow;
  final List<List<Tile>> chowMelds; // each candidate meld (3 tiles, sorted)

  final bool canPung;
  final bool canKong; // 大明槓 from discard
  final bool canHu;

  ClaimOptions({
    required this.canChow,
    required List<List<Tile>> chowMelds,
    required this.canPung,
    required this.canKong,
    required this.canHu,
  }) : chowMelds = List.unmodifiable(
            chowMelds.map((m) => List<Tile>.unmodifiable(m)));

  bool get canAny => canChow || canPung || canKong || canHu;

  @override
  bool operator ==(Object other) =>
      other is ClaimOptions &&
      canChow == other.canChow &&
      _chowMeldsEq(chowMelds, other.chowMelds) &&
      canPung == other.canPung &&
      canKong == other.canKong &&
      canHu == other.canHu;

  @override
  int get hashCode => Object.hash(
        canChow,
        Object.hashAll(chowMelds.map((m) => Object.hashAll(m))),
        canPung,
        canKong,
        canHu,
      );

  static bool _chowMeldsEq(List<List<Tile>> a, List<List<Tile>> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_innerEq(a[i], b[i])) return false;
    }
    return true;
  }

  static bool _innerEq(List<Tile> a, List<Tile> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  String toString() =>
      'ClaimOptions(chow=$canChow/${chowMelds.length}, pung=$canPung, '
      'kong=$canKong, hu=$canHu)';
}

/// Inspect what claims [hand] may make on a discarded [tile] from [discarder].
///
/// Chow is only legal when the discarder is the previous seat of the hand's
/// owner (i.e. the player whose turn is next).
///
/// If [huDetector] is provided, [canHu] is computed by checking whether adding
/// [tile] to [hand] produces a winning hand. If omitted, [canHu] is false.
ClaimOptions claimsFor(
  Hand hand,
  Tile tile,
  Seat discarder, {
  HuDetector? huDetector,
}) {
  if (tile.isFlower) {
    return ClaimOptions(
      canChow: false,
      chowMelds: const [],
      canPung: false,
      canKong: false,
      canHu: false,
    );
  }

  // Chow is only legal from the previous seat; compute candidate melds.
  final chowMelds = (tile.isSuit && discarder == hand.seat.previous)
      ? _chowMelds(hand, tile)
      : const <List<Tile>>[];

  final concealedCount = hand.countConcealed(tile);
  final canPung = concealedCount >= 2;
  final canKong = concealedCount >= 3;

  // Hu: check if adding the discarded tile completes a winning hand.
  final canHu = huDetector != null && _canHuOn(hand, tile, huDetector);

  return ClaimOptions(
    canChow: chowMelds.isNotEmpty,
    chowMelds: chowMelds,
    canPung: canPung,
    canKong: canKong,
    canHu: canHu,
  );
}

/// Check if adding [tile] to [hand] makes it a winning hand.
bool _canHuOn(Hand hand, Tile tile, HuDetector detector) {
  final testHand = hand.copy()..add(tile);
  return detector.isWinning(testHand);
}

/// Compute the possible chow melds (3 consecutive, sorted) that [hand] could
/// form by adding the discarded [tile].
List<List<Tile>> _chowMelds(Hand hand, Tile tile) {
  final suit = tile.suit;
  final n = tile.number;
  final result = <List<Tile>>[];

  // A chow can include the discarded tile as the low, middle, or high member.
  // patterns: (n-2,n-1,n), (n-1,n,n+1), (n,n+1,n+2)
  final candidates = [
    [n - 2, n - 1, n],
    [n - 1, n, n + 1],
    [n, n + 1, n + 2],
  ];

  // Build a quick set of held numbers in this suit.
  final heldNumbers = <int>{};
  for (final t in hand.concealed) {
    if (t.isSuit && t.suit == suit) heldNumbers.add(t.number);
  }

  for (final cand in candidates) {
    if (cand.any((v) => v < 1 || v > 9)) continue;
    // Need the two non-discarded numbers present in hand.
    final others = cand.where((v) => v != n).toList();
    if (others.every((v) => heldNumbers.contains(v))) {
      final meld =
          cand.map((v) => Tile.playTiles[_suitBase(suit) + (v - 1)]).toList();
      result.add(meld);
    }
  }
  return result;
}

int _suitBase(Suit s) {
  switch (s) {
    case Suit.manzu:
      return 0;
    case Suit.pinzu:
      return 9;
    case Suit.souzu:
      return 18;
  }
}

/// Can the hand declare a concealed kong (暗槓) of [tile]?
bool canDeclareKong(Hand hand, Tile tile) {
  return hand.countConcealed(tile) == 4;
}

/// Can the hand add a self-drawn [tile] to an existing melded pung (加槓)?
bool canAddKong(Hand hand, Tile tile) {
  if (tile.isFlower) return false;
  for (final m in hand.melds) {
    if (m.kind == MeldKind.pung && m.tiles.first == tile) {
      // The tile being added must be in the concealed area (just drawn).
      if (hand.hasConcealed(tile)) return true;
    }
  }
  return false;
}
