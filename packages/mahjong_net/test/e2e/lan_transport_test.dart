import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_net/client_transport.dart';
import 'package:mahjong_net/host_server.dart';
import 'package:mahjong_net/mdns.dart';
import 'package:mahjong_net/network_util.dart';
import 'package:mahjong_net/protocol.dart';
import 'package:test/test.dart';

void main() {
  group('LAN transport', () {
    test('HostServer binds to anyIPv4 and accepts loopback connections',
        () async {
      final host = HostServer();
      await host.start(port: 0);
      addTearDown(host.close);

      expect(host.port, greaterThan(0));

      final client = ClientTransport();
      await client.connect('127.0.0.1', host.port);
      addTearDown(client.close);

      final socket =
          await host.onConnection.first.timeout(const Duration(seconds: 5));
      host.assignSeat(Seat.east, socket);

      host.sendTo(Seat.east, const RejectedEvent('lan-test'));
      final event =
          await client.events.first.timeout(const Duration(seconds: 5));
      expect(event, isA<RejectedEvent>());
      expect((event as RejectedEvent).reason, 'lan-test');
    });

    test('MdnsAdvertiser response contains the provided hostIp in A record',
        () {
      const testIp = '192.168.42.7';
      final packet = encodeServiceResponse('_mahjong._tcp', 54321, testIp);
      final data = Uint8List.fromList(packet);

      final ancount = (data[6] << 8) | data[7];
      expect(ancount, 3, reason: 'Expected 3 answers (PTR + SRV + A)');

      final aRecordIp = _extractARecord(data);
      expect(aRecordIp, isNotNull,
          reason: 'Response should contain an A record');
      expect(aRecordIp, testIp,
          reason: 'A record should contain the provided hostIp, not 127.0.0.1');
    });

    test('MdnsAdvertiser rejects invalid hostIp', () {
      expect(
        () => encodeServiceResponse('_mahjong._tcp', 54321, 'not-an-ip'),
        throwsArgumentError,
      );
    });

    test('getLocalLanIp returns a non-loopback address or null', () async {
      final ip = await getLocalLanIp();
      if (ip != null) {
        final addr = InternetAddress.tryParse(ip);
        expect(addr, isNotNull);
        expect(addr!.isLoopback, isFalse,
            reason: 'getLocalLanIp must not return a loopback address');
      } else {
        print('getLocalLanIp returned null — no non-loopback IPv4 interface');
      }
    });
  });
}

String? _extractARecord(Uint8List data) {
  if (data.length < 12) return null;
  final ancount = (data[6] << 8) | data[7];
  var i = 12;

  final qdcount = (data[4] << 8) | data[5];
  for (var q = 0; q < qdcount; q++) {
    i = _skipName(data, i);
    i += 4;
  }

  for (var a = 0; a < ancount; a++) {
    final nameStart = i;
    i = _skipName(data, nameStart);
    if (i + 10 > data.length) return null;
    final type = (data[i] << 8) | data[i + 1];
    i += 2;
    i += 2; // class
    i += 4; // TTL
    final rdlength = (data[i] << 8) | data[i + 1];
    i += 2;
    final rdataStart = i;

    if (type == 1 && rdlength == 4) {
      return '${data[rdataStart]}.${data[rdataStart + 1]}.'
          '${data[rdataStart + 2]}.${data[rdataStart + 3]}';
    }
    i = rdataStart + rdlength;
  }
  return null;
}

int _skipName(Uint8List data, int i) {
  while (i < data.length) {
    final len = data[i];
    if (len == 0) return i + 1;
    if ((len & 0xc0) == 0xc0) return i + 2;
    i += 1 + len;
  }
  return i;
}
