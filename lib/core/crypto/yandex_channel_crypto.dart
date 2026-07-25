import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:basic_utils/basic_utils.dart';
import 'package:pointycastle/export.dart';

/// RSA-OAEP-SHA256 + AES-256-GCM primitives for the anonymous Yandex-form
/// account channel (see server integration doc). Every request generates a
/// fresh AES-256 session key, encrypts it with the server's RSA public key,
/// and later decrypts the response blob downloaded from Yandex.Disk with
/// that same key.
class YandexChannelCrypto {
  const YandexChannelCrypto._();

  /// Generates a random 32-byte AES-256 key.
  static Uint8List generateAesKey() {
    final random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(32, (_) => random.nextInt(256)),
    );
  }

  /// RSA-OAEP(SHA-256, MGF1=SHA-256) encrypts [aesKey] with the server's PEM
  /// public key, returning `base64(ciphertext)` — the `encrypted_secret_key`
  /// form field.
  static String encryptAesKey(Uint8List aesKey, String publicKeyPem) {
    final publicKey = CryptoUtils.rsaPublicKeyFromPem(publicKeyPem);
    final cipher = OAEPEncoding.withSHA256(RSAEngine())
      ..init(true, PublicKeyParameter<RSAPublicKey>(publicKey));
    final encrypted = cipher.process(aesKey);
    return base64.encode(encrypted);
  }

  /// AES-256-GCM decrypts a `nonce(12) || ciphertext || tag(16)` blob and
  /// returns the decoded UTF-8 JSON string.
  static String decryptResponse(Uint8List blob, Uint8List aesKey) {
    if (blob.length < 28) {
      throw const FormatException('Yandex channel blob too short');
    }
    final nonce = blob.sublist(0, 12);
    final cipherTextAndTag = blob.sublist(12);
    final gcm = GCMBlockCipher(AESEngine())
      ..init(
        false,
        AEADParameters(
          KeyParameter(aesKey),
          128,
          Uint8List.fromList(nonce),
          Uint8List(0),
        ),
      );
    final plain = gcm.process(Uint8List.fromList(cipherTextAndTag));
    return utf8.decode(plain);
  }
}
