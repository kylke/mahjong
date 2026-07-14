/// Turn-loop game session for Taiwanese Mahjong (Block 2).
library;

export 'events.dart';
export 'game_session.dart';
export 'hand_result.dart';
export 'player.dart';
export 'view.dart';

// Re-export key engine types that session consumers need.
export 'package:mahjong_engine/action.dart';
export 'package:mahjong_engine/claims.dart';
export 'package:mahjong_engine/hand.dart';
export 'package:mahjong_engine/hu.dart';
export 'package:mahjong_engine/scoring.dart';
export 'package:mahjong_engine/seat.dart';
export 'package:mahjong_engine/tiles.dart';
export 'package:mahjong_engine/wall.dart';
