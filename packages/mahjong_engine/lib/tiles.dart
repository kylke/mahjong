import 'package:mahjong_engine/seat.dart';

/// A Mahjong tile. Value-equal, hashable, sortable.
///
/// 34 unique suit/honor types + 8 flower kinds = 42 distinct Tile identities.
/// Each identity represents a *kind*; there are 4 physical copies of each
/// suit/honor tile and 1 of each flower tile (144 total).
class Tile implements Comparable<Tile> {
  const Tile._(this.id, this._shortName, this._displayName);

  /// Stable integer id in the range 0..41. Used for serialization and tests.
  final int id;

  final String _shortName;
  final String _displayName;

  String get shortName => _shortName;
  String get displayName => _displayName;

  @override
  int get hashCode => id;

  @override
  bool operator ==(Object other) => other is Tile && other.id == id;

  @override
  int compareTo(Tile other) => id - other.id;

  @override
  String toString() => _shortName;

  // ---- Suit tiles (數牌) -------------------------------------------------

  /// 萬子 (Characters) 1..9
  static const man1 = Tile._(0, 'm1', '一萬');
  static const man2 = Tile._(1, 'm2', '二萬');
  static const man3 = Tile._(2, 'm3', '三萬');
  static const man4 = Tile._(3, 'm4', '四萬');
  static const man5 = Tile._(4, 'm5', '五萬');
  static const man6 = Tile._(5, 'm6', '六萬');
  static const man7 = Tile._(6, 'm7', '七萬');
  static const man8 = Tile._(7, 'm8', '八萬');
  static const man9 = Tile._(8, 'm9', '九萬');

  /// 筒子 (Dots) 1..9
  static const pin1 = Tile._(9, 'p1', '一筒');
  static const pin2 = Tile._(10, 'p2', '二筒');
  static const pin3 = Tile._(11, 'p3', '三筒');
  static const pin4 = Tile._(12, 'p4', '四筒');
  static const pin5 = Tile._(13, 'p5', '五筒');
  static const pin6 = Tile._(14, 'p6', '六筒');
  static const pin7 = Tile._(15, 'p7', '七筒');
  static const pin8 = Tile._(16, 'p8', '八筒');
  static const pin9 = Tile._(17, 'p9', '九筒');

  /// 條子 (Bamboo) 1..9
  static const sou1 = Tile._(18, 's1', '一條');
  static const sou2 = Tile._(19, 's2', '二條');
  static const sou3 = Tile._(20, 's3', '三條');
  static const sou4 = Tile._(21, 's4', '四條');
  static const sou5 = Tile._(22, 's5', '五條');
  static const sou6 = Tile._(23, 's6', '六條');
  static const sou7 = Tile._(24, 's7', '七條');
  static const sou8 = Tile._(25, 's8', '八條');
  static const sou9 = Tile._(26, 's9', '九條');

  // ---- Honor tiles (字牌) ------------------------------------------------

  /// 風牌 (Winds)
  static const east = Tile._(27, 'E', '東');
  static const south = Tile._(28, 'S', '南');
  static const west = Tile._(29, 'W', '西');
  static const north = Tile._(30, 'N', '北');

  /// 三元牌 (Dragons)
  static const zhong = Tile._(31, '中', '中');
  static const fa = Tile._(32, '發', '發');
  static const bai = Tile._(33, '白', '白');

  // ---- Bonus tiles (花牌) -----------------------------------------------

  /// 春夏秋冬 (Seasons / 季牌)
  static const spring = Tile._(34, 'f春', '春');
  static const summer = Tile._(35, 'f夏', '夏');
  static const autumn = Tile._(36, 'f秋', '秋');
  static const winter = Tile._(37, 'f冬', '冬');

  /// 梅蘭竹菊 (Flowers / 花牌)
  static const plum = Tile._(38, 's梅', '梅');
  static const orchid = Tile._(39, 's蘭', '蘭');
  static const bamboo = Tile._(40, 's竹', '竹');
  static const chrysanthemum = Tile._(41, 's菊', '菊');

  // ---- Classification ----------------------------------------------------

  /// All 34 suit/honor tile kinds in id order.
  static const List<Tile> playTiles = [
    man1,
    man2,
    man3,
    man4,
    man5,
    man6,
    man7,
    man8,
    man9,
    pin1,
    pin2,
    pin3,
    pin4,
    pin5,
    pin6,
    pin7,
    pin8,
    pin9,
    sou1,
    sou2,
    sou3,
    sou4,
    sou5,
    sou6,
    sou7,
    sou8,
    sou9,
    east,
    south,
    west,
    north,
    zhong,
    fa,
    bai,
  ];

  /// All 8 flower/season tile kinds in id order.
  static const List<Tile> flowerTiles = [
    spring,
    summer,
    autumn,
    winter,
    plum,
    orchid,
    bamboo,
    chrysanthemum,
  ];

  /// All 42 tile kinds.
  static const List<Tile> allKinds = [...playTiles, ...flowerTiles];

  /// Lookup by id.
  static Tile byId(int id) {
    if (id < 0 || id >= allKinds.length) {
      throw RangeError.range(id, 0, allKinds.length - 1, 'id');
    }
    return allKinds[id];
  }

  /// Parse a short name back to a Tile. Throws if unknown.
  static Tile byShortName(String name) {
    for (final t in allKinds) {
      if (t._shortName == name) return t;
    }
    throw ArgumentError.value(name, 'name', 'Unknown tile short name');
  }

  // ---- Properties --------------------------------------------------------

  bool get isFlower => id >= 34;
  bool get isPlayTile => id < 34;

  bool get isSuit => id < 27;
  bool get isHonor => id >= 27 && id < 34;
  bool get isWind => id >= 27 && id < 31;
  bool get isDragon => id >= 31 && id < 34;

  /// The [Suit] of a suit tile. Throws for honors/flowers.
  Suit get suit {
    if (id <= 8) return Suit.manzu;
    if (id <= 17) return Suit.pinzu;
    if (id <= 26) return Suit.souzu;
    throw StateError('Tile $this has no suit');
  }

  /// The number 1..9 of a suit tile. Throws for honors/flowers.
  int get number {
    if (!isSuit) throw StateError('Tile $this has no number');
    return (id % 9) + 1;
  }

  /// The [Honor] of an honor tile. Throws for suit/flower tiles.
  Honor get honor {
    if (!isHonor) throw StateError('Tile $this is not an honor');
    return Honor.values[id - 27];
  }

  /// Seat-wind match: this wind tile matches the given seat wind.
  bool matchesSeat(Seat seat) {
    if (this == east) return seat == Seat.east;
    if (this == south) return seat == Seat.south;
    if (this == west) return seat == Seat.west;
    if (this == north) return seat == Seat.north;
    return false;
  }

  /// Flower/season seat match: the flower or season corresponds to the given
  /// seat wind.
  /// 春 (spring) / 梅 (plum)    -> east
  /// 夏 (summer) / 蘭 (orchid)  -> south
  /// 秋 (autumn) / 菊 (chrysanthemum) -> west
  /// 冬 (winter) / 竹 (bamboo)  -> north
  bool flowerMatchesSeat(Seat seat) {
    switch (this) {
      case spring:
        return seat == Seat.east;
      case summer:
        return seat == Seat.south;
      case autumn:
        return seat == Seat.west;
      case winter:
        return seat == Seat.north;
      case plum:
        return seat == Seat.east;
      case orchid:
        return seat == Seat.south;
      case chrysanthemum:
        return seat == Seat.west;
      case bamboo:
        return seat == Seat.north;
      default:
        return false;
    }
  }
}

/// The three suits / 花色.
enum Suit { manzu, pinzu, souzu }

/// The seven honor tiles / 字牌.
enum Honor {
  east, // 東
  south, // 南
  west, // 西
  north, // 北
  zhong, // 中
  fa, // 發
  bai, // 白
}
