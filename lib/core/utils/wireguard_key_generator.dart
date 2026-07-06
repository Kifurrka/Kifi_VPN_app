import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// WireGuard Curve25519 private key (32 bytes, clamped, base64).
class WireguardKeyGenerator {
  WireguardKeyGenerator._();

  static String generatePrivateKey() {
    final random = Random.secure();
    final key = Uint8List(32);
    for (var i = 0; i < 32; i++) {
      key[i] = random.nextInt(256);
    }
    key[0] &= 248;
    key[31] &= 127;
    key[31] |= 64;
    return base64Encode(key);
  }
}
