import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart' show sha256;
import 'package:cryptography/cryptography.dart' as cc;

/// SSB-style identity: an Ed25519 keypair generated on first launch and kept
/// on-device. Every content record the user publishes is signed with it, so
/// peers can verify items arriving through untrusted relays (spec §5.1).
class Identity {
  final cc.SimpleKeyPair _pair;
  final String pubkey; // base64

  Identity._(this._pair, this.pubkey);

  static final _algo = cc.Ed25519();

  static Future<Identity> create() async {
    final pair = await _algo.newKeyPair();
    final pub = await pair.extractPublicKey();
    return Identity._(pair, base64Encode(pub.bytes));
  }

  static Future<Identity> restore(String seedB64) async {
    final pair = await _algo.newKeyPairFromSeed(base64Decode(seedB64));
    final pub = await pair.extractPublicKey();
    return Identity._(pair, base64Encode(pub.bytes));
  }

  Future<String> exportSeed() async =>
      base64Encode(await _pair.extractPrivateKeyBytes());

  Future<String> sign(List<int> payload) async {
    final sig = await _algo.sign(payload, keyPair: _pair);
    return base64Encode(sig.bytes);
  }

  static Future<bool> verify(String pubkeyB64, List<int> payload, String sigB64) async {
    try {
      final pub = cc.SimplePublicKey(base64Decode(pubkeyB64), type: cc.KeyPairType.ed25519);
      final sig = cc.Signature(base64Decode(sigB64), publicKey: pub);
      return await _algo.verify(payload, signature: sig);
    } catch (_) {
      return false;
    }
  }

  /// Content addressing: sha256 hex of canonical payload bytes.
  static String contentId(List<int> payload) => sha256.convert(payload).toString();
}

String randomId() {
  final r = Random.secure();
  final b = List<int>.generate(12, (_) => r.nextInt(256));
  return base64UrlEncode(b).replaceAll('=', '');
}
