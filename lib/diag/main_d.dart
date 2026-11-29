import 'dart:io';
import 'package:flutter/material.dart';
import '../p2p/identity.dart';
import 'diag_shell.dart';

/// Variant D: cryptography (Ed25519) + raw sockets (UDP broadcast + TCP server).
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(DiagApp(variant: 'D — crypto+sockets', probe: (log) async {
    try {
      log('Identity.create()...');
      final id = await Identity.create();
      log('identity ok: ${id.pubkey.substring(0, 12)}...');
      final sig = await id.sign([1, 2, 3]);
      final ok = await Identity.verify(id.pubkey, [1, 2, 3], sig);
      log('sign/verify: $ok');
    } catch (e) {
      log('CRYPTO ERROR: $e');
    }
    try {
      log('UDP bind 45999...');
      final udp = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 45999,
        reuseAddress: true, reusePort: true);
      udp.broadcastEnabled = true;
      log('udp ok, broadcast enabled');
      udp.close();
    } catch (e) {
      log('UDP ERROR: $e');
    }
    try {
      log('TCP server bind 45998...');
      final srv = await ServerSocket.bind(InternetAddress.anyIPv4, 45998,
        shared: true);
      log('tcp ok: ${srv.port}');
      await srv.close();
    } catch (e) {
      log('TCP ERROR: $e');
    }
  }));
}
