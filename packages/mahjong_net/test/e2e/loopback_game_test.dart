import 'dart:async';
import 'dart:io';

import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/hand.dart';
import 'package:mahjong_engine/hu.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_net/client_transport.dart';
import 'package:mahjong_net/host_connection.dart';
import 'package:mahjong_net/host_server.dart';
import 'package:mahjong_net/protocol.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/game_session.dart';
import 'package:mahjong_session/player.dart';
import 'package:mahjong_session/view.dart';
import 'package:test/test.dart';

void main() {
  group('Loopback game', () {
    test('protocol round-trip: encode/decode all types', () {
      final view = View(
        seat: Seat.east,
        concealed: [Tile.man1, Tile.man2, Tile.man3],
        melds: [],
        flowers: [Tile.spring],
        discards: {
          Seat.east: [Tile.man9],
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
        currentTurn: Seat.east,
        lastDiscard: Tile.man9,
        discarder: Seat.east,
        lastDrawnTile: Tile.man3,
        isMyTurn: true,
        isClaimWindow: false,
      );

      final viewEvent = ViewEvent(view);
      final encoded = encode(viewEvent);
      final decoded = decodeServerEvent(encoded);
      expect(decoded, isA<ViewEvent>());
      final dv = (decoded as ViewEvent).view;
      expect(dv.seat, Seat.east);
      expect(dv.concealed, [Tile.man1, Tile.man2, Tile.man3]);
      expect(dv.flowers, [Tile.spring]);
      expect(dv.wallRemaining, 60);
      expect(dv.lastDrawnTile, Tile.man3);
      expect(dv.isMyTurn, isTrue);
    });

    test('protocol round-trip: action encode/decode', () {
      final actions = <Action>[
        const Draw(),
        Discard(Tile.man5),
        ClaimPung(Tile.zhong),
        ClaimKong(Tile.east),
        DeclareKong(Tile.fa),
        AddKong(Tile.bai),
        const Hu(),
        const Pass(),
        ClaimChow(Tile.man3, [Tile.man1, Tile.man2, Tile.man3]),
      ];

      for (final action in actions) {
        final msg = ActionMessage(action);
        final encoded = encodeClientAction(msg);
        final decoded = decodeClientAction(encoded);
        expect(decoded, isA<ActionMessage>());
        expect((decoded as ActionMessage).action, action);
      }
    });

    test('protocol round-trip: meld encode/decode via View', () {
      final melds = <Meld>[
        Meld.chow([Tile.man1, Tile.man2, Tile.man3]),
        Meld.pung(Tile.zhong, concealed: false),
        Meld.pung(Tile.east, concealed: true),
        Meld.kong(Tile.fa, KongVariant.concealed),
        Meld.kong(Tile.bai, KongVariant.melded),
        Meld.kong(Tile.north, KongVariant.added),
      ];

      final view = View(
        seat: Seat.east,
        concealed: [Tile.man5, Tile.man6],
        melds: melds,
        flowers: [],
        discards: {
          Seat.east: [],
          Seat.south: [],
          Seat.west: [],
          Seat.north: []
        },
        allMelds: {
          Seat.east: melds,
          Seat.south: [],
          Seat.west: [],
          Seat.north: []
        },
        wallRemaining: 50,
        currentTurn: Seat.east,
      );

      final encoded = encode(ViewEvent(view));
      final decoded = decodeServerEvent(encoded) as ViewEvent;
      final dv = decoded.view;

      expect(dv.melds.length, melds.length);
      for (var i = 0; i < melds.length; i++) {
        expect(dv.melds[i].kind, melds[i].kind, reason: 'kind mismatch at $i');
        expect(dv.melds[i].concealed, melds[i].concealed,
            reason: 'concealed mismatch at $i');
        expect(dv.melds[i].tiles, melds[i].tiles,
            reason: 'tiles mismatch at $i');
      }
      expect(dv.allMelds[Seat.east]!.length, melds.length);
    });

    test('HostServer + ClientTransport over loopback TCP', () async {
      final host = HostServer();
      await host.start(port: 0, address: InternetAddress.loopbackIPv4);
      expect(host.port, greaterThan(0));

      final client = ClientTransport();
      await client.connect('127.0.0.1', host.port);

      final connection = await host.onConnection.first;
      host.assignSeat(Seat.south, connection);

      final receivedEvents = <ServerEvent>[];
      final sub = client.events.listen(receivedEvents.add);

      host.sendTo(Seat.south, const RejectedEvent('test reason'));
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(receivedEvents.length, 1);
      expect(receivedEvents.first, isA<RejectedEvent>());
      expect((receivedEvents.first as RejectedEvent).reason, 'test reason');

      host.sendTo(Seat.south, const RejectedEvent('second'));
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(receivedEvents.length, 2);

      await sub.cancel();
      await client.close();
      await host.close();
    });

    test('full hand over loopback: 1 bot host + 3 remote scripted clients',
        () async {
      final host = HostServer();
      await host.start(port: 0, address: InternetAddress.loopbackIPv4);

      final sockets = <HostConnection>[];
      host.onConnection.listen(sockets.add);

      final transports = <Seat, ClientTransport>{};
      final seats = [Seat.south, Seat.west, Seat.north];
      for (final seat in seats) {
        final t = ClientTransport();
        await t.connect('127.0.0.1', host.port);
        // Wait for the host to accept this connection.
        while (sockets.length <= seats.indexOf(seat)) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        host.assignSeat(seat, sockets[seats.indexOf(seat)]);
        transports[seat] = t;
      }

      final remotePlayers = <Seat, RemotePlayer>{};
      for (final seat in [Seat.south, Seat.west, Seat.north]) {
        remotePlayers[seat] = RemotePlayer(seat, host, transports[seat]!);
      }

      final eastBot = _FirstTileDiscarderBot(Seat.east);
      final players = <Player>[
        eastBot,
        remotePlayers[Seat.south]!,
        remotePlayers[Seat.west]!,
        remotePlayers[Seat.north]!,
      ];

      final session = GameSession(
        players: players,
        dealerSeat: Seat.east,
        lianZhuangTai: 0,
        seed: 42,
      );

      final resultFuture = session.runHand();
      final result = await resultFuture.timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          throw TimeoutException('Hand did not complete within 30s');
        },
      );

      expect(
          result.winType,
          anyOf(
            equals(WinType.selfDraw),
            equals(WinType.dealIn),
            equals(WinType.draw),
          ));

      for (final p in remotePlayers.values) {
        expect(p.receivedEvents.whereType<ViewEvent>(), isNotEmpty,
            reason:
                'Each remote player should have received at least one ViewEvent');
        expect(p.receivedEvents.whereType<GameEventMessage>(), isNotEmpty,
            reason:
                'Each remote player should have received GameEvent messages');
      }

      for (final t in transports.values) {
        await t.close();
      }
      await host.close();
    });
  });
}

/// A Player implementation that bridges a remote client over HostServer.
///
/// Host-side: sends ViewEvents and GameEventMessages to the remote client
/// via HostServer, and awaits the client's Action via HostServer.actionFor.
/// Client-side: a FakeClient listens for ViewEvents, decides an action,
/// and sends it back via ClientTransport.
///
/// This is a test helper for Block 4 — Block 5 will provide NetClientPlayer
/// as a proper package export.
class RemotePlayer implements Player {
  @override
  final Seat seat;
  final HostServer _host;
  final ClientTransport _transport;
  final List<ServerEvent> receivedEvents = [];

  RemotePlayer(this.seat, this._host, this._transport) {
    _transport.events.listen((event) {
      receivedEvents.add(event);
      if (event is ViewEvent) {
        final action = _decideAction(event.view);
        _transport.send(ActionMessage(action));
      }
    });
  }

  @override
  Future<Action> requestAction(View view) async {
    _host.sendTo(seat, ViewEvent(view));
    final clientAction = await _host.actionFor(seat).timeout(
          const Duration(seconds: 5),
          onTimeout: () => throw TimeoutException(
              'Client $seat did not respond to requestAction'),
        );
    return (clientAction as ActionMessage).action;
  }

  @override
  void notify(GameEvent event) {
    _host.sendTo(seat, GameEventMessage(event));
  }

  Action _decideAction(View view) {
    if (view.isClaimWindow) {
      if (view.claims != null && view.claims!.canHu) {
        return const Hu();
      }
      return const Pass();
    }
    if (const HuDetector().isWinning(view.hand)) {
      return const Hu();
    }
    if (view.concealed.isEmpty) return const Pass();
    return Discard(view.concealed.first);
  }
}

/// Minimal bot that discards the first tile, used for the host's local seat.
class _FirstTileDiscarderBot implements Player {
  @override
  final Seat seat;
  _FirstTileDiscarderBot(this.seat);

  @override
  Future<Action> requestAction(View view) async {
    if (view.isClaimWindow) {
      if (view.claims != null && view.claims!.canHu) {
        return const Hu();
      }
      return const Pass();
    }
    if (const HuDetector().isWinning(view.hand)) {
      return const Hu();
    }
    if (view.concealed.isEmpty) return const Pass();
    return Discard(view.concealed.first);
  }

  @override
  void notify(GameEvent event) {}
}
