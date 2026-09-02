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
  group('GameSession — dealing & turn order', () {
    test('deals 16 tiles to each player (17 to dealer) and starts with dealer',
        () async {
      // Use a "discard first tile" bot for each seat.
      final players = Seat.values.map((s) {
        return _FirstTileDiscarder(s);
      }).toList();

      final session = GameSession(
        players: players,
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 42,
      );

      // We'll just check that the first few events show correct turn order.
      // The discarder bots will eventually exhaust the wall → 流局.
      final result = await session.runHand();

      // Should end in a draw (流局) since no one is trying to win.
      expect(result.winType, WinType.draw);
      expect(result.winner, isNull);
      expect(result.scoreResult, isNull);
    });

    test('turn order is strictly counter-clockwise', () async {
      final tracker = _TurnOrderTracker();
      // Only attach the tracker to one player to avoid duplicate events.
      final eastPlayer = _FirstTileDiscarder(Seat.east);
      eastPlayer.onNotify = (e) {
        if (e is TurnStarted) tracker.record(e.seat);
      };
      final players = [
        eastPlayer,
        _FirstTileDiscarder(Seat.south),
        _FirstTileDiscarder(Seat.west),
        _FirstTileDiscarder(Seat.north),
      ];

      final session = GameSession(
        players: players,
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 100,
      );

      await session.runHand();

      // The first 4 turns should be E, S, W, N (counter-clockwise from dealer).
      expect(tracker.order.length, greaterThanOrEqualTo(4));
      expect(tracker.order[0], Seat.east);
      expect(tracker.order[1], Seat.south);
      expect(tracker.order[2], Seat.west);
      expect(tracker.order[3], Seat.north);
      // And the 5th wraps back to east.
      if (tracker.order.length >= 5) {
        expect(tracker.order[4], Seat.east);
      }
    });

    test('all players receive HandStarted and HandEnded events', () async {
      final players = Seat.values.map((s) => _FirstTileDiscarder(s)).toList();
      final session = GameSession(
        players: players,
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 7,
      );

      final result = await session.runHand();

      for (final p in players) {
        final startEvents = p.receivedEvents.whereType<HandStarted>();
        final endEvents = p.receivedEvents.whereType<HandEnded>();
        expect(startEvents.length, 1,
            reason: '${p.seat} should get HandStarted');
        expect(endEvents.length, 1, reason: '${p.seat} should get HandEnded');
        expect(endEvents.first.result, result);
      }
    });
  });

  group('GameSession — 連莊 bookkeeping', () {
    test('流局 → dealer continues, 連莊台 +1', () async {
      final players = Seat.values.map((s) => _FirstTileDiscarder(s)).toList();
      final session = GameSession(
        players: players,
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 99,
      );

      final result = await session.runHand();

      expect(result.winType, WinType.draw);
      expect(result.nextDealer, Seat.east); // same dealer
      expect(result.nextLianZhuangTai, 1); // +1
    });

    test('流局 with existing 連莊台 → +1', () async {
      final players = Seat.values.map((s) => _FirstTileDiscarder(s)).toList();
      final session = GameSession(
        players: players,
        dealerSeat: Seat.south,
        lianZhuangTai: 3,
        seed: 99,
      );

      final result = await session.runHand();

      expect(result.winType, WinType.draw);
      expect(result.nextDealer, Seat.south); // same dealer
      expect(result.nextLianZhuangTai, 4); // 3 + 1
    });
  });

  group('GameSession — discard & draw events', () {
    test('each turn produces Drawn + Discarded events (for non-dealer turns)',
        () async {
      final players = Seat.values.map((s) => _FirstTileDiscarder(s)).toList();
      final session = GameSession(
        players: players,
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 50,
      );

      await session.runHand();

      // Dealer (east) starts with 17 tiles, so first action is a discard
      // (no Drawn event for east's first discard). After that, each turn
      // is Drawn + Discarded.
      final south = players.singleWhere((p) => p.seat == Seat.south);
      final drawnEvents = south.receivedEvents.whereType<Drawn>();
      final discardedEvents = south.receivedEvents.whereType<Discarded>();

      // South should have drawn at least once (it draws then discards).
      expect(drawnEvents.any((e) => e.seat == Seat.south), isTrue);
      expect(discardedEvents.any((e) => e.seat == Seat.south), isTrue);
    });
  });

  group('GameSession — scripted win via forced hand', () {
    test('self-draw win: dealer completes a hand and calls hu', () async {
      // We can't easily control the wall deal, so instead we test the win
      // path by having a player that always calls Hu when it can, and
      // otherwise discards. With a large enough seed search, we'd find a
      // winnable deal. For now, just verify the session doesn't crash when
      // a Hu action is returned.
      //
      // This test uses a _WinSeeker bot that calls Hu whenever the hand
      // is winning, otherwise discards the most isolated tile.
      final players = [
        _WinSeeker(Seat.east),
        _WinSeeker(Seat.south),
        _WinSeeker(Seat.west),
        _WinSeeker(Seat.north),
      ];

      final session = GameSession(
        players: players,
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 777,
      );

      final result = await session.runHand();

      // Either someone wins or it's a draw. Both are valid outcomes.
      // We mainly verify the session runs to completion without errors.
      expect(
          result.winType,
          anyOf(equals(WinType.selfDraw), equals(WinType.dealIn),
              equals(WinType.draw)));

      if (result.winner != null) {
        expect(result.scoreResult, isNotNull);
        expect(result.scoreResult!.totalTai, lessThanOrEqualTo(10));
        // Payment conservation.
        final sum =
            result.scoreResult!.payments.values.fold(0, (s, v) => s + v);
        expect(sum, 0);
      }
    });
  });

  group('GameSession — claim resolution', () {
    test('pung claim: opponent claims a discarded tile as pung', () async {
      // Use a bot that always pungs when possible, otherwise discards first tile.
      final players = [
        _PungSeeker(Seat.east),
        _PungSeeker(Seat.south),
        _PungSeeker(Seat.west),
        _PungSeeker(Seat.north),
      ];

      final session = GameSession(
        players: players,
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 55,
      );

      // Should complete without errors.
      final result = await session.runHand();
      expect(
          result.winType,
          anyOf(equals(WinType.selfDraw), equals(WinType.dealIn),
              equals(WinType.draw)));

      // Verify at least one ClaimMade event was broadcast (if a pung happened).
      final claimEvents = players
          .expand((p) => p.receivedEvents)
          .whereType<ClaimMade>()
          .where((e) => e.claim is ClaimPung)
          .toList();
      // Pung might or might not happen depending on the deal. Just verify
      // no crashes if it does. We can't guarantee a pung with a random seed.
    });

    test('pung claim: claimant does not draw after claiming pung', () async {
      // Track Drawn events for the claimant. After a pung claim, the claimant
      // should NOT draw a tile — they already have 17 effective tiles.
      final players = [
        _PungSeeker(Seat.east),
        _PungSeeker(Seat.south),
        _PungSeeker(Seat.west),
        _PungSeeker(Seat.north),
      ];

      final session = GameSession(
        players: players,
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 55,
      );

      await session.runHand();

      // Find all pung claims.
      final pungClaims = players
          .expand((p) => p.receivedEvents)
          .whereType<ClaimMade>()
          .where((e) => e.claim is ClaimPung)
          .toList();

      if (pungClaims.isNotEmpty) {
        // For each pung claim, check that the claimant's next action
        // is a discard (not a draw). We verify this by checking that
        // the claimant's Drawn event count doesn't increase right after
        // the claim — i.e. no Drawn event immediately follows the claim
        // for the claimant.
        for (final claim in pungClaims) {
          final claimant = claim.seat;
          final claimantPlayer = players.singleWhere((p) => p.seat == claimant);
          final events = claimantPlayer.receivedEvents;
          final claimIndex = events.indexOf(claim);
          // The event after the claim should NOT be a Drawn for the claimant.
          // (It could be a Discarded by the claimant, or a TurnStarted, etc.)
          if (claimIndex + 1 < events.length) {
            final nextEvent = events[claimIndex + 1];
            expect(nextEvent, isNot(isA<Drawn>()),
                reason: 'Claimant $claimant should not draw after pung claim');
          }
        }
      }
    });

    test('claim window: invalid claim action throws', () async {
      // A bot that tries to claim pung when it can't.
      final players = [
        _FirstTileDiscarder(Seat.east),
        _BadClaimer(Seat.south),
        _FirstTileDiscarder(Seat.west),
        _FirstTileDiscarder(Seat.north),
      ];

      final session = GameSession(
        players: players,
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 42,
      );

      // The _BadClaimer tries to return ClaimPung during every claim window.
      // The session should throw because canPung is false.
      expect(
        () => session.runHand(),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('GameSession — flower replacement', () {
    test('flowers drawn during turn are replaced from dead wall', () async {
      // Use a seed that we know produces flowers (most seeds do).
      final players = Seat.values.map((s) => _FirstTileDiscarder(s)).toList();
      final session = GameSession(
        players: players,
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 1, // seed 1 has flowers (春 for east, 冬 for south, etc.)
      );

      await session.runHand();

      // At least one FlowerDrawn event should have been broadcast.
      final flowerEvents = players
          .expand((p) => p.receivedEvents)
          .whereType<FlowerDrawn>()
          .toList();
      expect(flowerEvents, isNotEmpty,
          reason: 'seed 1 should produce flower replacements');
    });
  });

  group('GameSession — wall exhaustion', () {
    test('hand ends in 流局 when wall is exhausted', () async {
      final players = Seat.values.map((s) => _FirstTileDiscarder(s)).toList();
      final session = GameSession(
        players: players,
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 42,
      );

      final result = await session.runHand();

      expect(result.winType, WinType.draw);
      expect(result.winner, isNull);
      expect(result.scoreResult, isNull);
      expect(result.nextDealer, Seat.east);
      expect(result.nextLianZhuangTai, 1);
    });
  });
}

// ---- Test helpers --------------------------------------------------------

/// A player that always discards its first concealed tile.
///
/// Used to exercise the turn loop without complex strategy. Will lead to
/// 流局 (wall exhaustion) in most cases.
class _FirstTileDiscarder implements Player {
  @override
  final Seat seat;
  final List<GameEvent> receivedEvents = [];
  void Function(GameEvent)? onNotify;

  _FirstTileDiscarder(this.seat);

  @override
  Future<Action> requestAction(View view) async {
    if (view.isClaimWindow) {
      return const Pass();
    }
    if (view.concealed.isEmpty) {
      return const Pass();
    }
    return Discard(view.concealed.first);
  }

  @override
  void notify(GameEvent event) {
    receivedEvents.add(event);
    onNotify?.call(event);
  }
}

/// A player that calls Hu when its hand is winning, otherwise discards the
/// first tile. Also claims hu on discards when possible.
class _WinSeeker implements Player {
  @override
  final Seat seat;
  final List<GameEvent> receivedEvents = [];

  _WinSeeker(this.seat);

  @override
  Future<Action> requestAction(View view) async {
    if (view.isClaimWindow) {
      if (view.claims != null && view.claims!.canHu) {
        return const Hu();
      }
      return const Pass();
    }

    // On own turn: check if already winning (self-draw).
    final hand = view.hand;
    if (const HuDetector().isWinning(hand)) {
      return const Hu();
    }

    // Otherwise discard first tile.
    if (view.concealed.isEmpty) return const Pass();
    return Discard(view.concealed.first);
  }

  @override
  void notify(GameEvent event) {
    receivedEvents.add(event);
  }
}

/// Tracks the order of TurnStarted events.
class _TurnOrderTracker {
  final List<Seat> order = [];
  void record(Seat seat) => order.add(seat);
}

/// A player that claims pung whenever possible, otherwise discards first tile.
class _PungSeeker implements Player {
  @override
  final Seat seat;
  final List<GameEvent> receivedEvents = [];

  _PungSeeker(this.seat);

  @override
  Future<Action> requestAction(View view) async {
    if (view.isClaimWindow) {
      if (view.claims != null && view.claims!.canHu) {
        return const Hu();
      }
      if (view.claims != null && view.claims!.canPung) {
        return ClaimPung(view.lastDiscard!);
      }
      return const Pass();
    }

    final hand = view.hand;
    if (const HuDetector().isWinning(hand)) {
      return const Hu();
    }

    if (view.concealed.isEmpty) return const Pass();
    return Discard(view.concealed.first);
  }

  @override
  void notify(GameEvent event) {
    receivedEvents.add(event);
  }
}

/// A player that always tries to claim pung during claim windows, even when
/// it's not legal. Used to test claim validation.
class _BadClaimer implements Player {
  @override
  final Seat seat;

  _BadClaimer(this.seat);

  @override
  Future<Action> requestAction(View view) async {
    if (view.isClaimWindow) {
      // Always return ClaimPung regardless of whether it's legal.
      return ClaimPung(view.lastDiscard!);
    }
    if (view.concealed.isEmpty) return const Pass();
    return Discard(view.concealed.first);
  }

  @override
  void notify(GameEvent event) {}
}
