import 'dart:convert';
import 'dart:io';

import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/rules_engine.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:test/test.dart';

/// Golden fixture schema (see test/e2e/golden/*.json).
class GoldenFixture {
  final String name;
  final String description;
  final int seed;
  final Seat dealerSeat;
  final Seat winnerSeat;
  final WinType winType;
  final Seat? discarderSeat;
  final int lianZhuangTai;
  final _HandSpec hand;
  final String winningTile;
  final _ExpectedSpec expected;

  GoldenFixture(this.name, this.description, this.seed, this.dealerSeat,
      this.winnerSeat, this.winType, this.discarderSeat, this.lianZhuangTai,
      this.hand, this.winningTile, this.expected);

  factory GoldenFixture.fromJson(Map<String, dynamic> json) {
    final handJson = json['hand'] as Map<String, dynamic>;
    final expJson = json['expected'] as Map<String, dynamic>;
    return GoldenFixture(
      json['name'] as String,
      json['description'] as String,
      json['seed'] as int,
      Seat.values.byName(json['dealerSeat'] as String),
      Seat.values.byName(json['winnerSeat'] as String),
      WinType.values.byName(json['winType'] as String),
      json['discarderSeat'] == null
          ? null
          : Seat.values.byName(json['discarderSeat'] as String),
      json['lianZhuangTai'] as int,
      _HandSpec.fromJson(handJson),
      json['winningTile'] as String,
      _ExpectedSpec.fromJson(expJson),
    );
  }
}

class _HandSpec {
  final List<String> concealed;
  final List<_MeldSpec> melds;
  final List<String> flowers;

  _HandSpec(this.concealed, this.melds, this.flowers);

  factory _HandSpec.fromJson(Map<String, dynamic> json) {
    final melds = (json['melds'] as List)
        .map((m) => _MeldSpec.fromJson(m as Map<String, dynamic>))
        .toList();
    final concealed = (json['concealed'] as List).cast<String>();
    final flowers = (json['flowers'] as List).cast<String>();
    return _HandSpec(concealed, melds, flowers);
  }

  Hand toHand(Seat seat) {
    return Hand(seat,
        concealed: concealed.map(Tile.byShortName).toList(),
        melds: melds.map((m) => m.toMeld()).toList(),
        flowers: flowers.map(Tile.byShortName).toList());
  }
}

class _MeldSpec {
  final String kind; // "pung" | "kong"
  final String tile;
  final bool concealed;
  final String? variant; // for kong: "concealed" | "melded" | "added"

  _MeldSpec(this.kind, this.tile, this.concealed, this.variant);

  factory _MeldSpec.fromJson(Map<String, dynamic> json) {
    return _MeldSpec(
      json['kind'] as String,
      json['tile'] as String,
      (json['concealed'] as bool?) ?? false,
      json['variant'] as String?,
    );
  }

  Meld toMeld() {
    final t = Tile.byShortName(tile);
    switch (kind) {
      case 'pung':
        return Meld.pung(t, concealed: concealed);
      case 'kong':
        final v = KongVariant.values.byName(variant!);
        return Meld.kong(t, v);
      default:
        throw ArgumentError('Unknown meld kind: $kind');
    }
  }
}

class _ExpectedSpec {
  final bool isWinning;
  final String? pair;
  final int? meldCount;
  final Map<String, int> taiBreakdown;
  final int totalTai;
  final Map<String, int> payments;

  _ExpectedSpec(this.isWinning, this.pair, this.meldCount, this.taiBreakdown,
      this.totalTai, this.payments);

  factory _ExpectedSpec.fromJson(Map<String, dynamic> json) {
    final breakdown = (json['taiBreakdown'] as Map).cast<String, int>();
    final payments = (json['payments'] as Map).cast<String, int>();
    return _ExpectedSpec(
      json['isWinning'] as bool,
      json['pair'] as String?,
      json['meldCount'] as int?,
      breakdown,
      json['totalTai'] as int,
      payments,
    );
  }
}

/// Load all golden fixtures from the golden/ directory.
List<GoldenFixture> _loadGoldens() {
  final dir = Directory('test/e2e/golden');
  if (!dir.existsSync()) {
    throw StateError('Golden fixture directory not found: ${dir.path}');
  }
  final files = dir.listSync()..sort((a, b) => a.path.compareTo(b.path));
  final fixtures = <GoldenFixture>[];
  for (final file in files) {
    if (file.path.endsWith('.json')) {
      final json =
          jsonDecode(File(file.path).readAsStringSync()) as Map<String, dynamic>;
      fixtures.add(GoldenFixture.fromJson(json));
    }
  }
  return fixtures;
}

void main() {
  final fixtures = _loadGoldens();
  if (fixtures.isEmpty) {
    throw StateError('No golden fixtures found in test/e2e/golden');
  }
  final huDetector = const HuDetector();
  const scorer = Scorer(base: 1);

  for (final fx in fixtures) {
    test('golden: ${fx.name}', () {
      // 1. Build the hand from the fixture.
      final hand = fx.hand.toHand(fx.winnerSeat);

      // 2. Add the winning tile (simulate the draw or claimed discard).
      final winningTile = Tile.byShortName(fx.winningTile);
      final handWithWin = hand.copy()..add(winningTile);

      // 3. Run hu detection on the 17-tile hand.
      final decomps = huDetector.decompositions(handWithWin);
      final isWinning = huDetector.isWinning(handWithWin);
      expect(isWinning, fx.expected.isWinning,
          reason: 'isWinning mismatch for ${fx.name}');

      if (!fx.expected.isWinning) return;

      // 4. Score the hand. For 七對 (seven pairs), there may be no standard
      // decomposition — the scorer handles that case.
      final decomp = decomps.isNotEmpty ? decomps.first : null;

      // 4a. Assert decomposition shape (only for standard decompositions).
      if (decomp != null) {
        expect(decomp.melds.length, fx.expected.meldCount,
            reason: 'meld count mismatch for ${fx.name}');
        if (fx.expected.pair != null) {
          expect(decomp.pair.tile.shortName, fx.expected.pair,
              reason: 'pair mismatch for ${fx.name}');
        }
      }

      // 5. Score the hand.
      final ctx = WinContext(
        winnerSeat: fx.winnerSeat,
        dealerSeat: fx.dealerSeat,
        winType: fx.winType,
        discarderSeat: fx.discarderSeat,
        lianZhuangTai: fx.lianZhuangTai,
        hand: handWithWin,
        decomposition: decomp,
      );
      final result = scorer.score(ctx);

      // 6. Assert tai breakdown.
      expect(result.taiBreakdown, fx.expected.taiBreakdown,
          reason: 'tai breakdown mismatch for ${fx.name}');

      // 7. Assert total tai (after cap).
      expect(result.totalTai, fx.expected.totalTai,
          reason: 'total tai mismatch for ${fx.name}');

      // 8. Assert per-seat payments.
      final actualPayments = <String, int>{};
      for (final s in Seat.values) {
        actualPayments[s.name] = result.payments[s]!;
      }
      expect(actualPayments, fx.expected.payments,
          reason: 'payments mismatch for ${fx.name}');

      // 9. Conservation: payments sum to zero.
      final sum = result.payments.values.fold(0, (s, v) => s + v);
      expect(sum, 0, reason: 'payments must sum to zero for ${fx.name}');
    });
  }

  test('all golden fixtures loaded', () {
    expect(fixtures.length, greaterThanOrEqualTo(3),
        reason: 'expected at least 3 golden fixtures');
  });
}