import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:convert';

import 'package:mahjong_net/network_util.dart';

const _mdnsAddress = '224.0.0.251';
const _mdnsPort = 5353;

/// A discovered mDNS service.
class MdnsService {
  final String name;
  final String host;
  final int port;

  const MdnsService(
      {required this.name, required this.host, required this.port});

  @override
  String toString() => 'MdnsService($name @ $host:$port)';
}

/// Advertises a service via mDNS multicast.
///
/// Sends periodic PTR + SRV + A record responses for the given service type.
/// Lightweight implementation using raw UDP multicast.
class MdnsAdvertiser {
  RawDatagramSocket? _socket;
  Timer? _timer;
  late String _serviceName;
  late int _port;
  late String _hostIp;

  /// Start advertising [serviceName] on [port].
  ///
  /// [serviceName] should be like `_mahjong._tcp` (without the local domain).
  ///
  /// [hostIp] is the IPv4 address advertised in the A record. If not provided,
  /// [getLocalLanIp] is called to auto-detect the machine's LAN IP. Throws
  /// a [StateError] if no LAN IP is found and [hostIp] is not provided.
  Future<void> advertise(String serviceName, int port, {String? hostIp}) async {
    _serviceName = serviceName;
    _port = port;
    _hostIp = hostIp ?? await getLocalLanIp() ?? '';
    if (_hostIp.isEmpty) {
      throw StateError(
        'No LAN IP found for mDNS advertising. '
        'Provide hostIp explicitly or ensure a network interface is available.',
      );
    }
    _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, _mdnsPort,
        reuseAddress: true, reusePort: true);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _sendResponse());
    _sendResponse();
  }

  void _sendResponse() {
    if (_socket == null) return;
    final packet = encodeServiceResponse(_serviceName, _port, _hostIp);
    _socket!.send(
        Uint8List.fromList(packet), InternetAddress(_mdnsAddress), _mdnsPort);
  }

  /// Stop advertising.
  void stop() {
    _timer?.cancel();
    _timer = null;
    _socket?.close();
    _socket = null;
  }
}

/// Browses for mDNS services on the local network.
///
/// Listens for mDNS responses and emits discovered [MdnsService]s via
/// the [services] stream.
class MdnsBrowser {
  RawDatagramSocket? _socket;
  final StreamController<MdnsService> _controller =
      StreamController.broadcast();
  final Set<String> _seen = {};
  Timer? _queryTimer;

  /// Stream of discovered services.
  Stream<MdnsService> get services => _controller.stream;

  /// Start browsing for [serviceName].
  Future<void> browse(String serviceName) async {
    _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, _mdnsPort,
        reuseAddress: true, reusePort: true);

    _socket!.listen((event) {
      if (event == RawSocketEvent.read) {
        final datagram = _socket!.receive();
        if (datagram != null) {
          _parseResponse(datagram.data, serviceName);
        }
      }
    });

    _sendQuery(serviceName);
    _queryTimer = Timer.periodic(
        const Duration(seconds: 5), (_) => _sendQuery(serviceName));
  }

  void _sendQuery(String serviceName) {
    final query = _encodePtrQuery(serviceName);
    _socket?.send(
        Uint8List.fromList(query), InternetAddress(_mdnsAddress), _mdnsPort);
  }

  void _parseResponse(Uint8List data, String serviceName) {
    try {
      final records = _parseMdnsResponse(data);
      for (final record in records) {
        if (record.name.contains(serviceName) && record.port != null) {
          final key = '${record.host}:${record.port}';
          if (_seen.add(key)) {
            _controller.add(MdnsService(
              name: record.name,
              host: record.host,
              port: record.port!,
            ));
          }
        }
      }
    } catch (_) {
      // Ignore malformed packets — mDNS is a best-effort protocol.
    }
  }

  /// Stop browsing.
  void stop() {
    _queryTimer?.cancel();
    _queryTimer = null;
    _socket?.close();
    _socket = null;
    _controller.close();
  }
}

// ---- Minimal mDNS record encoding/parsing ---------------------------------

class _MdnsRecord {
  final String name;
  final String host;
  final int? port;
  _MdnsRecord({required this.name, required this.host, this.port});
}

List<int> _encodePtrQuery(String serviceName) {
  final buf = <int>[];
  // Header: ID=0, flags=0 (standard query), QDCOUNT=1, ANCOUNT=0, NSCOUNT=0, ARCOUNT=0
  buf.addAll([0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0]);
  // Question: PTR for serviceName
  _encodeName(buf, serviceName);
  buf.addAll([0, 12]); // type PTR
  buf.addAll([0, 1]); // class IN
  return buf;
}

List<int> encodeServiceResponse(String serviceName, int port, String hostIp) {
  final buf = <int>[];
  // Header: ID=0, flags=0x8400 (QR=1, AA=1), QDCOUNT=0, ANCOUNT=3, NSCOUNT=0, ARCOUNT=0
  buf.addAll([0, 0, 0x84, 0, 0, 0, 0, 3, 0, 0, 0, 0]);

  // Answer 1: PTR record mapping serviceName -> mahjong-host.local
  _encodeName(buf, serviceName);
  buf.addAll([0, 12]); // type PTR
  buf.addAll([0, 1]); // class IN
  buf.addAll([0, 0, 0, 60]); // TTL 60s
  final ptrData = <int>[];
  _encodeName(ptrData, 'mahjong-host.local');
  buf.addAll([(ptrData.length >> 8) & 0xff, ptrData.length & 0xff]);
  buf.addAll(ptrData);

  // Answer 2: SRV record for mahjong-host.local
  _encodeName(buf, 'mahjong-host.local');
  buf.addAll([0, 33]); // type SRV
  buf.addAll([0, 1]); // class IN
  buf.addAll([0, 0, 0, 60]); // TTL 60s
  final srvData = <int>[];
  srvData.addAll([0, 0, 0, 0]); // priority 0, weight 0
  srvData.addAll([(port >> 8) & 0xff, port & 0xff]); // port
  _encodeName(srvData, 'mahjong-host.local');
  buf.addAll([(srvData.length >> 8) & 0xff, srvData.length & 0xff]);
  buf.addAll(srvData);

  // Answer 3: A record for mahjong-host.local
  _encodeName(buf, 'mahjong-host.local');
  buf.addAll([0, 1]); // type A
  buf.addAll([0, 1]); // class IN
  buf.addAll([0, 0, 0, 60]); // TTL 60s
  buf.addAll([0, 4]); // RDLENGTH 4
  final ipParts = hostIp.split('.');
  if (ipParts.length != 4) {
    throw ArgumentError('Invalid IPv4 address: $hostIp');
  }
  for (final part in ipParts) {
    final octet = int.tryParse(part);
    if (octet == null || octet < 0 || octet > 255) {
      throw ArgumentError('Invalid IPv4 octet: $part');
    }
    buf.add(octet);
  }

  return buf;
}

void _encodeName(List<int> buf, String name) {
  for (final label in name.split('.')) {
    final bytes = utf8.encode(label);
    if (bytes.length > 63) {
      throw ArgumentError('DNS label too long: $label');
    }
    buf.add(bytes.length);
    buf.addAll(bytes);
  }
  buf.add(0); // root label
}

List<_MdnsRecord> _parseMdnsResponse(Uint8List data) {
  final records = <_MdnsRecord>[];
  if (data.length < 12) return records;
  var i = 12; // skip header

  // Skip questions
  final qdcount = (data[4] << 8) | data[5];
  for (var q = 0; q < qdcount; q++) {
    i = _skipName(data, i);
    i += 4; // type + class
  }

  // First pass: collect A records (hostname → IP) for resolving SRV targets.
  final aRecords = <String, String>{};
  final ancount = (data[6] << 8) | data[7];
  var j = i;
  for (var a = 0; a < ancount; a++) {
    final nameStart = j;
    final name = _readName(data, nameStart, {});
    j = _skipName(data, nameStart);
    if (j + 10 > data.length) break;
    final type = (data[j] << 8) | data[j + 1];
    j += 2;
    j += 2; // class
    j += 4; // TTL
    final rdlength = (data[j] << 8) | data[j + 1];
    j += 2;
    final rdataStart = j;

    if (type == 1 && rdlength == 4 && rdataStart + 4 <= data.length) {
      // A record: 4 bytes of IPv4 address
      final ip = '${data[rdataStart]}.${data[rdataStart + 1]}.'
          '${data[rdataStart + 2]}.${data[rdataStart + 3]}';
      aRecords[name] = ip;
    }
    j = rdataStart + rdlength;
  }

  // Second pass: collect SRV records, resolving hostnames via A records.
  for (var a = 0; a < ancount; a++) {
    final nameStart = i;
    final name = _readName(data, nameStart, {});
    i = _skipName(data, nameStart);
    if (i + 10 > data.length) break;
    final type = (data[i] << 8) | data[i + 1];
    i += 2;
    i += 2; // class
    i += 4; // TTL
    final rdlength = (data[i] << 8) | data[i + 1];
    i += 2;
    final rdataStart = i;

    if (type == 33 && i + 6 <= rdataStart + rdlength) {
      // SRV record
      i += 4; // priority + weight
      if (i + 2 > data.length) break;
      final port = (data[i] << 8) | data[i + 1];
      i += 2;
      final hostName = _readName(data, i, {});
      final resolvedHost = aRecords[hostName] ?? hostName;
      records.add(_MdnsRecord(name: name, host: resolvedHost, port: port));
    }

    i = rdataStart + rdlength;
  }

  return records;
}

int _skipName(Uint8List data, int i) {
  while (i < data.length) {
    final len = data[i];
    if (len == 0) {
      return i + 1;
    }
    if ((len & 0xc0) == 0xc0) {
      return i + 2; // compressed pointer
    }
    i += 1 + len;
  }
  return i;
}

String _readName(Uint8List data, int i, Set<int> visited) {
  final labels = <String>[];
  while (i < data.length) {
    final len = data[i];
    if (len == 0) break;
    if ((len & 0xc0) == 0xc0) {
      if (i + 1 >= data.length) break;
      final offset = ((len & 0x3f) << 8) | data[i + 1];
      if (visited.contains(offset)) break; // cycle guard
      visited.add(offset);
      labels.add(_readName(data, offset, visited));
      break;
    }
    i += 1;
    if (i + len > data.length) break;
    labels.add(String.fromCharCodes(data.sublist(i, i + len)));
    i += len;
  }
  return labels.join('.');
}
