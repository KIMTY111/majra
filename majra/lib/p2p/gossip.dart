import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'identity.dart';

/// Peer-to-peer gossip transport (spec §5).
///
/// - LAN discovery: UDP broadcast announcements every 2s on port 45999.
/// - Content sync: JSON-lines over TCP on port 45998. Peers exchange HAVE
///   lists of signed-record ids and pull what they lack (SSB createHistoryStream
///   reduced to its essence). Every record is signature-verified on arrival.
/// - Attestations: engagement summaries are exchanged and only counted from
///   peers the user follows (web-of-trust trending, §5.5).
/// - DMs: delivered over the same session; acked messages flip to delivered.
class Peer {
  final String pubkey;
  InternetAddress address;
  int port;
  String name;
  DateTime lastSeen;
  Peer({required this.pubkey, required this.address, required this.port,
    this.name = '', DateTime? lastSeen})
      : lastSeen = lastSeen ?? DateTime.now();
}

class SignedRecord {
  final String id;
  final String authorPub;
  final int seq;
  final String prev;
  final int ts;
  final String kind; // 'post' | 'clip' | 'profile'
  final Map<String, dynamic> body;
  final String sig;
  SignedRecord({required this.id, required this.authorPub, required this.seq,
    required this.prev, required this.ts, required this.kind,
    required this.body, required this.sig});

  List<int> canonicalBytes() => utf8.encode(jsonEncode({
        'id': id, 'author': authorPub, 'seq': seq, 'prev': prev,
        'ts': ts, 'kind': kind, 'body': body,
      }));

  Future<bool> verify() => Identity.verify(authorPub, canonicalBytes(), sig);

  Map<String, dynamic> toJson() => {
        'id': id, 'author': authorPub, 'seq': seq, 'prev': prev, 'ts': ts,
        'kind': kind, 'body': body, 'sig': sig,
      };

  factory SignedRecord.fromJson(Map<String, dynamic> j) => SignedRecord(
        id: j['id'], authorPub: j['author'], seq: j['seq'], prev: j['prev'],
        ts: j['ts'], kind: j['kind'],
        body: (j['body'] as Map).cast<String, dynamic>(), sig: j['sig']);

  static Future<SignedRecord> create(Identity id, {required int seq,
    required String prev, required String kind,
    required Map<String, dynamic> body}) async {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final partial = {
      'id': '', 'author': id.pubkey, 'seq': seq, 'prev': prev,
      'ts': ts, 'kind': kind, 'body': body,
    };
    final recId = Identity.contentId(utf8.encode(jsonEncode(partial)));
    partial['id'] = recId;
    final sig = await id.sign(utf8.encode(jsonEncode(partial)));
    return SignedRecord(id: recId, authorPub: id.pubkey, seq: seq, prev: prev,
      ts: ts, kind: kind, body: body, sig: sig);
  }
}

class Gossip extends ChangeNotifier {
  static const defaultDiscoveryPort = 45999;
  static const defaultSyncPort = 45998;

  final Identity identity;
  final String myName;
  final int discoveryPort;
  final int syncPort;
  Gossip({required this.identity, this.myName = '',
    this.discoveryPort = defaultDiscoveryPort,
    this.syncPort = defaultSyncPort});

  final peers = <String, Peer>{};
  final records = <String, SignedRecord>{};
  bool running = false;
  String? relayUrl; // optional bootstrap relay, off by default
  int get peerCount => peers.length;

  RawDatagramSocket? _udp;
  ServerSocket? _server;
  Timer? _announce;
  Timer? _sweep;

  /// callbacks wired by the Store
  void Function(SignedRecord rec)? onRecord;
  void Function(String fromPub, String text, String id, int ts)? onDm;
  void Function(String dmId)? onDmAck;
  void Function(String fromPub, Map<String, int> counts)? onAttest;
  List<String> Function()? haveIds;
  List<Map<String, dynamic>> Function(String peerPub)? pendingDmsFor;

  /// Chunked blob transfer (clips over ~6MB). blobBytesFor returns the local
  /// bytes for a record id we host; onBlob delivers a verified reassembled
  /// blob we pulled from a peer.
  Future<List<int>?> Function(String id)? blobBytesFor;
  void Function(String id, List<int> bytes)? onBlob;
  bool Function(String id)? hasBlob;
  static const blobChunk = 384 * 1024; // raw bytes per chunk (512KB b64)
  static const blobMax = 64 * 1024 * 1024; // refuse bigger blobs
  final _blobWanted = <String, String>{}; // id -> expected sha256 hex
  final _blobChunks = <String, Map<int, List<int>>>{}; // id -> seq -> bytes
  final _blobCounts = <String, int>{}; // id -> expected chunk count
  int _blobSendsInFlight = 0;

  Future<void> start() async {
    if (running) return;
    running = true;
    try {
      _udp = await RawDatagramSocket.bind(InternetAddress.anyIPv4, discoveryPort,
          reuseAddress: true, reusePort: true);
      _udp!.broadcastEnabled = true;
      _udp!.listen(_onUdp);
    } catch (_) {}
    try {
      _server = await ServerSocket.bind(InternetAddress.anyIPv4, syncPort,
          shared: true);
      _server!.listen(_onClient);
    } catch (_) {}
    _announce = Timer.periodic(const Duration(seconds: 2), (_) => _sayHi());
    _sweep = Timer.periodic(const Duration(seconds: 15), (_) => _syncAll());
    _sayHi();
    notifyListeners();
  }

  Future<void> stop() async {
    running = false;
    _announce?.cancel();
    _sweep?.cancel();
    _udp?.close();
    await _server?.close();
  }

  void _sayHi() {
    final msg = utf8.encode(jsonEncode(
        {'t': 'hi', 'pub': identity.pubkey, 'port': syncPort, 'name': myName}));
    try {
      _udp?.send(msg, InternetAddress('255.255.255.255'), discoveryPort);
    } catch (_) {}
  }

  void _onUdp(RawSocketEvent ev) {
    if (ev != RawSocketEvent.read) return;
    final dg = _udp?.receive();
    if (dg == null) return;
    try {
      final m = jsonDecode(utf8.decode(dg.data)) as Map<String, dynamic>;
      if (m['t'] != 'hi' || m['pub'] == identity.pubkey) return;
      final pub = m['pub'] as String;
      final isNew = !peers.containsKey(pub);
      peers[pub] = Peer(
          pubkey: pub, address: dg.address,
          port: (m['port'] as num?)?.toInt() ?? syncPort,
          name: (m['name'] as String?) ?? '');
      if (isNew) notifyListeners();
    } catch (_) {}
  }

  Future<void> _onClient(Socket s) async {
    await _session(s, initiator: false);
  }

  /// Public manual sync trigger (also used by tests).
  Future<void> syncNow() => _syncAll();

  Future<void> _syncAll() async {
    // drop stale peers
    peers.removeWhere((_, p) =>
        DateTime.now().difference(p.lastSeen) > const Duration(seconds: 30));
    for (final p in peers.values) {
      try {
        final s = await Socket.connect(p.address, p.port,
            timeout: const Duration(seconds: 4));
        await _session(s, initiator: true, peer: p);
      } catch (_) {}
    }
  }

  /// One sync session: hello, exchange HAVE lists, WANT/ITEM flow, then DM
  /// outbox flush and attestation exchange.
  Future<void> _session(Socket s, {required bool initiator, Peer? peer}) async {
    final buf = StringBuffer();
    final done = Completer<void>();
    late StreamSubscription sub;
    String? remotePub;

    void sendLn(Map<String, dynamic> m) {
      try { s.write('${jsonEncode(m)}\n'); } catch (_) {}
    }

    sub = s.cast<List<int>>().transform(utf8.decoder).listen((chunk) {
      buf.write(chunk);
      final text = buf.toString();
      var idx = 0;
      while (true) {
        final nl = text.indexOf('\n', idx);
        if (nl < 0) break;
        final line = text.substring(idx, nl).trim();
        idx = nl + 1;
        if (line.isEmpty) continue;
        _handle(line, sendLn, (pub) => remotePub = pub, s);
      }
      if (idx > 0) {
        final rest = text.substring(idx);
        buf.clear(); buf.write(rest);
      }
    }, onDone: () { if (!done.isCompleted) done.complete(); },
       onError: (_) { if (!done.isCompleted) done.complete(); });

    sendLn({'t': 'hello', 'pub': identity.pubkey, 'name': myName});
    sendLn({'t': 'have', 'ids': haveIds?.call() ?? []});

    // flush pending DMs once we know the peer's pubkey
    await Future.delayed(const Duration(milliseconds: 400));
    if (remotePub != null && pendingDmsFor != null) {
      for (final dm in pendingDmsFor!(remotePub!)) {
        sendLn(dm);
      }
    }
    await s.flush();
    // linger while blob transfers are in flight (cap ~15s)
    for (var waited = 0;
        waited < 15000 &&
            (waited < 1000 || _blobChunks.isNotEmpty || _blobSendsInFlight > 0);
        waited += 100) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
    try { s.destroy(); } catch (_) {}
    await sub.cancel();
    if (peer != null) peer.lastSeen = DateTime.now();
  }

  void _handle(String line, void Function(Map<String, dynamic>) sendLn,
      void Function(String) setRemote, Socket s) {
    Map<String, dynamic> m;
    try { m = jsonDecode(line) as Map<String, dynamic>; } catch (_) { return; }
    switch (m['t']) {
      case 'hello':
        setRemote(m['pub'] as String? ?? '');
        break;
      case 'have':
        final ids = (m['ids'] as List? ?? []).cast<String>();
        final want = ids.where((id) => !records.containsKey(id)).toList();
        if (want.isNotEmpty) sendLn({'t': 'want', 'ids': want});
        // re-request blobs we hold the record for but never pulled (covers
        // interrupted transfers and earlier hash mismatches)
        for (final id in ids) {
          final rec = records[id];
          if (rec != null && rec.body['blob'] is Map &&
              !_blobWanted.containsKey(id) &&
              hasBlob?.call(id) == false) {
            final blob = rec.body['blob'] as Map;
            final sha = blob['sha256'] as String? ?? '';
            if (sha.isNotEmpty) {
              _blobWanted[id] = sha;
              sendLn({'t': 'blobwant', 'id': id});
            }
          }
        }
        break;
      case 'want':
        final ids = (m['ids'] as List? ?? []).cast<String>();
        for (final id in ids) {
          final rec = records[id];
          if (rec != null) sendLn({'t': 'item', 'data': rec.toJson()});
        }
        break;
      case 'item':
        final rec = SignedRecord.fromJson(
            (m['data'] as Map).cast<String, dynamic>());
        rec.verify().then((ok) {
          if (!ok) return; // drop forged/altered records
          if (records.putIfAbsent(rec.id, () => rec) == rec) {
            onRecord?.call(rec);
            final blob = rec.body['blob'];
            if (blob is Map && !_blobWanted.containsKey(rec.id)) {
              final size = (blob['size'] as num?)?.toInt() ?? 0;
              final sha = blob['sha256'] as String? ?? '';
              if (size > 0 && size <= blobMax && sha.isNotEmpty) {
                _blobWanted[rec.id] = sha;
                sendLn({'t': 'blobwant', 'id': rec.id});
              }
            }
          }
        });
        break;
      case 'dm':
        onDm?.call(m['from'] as String? ?? '', m['text'] as String? ?? '',
            m['id'] as String? ?? '', (m['ts'] as num?)?.toInt() ?? 0);
        sendLn({'t': 'dmack', 'id': m['id']});
        break;
      case 'dmack':
        onDmAck?.call(m['id'] as String? ?? '');
        break;
      case 'blobwant':
        final id = m['id'] as String? ?? '';
        final bytesFor = blobBytesFor;
        if (id.isNotEmpty && bytesFor != null) {
          _blobSendsInFlight++;
          bytesFor(id).then((bytes) {
            _blobSendsInFlight--;
            if (bytes == null || bytes.isEmpty || bytes.length > blobMax) {
              return;
            }
            final n = (bytes.length + blobChunk - 1) ~/ blobChunk;
            for (var seq = 0; seq < n; seq++) {
              final end = (seq + 1) * blobChunk;
              sendLn({'t': 'blob', 'id': id, 'seq': seq, 'n': n,
                'b64': base64Encode(bytes.sublist(seq * blobChunk,
                    end > bytes.length ? bytes.length : end))});
            }
          });
        }
        break;
      case 'blob':
        final id = m['id'] as String? ?? '';
        final n = (m['n'] as num?)?.toInt() ?? 0;
        if (id.isEmpty || n <= 0 || n > (blobMax ~/ blobChunk) + 1) break;
        final b64 = m['b64'] as String? ?? '';
        List<int> bytes;
        try { bytes = base64Decode(b64); } catch (_) { break; }
        final seq = (m['seq'] as num?)?.toInt() ?? -1;
        if (seq < 0 || seq >= n) break;
        _blobCounts[id] = n;
        final chunks = _blobChunks.putIfAbsent(id, () => {});
        chunks[seq] = bytes;
        if (chunks.length == n) {
          final total = <int>[
            for (var i = 0; i < n; i++) ...chunks[i]!,
          ];
          _blobChunks.remove(id);
          _blobCounts.remove(id);
          if (total.length > blobMax) break;
          final want = _blobWanted.remove(id);
          if (want == null || Identity.contentId(total) == want) {
            onBlob?.call(id, total);
          } // hash mismatch: drop; next sync re-requests
        }
        break;
      case 'attest':
        final counts = (m['counts'] as Map? ?? {})
            .map((k, v) => MapEntry('$k', (v as num).toInt()));
        onAttest?.call(m['pub'] as String? ?? '', counts);
        break;
    }
  }
}
