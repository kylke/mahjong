import 'package:mahjong_engine/tiles.dart';

/// Variant of a kong / 槓子.
enum KongVariant {
  concealed, // 暗槓 — all 4 held, revealed but kept as a concealed set
  melded, // 大明槓 — 3 held + 1 claimed from discard
  added, // 加槓 — existing melded pung + 1 self-drawn
}

/// The union of all actions a player may take.
///
/// Defined in the engine so every upper layer (session, bots, net) shares
/// one vocabulary. See `conventions.md` § Action vocabulary.
sealed class Action {
  const Action();

  /// Short tag used in serialization and logs.
  String get tag;
}

class Draw extends Action {
  const Draw();
  @override
  String get tag => 'Draw';
  @override
  String toString() => 'Draw';
  @override
  bool operator ==(Object other) => other is Draw;
  @override
  int get hashCode => tag.hashCode;
}

class Discard extends Action {
  final Tile tile;
  const Discard(this.tile);
  @override
  String get tag => 'Discard';
  @override
  String toString() => 'Discard($tile)';
  @override
  bool operator ==(Object other) => other is Discard && tile == other.tile;
  @override
  int get hashCode => Object.hash(tag, tile);
}

class ClaimChow extends Action {
  /// The claimed discard tile.
  final Tile tile;

  /// The three tiles forming the chow, including [tile]. In sorted order.
  final List<Tile> meld;
  ClaimChow(this.tile, List<Tile> meld)
      : meld = List.unmodifiable(List.of(meld));
  @override
  String get tag => 'ClaimChow';
  @override
  String toString() => 'ClaimChow($tile, $meld)';
  @override
  bool operator ==(Object other) =>
      other is ClaimChow && tile == other.tile && _listEq(meld, other.meld);
  @override
  int get hashCode => Object.hash(tag, tile, Object.hashAll(meld));
  static bool _listEq(List<Tile> a, List<Tile> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

class ClaimPung extends Action {
  final Tile tile;
  const ClaimPung(this.tile);
  @override
  String get tag => 'ClaimPung';
  @override
  String toString() => 'ClaimPung($tile)';
  @override
  bool operator ==(Object other) => other is ClaimPung && tile == other.tile;
  @override
  int get hashCode => Object.hash(tag, tile);
}

/// Claim a kong from another player's discard (大明槓).
class ClaimKong extends Action {
  final Tile tile;
  const ClaimKong(this.tile);
  @override
  String get tag => 'ClaimKong';
  @override
  String toString() => 'ClaimKong($tile)';
  @override
  bool operator ==(Object other) => other is ClaimKong && tile == other.tile;
  @override
  int get hashCode => Object.hash(tag, tile);
}

/// Declare a concealed kong (暗槓) from one's own hand.
class DeclareKong extends Action {
  final Tile tile;
  const DeclareKong(this.tile);
  @override
  String get tag => 'DeclareKong';
  @override
  String toString() => 'DeclareKong($tile)';
  @override
  bool operator ==(Object other) => other is DeclareKong && tile == other.tile;
  @override
  int get hashCode => Object.hash(tag, tile);
}

/// Add a self-drawn tile to an existing melded pung to form a kong (加槓).
class AddKong extends Action {
  final Tile tile;
  const AddKong(this.tile);
  @override
  String get tag => 'AddKong';
  @override
  String toString() => 'AddKong($tile)';
  @override
  bool operator ==(Object other) => other is AddKong && tile == other.tile;
  @override
  int get hashCode => Object.hash(tag, tile);
}

class Hu extends Action {
  const Hu();
  @override
  String get tag => 'Hu';
  @override
  String toString() => 'Hu';
  @override
  bool operator ==(Object other) => other is Hu;
  @override
  int get hashCode => tag.hashCode;
}

class Pass extends Action {
  const Pass();
  @override
  String get tag => 'Pass';
  @override
  String toString() => 'Pass';
  @override
  bool operator ==(Object other) => other is Pass;
  @override
  int get hashCode => tag.hashCode;
}
