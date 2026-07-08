import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/game_session.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_session/player.dart';
import 'package:mahjong_session/view.dart';
import 'package:test/test.dart';

void main() {
  group('GameSession — replacePlayer', () {
    test('replacePlayer swaps the player at a seat', () async {
      final east = _FirstTileDiscarder(Seat.east);
      final south = _FirstTileDiscarder(Seat.south);
      final west = _ThrowingPlayer(Seat.west);
      final north = _FirstTileDiscarder(Seat.north);

      final session = GameSession(
        players: [east, south, west, north],
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 42,
      );

      session.onPlayerError = (seat, error) {
        if (seat == Seat.west) {
          return _FirstTileDiscarder(Seat.west);
        }
        return null;
      };

      final result = await session.runHand();

      expect(
          result.winType,
          anyOf(equals(WinType.draw), equals(WinType.selfDraw),
              equals(WinType.dealIn)));
    });

    test('replacePlayer throws on seat mismatch', () {
      final players = Seat.values.map((s) => _FirstTileDiscarder(s)).toList();
      final session = GameSession(
        players: players,
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 42,
      );

      expect(
        () => session.replacePlayer(Seat.east, _FirstTileDiscarder(Seat.south)),
        throwsStateError,
      );
    });

    test('onPlayerError null callback rethrows the error', () async {
      final east = _FirstTileDiscarder(Seat.east);
      final south = _FirstTileDiscarder(Seat.south);
      final west = _ThrowingPlayer(Seat.west);
      final north = _FirstTileDiscarder(Seat.north);

      final session = GameSession(
        players: [east, south, west, north],
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 42,
      );

      expect(
        session.runHand(),
        throwsA(isA<StateError>()),
      );
    });

    test('replacement player receives subsequent notify events', () async {
      final east = _FirstTileDiscarder(Seat.east);
      final south = _FirstTileDiscarder(Seat.south);
      final west = _ThrowingPlayer(Seat.west);
      final north = _FirstTileDiscarder(Seat.north);

      final replacement = _EventTrackingBot(Seat.west);

      final session = GameSession(
        players: [east, south, west, north],
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 42,
      );

      session.onPlayerError = (seat, error) {
        if (seat == Seat.west) return replacement;
        return null;
      };

      await session.runHand();

      expect(replacement.events, isNotEmpty);
      expect(replacement.events.whereType<HandEnded>(), isNotEmpty);
    });

    test('claim window error triggers replacement and retry', () async {
      final east = _FirstTileDiscarder(Seat.east);
      final south = _ClaimThrowingPlayer(Seat.south);
      final west = _FirstTileDiscarder(Seat.west);
      final north = _FirstTileDiscarder(Seat.north);

      final session = GameSession(
        players: [east, south, west, north],
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 42,
      );

      session.onPlayerError = (seat, error) {
        if (seat == Seat.south) return _FirstTileDiscarder(Seat.south);
        return null;
      };

      final result = await session.runHand();

      expect(
          result.winType,
          anyOf(equals(WinType.draw), equals(WinType.selfDraw),
              equals(WinType.dealIn)));
    });
  });
}

class _FirstTileDiscarder implements Player {
  @override
  final Seat seat;
  _FirstTileDiscarder(this.seat);

  @override
  Future<Action> requestAction(View view) async {
    if (view.isClaimWindow) {
      if (view.claims != null && view.claims!.canHu) return const Hu();
      return const Pass();
    }
    if (const HuDetector().isWinning(view.hand)) return const Hu();
    if (view.concealed.isEmpty) return const Pass();
    return Discard(view.concealed.first);
  }

  @override
  void notify(GameEvent event) {}
}

class _ThrowingPlayer implements Player {
  @override
  final Seat seat;
  _ThrowingPlayer(this.seat);

  @override
  Future<Action> requestAction(View view) async {
    throw StateError('Player $seat is gone');
  }

  @override
  void notify(GameEvent event) {}
}

class _ClaimThrowingPlayer implements Player {
  @override
  final Seat seat;
  _ClaimThrowingPlayer(this.seat);

  @override
  Future<Action> requestAction(View view) async {
    if (view.isClaimWindow) {
      throw StateError('Player $seat disconnected during claim');
    }
    if (const HuDetector().isWinning(view.hand)) return const Hu();
    if (view.concealed.isEmpty) return const Pass();
    return Discard(view.concealed.first);
  }

  @override
  void notify(GameEvent event) {}
}

class _EventTrackingBot implements Player {
  @override
  final Seat seat;
  final List<GameEvent> events = [];
  _EventTrackingBot(this.seat);

  @override
  Future<Action> requestAction(View view) async {
    if (view.isClaimWindow) {
      if (view.claims != null && view.claims!.canHu) return const Hu();
      return const Pass();
    }
    if (const HuDetector().isWinning(view.hand)) return const Hu();
    if (view.concealed.isEmpty) return const Pass();
    return Discard(view.concealed.first);
  }

  @override
  void notify(GameEvent event) {
    events.add(event);
  }
}
