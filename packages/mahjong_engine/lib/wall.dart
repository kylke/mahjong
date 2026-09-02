import 'dart:math' show Random;

import 'package:mahjong_engine/tiles.dart';

/// A seedable pseudo-random number generator.
///
/// The only source of entropy in the engine. Wraps [dart:math.Random] with
/// a fixed seed so games are reproducible. Tests must always pass a fixed
/// seed; app code may pass a random seed for live play.
class Rng {
  final Random _r;
  Rng(int seed) : _r = Random(seed);

  int nextInt(int max) => _r.nextInt(max);
  double nextDouble() => _r.nextDouble();
}

/// The tile wall, including the live wall and the dead wall (海底).
///
/// Standard Taiwanese wall:
///   - 144 tiles total (4 copies of each of 34 play tiles + 8 flowers).
///   - The last 16 tiles form the dead wall (used for flower/kong replacements).
///   - The remaining 128 tiles are the live wall (drawn from in normal play).
///
/// The wall is shuffled with a seeded [Rng] so deals are deterministic.
class Wall {
  final List<Tile> _live;
  final List<Tile> _dead;

  /// Number of tiles reserved as the dead wall.
  static const int deadWallSize = 16;

  /// Build a fresh shuffled wall.
  factory Wall(Rng rng) {
    final tiles = <Tile>[];
    for (final kind in Tile.playTiles) {
      for (var i = 0; i < 4; i++) {
        tiles.add(kind);
      }
    }
    for (final kind in Tile.flowerTiles) {
      tiles.add(kind);
    }
    // Fisher-Yates shuffle with the seeded rng.
    for (var i = tiles.length - 1; i > 0; i--) {
      final j = rng.nextInt(i + 1);
      final tmp = tiles[i];
      tiles[i] = tiles[j];
      tiles[j] = tmp;
    }
    if (tiles.length < deadWallSize) {
      throw StateError(
          'Wall has only ${tiles.length} tiles, need at least $deadWallSize for the dead wall');
    }
    final dead = tiles.sublist(tiles.length - deadWallSize);
    final live = tiles.sublist(0, tiles.length - deadWallSize);
    return Wall._(live, dead);
  }

  Wall._(this._live, this._dead);

  /// Number of tiles remaining in the live wall.
  int get remaining => _live.length;

  /// Number of tiles remaining in the dead wall.
  int get deadRemaining => _dead.length;

  /// Draw one tile from the live wall. Throws if empty.
  Tile draw() {
    if (_live.isEmpty) {
      throw StateError('Live wall exhausted');
    }
    return _live.removeLast();
  }

  /// Draw one tile from the dead wall (for flower/kong replacement).
  /// The final tile of the dead wall is permanently reserved and never drawn,
  /// so the wall throws when only 1 tile remains.
  Tile drawDead() {
    if (_dead.length <= 1) {
      throw StateError('Dead wall exhausted');
    }
    return _dead.removeLast();
  }

  /// Whether the live wall is exhausted (only the dead wall remains).
  /// A hand with no live draws left and no winner is a 流局 (draw).
  bool get isExhausted => _live.isEmpty;

  /// Total tiles left (live + dead).
  int get totalRemaining => _live.length + _dead.length;
}
