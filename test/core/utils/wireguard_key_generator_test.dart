import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/utils/wireguard_key_generator.dart';

void main() {
  test('generatePrivateKey returns clamped 32-byte base64 key', () {
    final key = WireguardKeyGenerator.generatePrivateKey();
    final bytes = base64.decode(key);

    expect(bytes, hasLength(32));
    expect(bytes[0] & 7, 0);
    expect(bytes[31] & 128, 0);
    expect(bytes[31] & 64, 64);
  });

  test('generatePrivateKey produces distinct keys', () {
    final a = WireguardKeyGenerator.generatePrivateKey();
    final b = WireguardKeyGenerator.generatePrivateKey();
    expect(a, isNot(equals(b)));
  });
}
