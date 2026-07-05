import 'dart:convert';
import 'dart:io';

import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/hand_result.dart';
import 'package:mahjong_session/view.dart';
import 'package:mahjong_cli/cli_io.dart';
import 'package:test/test.dart';

void main() {
  group('cli_io', () {
    test('promptAction: discard by number returns Discard', () async {
      final view = _makeView(concealed: [Tile.man1, Tile.man3, Tile.pin5]);
      final stdin = _PipedStdin(['0']);
      final stdout = _PipedStdout();

      final action = await promptAction(view, Seat.east, stdin, stdout);

      expect(action, isA<Discard>());
      expect((action as Discard).tile, Tile.man1);
    });

    test('promptAction: claim window pass returns Pass', () async {
      final view = _makeView(
        concealed: [Tile.man1, Tile.man2, Tile.man3],
        isClaimWindow: true,
        lastDiscard: Tile.man5,
        discarder: Seat.south,
        claims: const ClaimOptions(
          canChow: false,
          chowMelds: [],
          canPung: true,
          canKong: false,
          canHu: false,
        ),
      );
      final stdin = _PipedStdin(['s']);
      final stdout = _PipedStdout();

      final action = await promptAction(view, Seat.east, stdin, stdout);

      expect(action, isA<Pass>());
    });

    test('promptAction: claim pung returns ClaimPung', () async {
      final view = _makeView(
        concealed: [Tile.zhong, Tile.zhong, Tile.man3],
        isClaimWindow: true,
        lastDiscard: Tile.zhong,
        discarder: Seat.south,
        claims: const ClaimOptions(
          canChow: false,
          chowMelds: [],
          canPung: true,
          canKong: false,
          canHu: false,
        ),
      );
      final stdin = _PipedStdin(['p']);
      final stdout = _PipedStdout();

      final action = await promptAction(view, Seat.east, stdin, stdout);

      expect(action, isA<ClaimPung>());
      expect((action as ClaimPung).tile, Tile.zhong);
    });

    test('promptAction: claim chow by index returns ClaimChow', () async {
      final view = _makeView(
        concealed: [Tile.man1, Tile.man2, Tile.man4],
        isClaimWindow: true,
        lastDiscard: Tile.man3,
        discarder: Seat.south,
        claims: const ClaimOptions(
          canChow: true,
          chowMelds: [
            [Tile.man1, Tile.man2, Tile.man3]
          ],
          canPung: false,
          canKong: false,
          canHu: false,
        ),
      );
      final stdin = _PipedStdin(['c0']);
      final stdout = _PipedStdout();

      final action = await promptAction(view, Seat.east, stdin, stdout);

      expect(action, isA<ClaimChow>());
      expect((action as ClaimChow).tile, Tile.man3);
      expect(action.meld, [Tile.man1, Tile.man2, Tile.man3]);
    });

    test('promptAction: hu on winning hand returns Hu', () async {
      final view = _makeView(
        concealed: [
          Tile.man1,
          Tile.man2,
          Tile.man3,
          Tile.man4,
          Tile.man5,
          Tile.man6,
          Tile.pin1,
          Tile.pin2,
          Tile.pin3,
          Tile.sou1,
          Tile.sou2,
          Tile.sou3,
          Tile.east,
          Tile.east,
          Tile.east,
          Tile.zhong,
          Tile.zhong,
        ],
        isMyTurn: true,
        lastDrawnTile: Tile.zhong,
      );
      final stdin = _PipedStdin(['h']);
      final stdout = _PipedStdout();

      final action = await promptAction(view, Seat.east, stdin, stdout);

      expect(action, isA<Hu>());
    });

    test('printEvent: HandStarted prints header', () {
      final stdout = _PipedStdout();
      printEvent(
        HandStarted(Seat.east, 2),
        Seat.east,
        stdout,
      );
      final output = stdout.toString();
      expect(output, contains('Hand started'));
      expect(output, contains('Dealer: Seat.east'));
      expect(output, contains('連莊: 2'));
    });

    test('printEvent: Discarded by opponent prints discard', () {
      final stdout = _PipedStdout();
      printEvent(
        Discarded(Seat.south, Tile.man5),
        Seat.east,
        stdout,
      );
      final output = stdout.toString();
      expect(output, contains('south discarded m5'));
    });

    test('printEvent: Discarded by self is suppressed', () {
      final stdout = _PipedStdout();
      printEvent(
        Discarded(Seat.east, Tile.man5),
        Seat.east,
        stdout,
      );
      expect(stdout.toString(), '');
    });

    test('printEvent: HandEnded prints result', () {
      final stdout = _PipedStdout();
      printEvent(
        HandEnded(HandResult(
          winner: Seat.east,
          winType: WinType.selfDraw,
          scoreResult: ScoreResult(
            taiBreakdown: {'自摸': 1},
            totalTai: 1,
            payments: {
              Seat.east: 3,
              Seat.south: -1,
              Seat.west: -1,
              Seat.north: -1,
            },
          ),
          nextDealer: Seat.east,
          nextLianZhuangTai: 1,
        )),
        Seat.east,
        stdout,
      );
      final output = stdout.toString();
      expect(output, contains('Hand Result'));
    });
  });
}

View _makeView({
  List<Tile> concealed = const [],
  List<Meld> melds = const [],
  List<Tile> flowers = const [],
  bool isClaimWindow = false,
  bool isMyTurn = false,
  Tile? lastDiscard,
  Seat? discarder,
  ClaimOptions? claims,
  Seat seat = Seat.east,
  Seat currentTurn = Seat.east,
  Tile? lastDrawnTile,
}) {
  return View(
    seat: seat,
    concealed: concealed,
    melds: melds,
    flowers: flowers,
    discards: {
      Seat.east: [],
      Seat.south: [],
      Seat.west: [],
      Seat.north: [],
    },
    allMelds: {
      Seat.east: [],
      Seat.south: [],
      Seat.west: [],
      Seat.north: [],
    },
    wallRemaining: 60,
    currentTurn: currentTurn,
    lastDiscard: lastDiscard,
    discarder: discarder,
    claims: claims,
    lastDrawnTile: lastDrawnTile,
    isMyTurn: isMyTurn,
    isClaimWindow: isClaimWindow,
  );
}

class _PipedStdin implements Stdin {
  final List<String> _lines;
  int _index = 0;

  _PipedStdin(this._lines);

  @override
  String? readLineSync(
      {Encoding encoding = utf8, bool retainNewlines = false}) {
    if (_index < _lines.length) {
      return _lines[_index++];
    }
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PipedStdout implements IOSink {
  final StringBuffer _buf = StringBuffer();

  @override
  void write(Object? obj) => _buf.write(obj);

  @override
  void writeln([Object? obj = '']) => _buf.writeln(obj);

  @override
  String toString() => _buf.toString();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
