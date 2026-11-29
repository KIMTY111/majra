import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:majra/p2p/gossip.dart';
import 'package:majra/p2p/identity.dart';

void main() {
  test('chunked blob transfer reassembles and verifies a large clip', () async {
    final idA = await Identity.create();
    final idB = await Identity.create();
    final a = Gossip(identity: idA, myName: 'A',
        discoveryPort: 47001, syncPort: 47002);
    final b = Gossip(identity: idB, myName: 'B',
        discoveryPort: 47003, syncPort: 47004);
    await a.start();
    await b.start();

    // deterministic 900KB blob (3 chunks at 384KB)
    final rng = Random(42);
    final blob = List<int>.generate(900 * 1024, (_) => rng.nextInt(256));

    final rec = await SignedRecord.create(idA, seq: 1, prev: '', kind: 'clip',
        body: {'caption': 'test clip', 'topic': 0,
          'blob': {'size': blob.length, 'sha256': Identity.contentId(blob)}});
    a.records[rec.id] = rec;
    a.haveIds = () => a.records.keys.toList();
    a.blobBytesFor = (id) async => id == rec.id ? blob : null;

    SignedRecord? gotRecord;
    List<int>? gotBlob;
    final done = Completer<void>();
    b.onRecord = (r) => gotRecord = r;
    b.hasBlob = (_) => false;
    b.onBlob = (id, bytes) {
      if (id == rec.id) { gotBlob = bytes; if (!done.isCompleted) done.complete(); }
    };

    // B does not need to discover A over UDP; A dials B directly.
    a.peers[idB.pubkey] = Peer(pubkey: idB.pubkey,
        address: InternetAddress.loopbackIPv4, port: b.syncPort);
    await a.syncNow();

    await done.future.timeout(const Duration(seconds: 25));
    expect(gotRecord?.id, rec.id);
    expect(gotBlob, isNotNull);
    expect(gotBlob!.length, blob.length);
    expect(gotBlob, equals(blob));
    expect(Identity.contentId(gotBlob!), Identity.contentId(blob));

    await a.stop();
    await b.stop();
  }, timeout: const Timeout(Duration(seconds: 40)));
}
