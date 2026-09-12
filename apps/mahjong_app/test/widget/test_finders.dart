import 'package:flutter_test/flutter_test.dart';
import 'package:mahjong_engine/tiles.dart';

import 'package:mahjong_app/ui/tile_image.dart';

/// Finds every rendered [TileImage] for [tile] — robust against the same
/// tile kind appearing multiple times (hand copies, melds, discards).
Finder tileImage(Tile tile) =>
    find.byWidgetPredicate((w) => w is TileImage && w.tile == tile);
