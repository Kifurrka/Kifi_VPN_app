import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/core/utils/olcrtc_link_parser.dart';

void main() {
  const parser = OlcrtcLinkParser();
  const room = '1b4d3c2a-e5f6-7890-abcd-ef1234567890';
  const key =
      'aabbccddeeff00112233445566778899aabbccddeeff00112233445566778899';

  group('isOlcrtcLink', () {
    test('accepts scheme case-insensitively', () {
      expect(OlcrtcLinkParser.isOlcrtcLink('olcrtc://wbstream?dc@$room#$key'), isTrue);
      expect(OlcrtcLinkParser.isOlcrtcLink('OLCRTC://wbstream?dc@$room#$key'), isTrue);
    });
    test('rejects other schemes and empty', () {
      expect(OlcrtcLinkParser.isOlcrtcLink('vk-turn://x'), isFalse);
      expect(OlcrtcLinkParser.isOlcrtcLink('   '), isFalse);
    });
  });

  test('parses full link with dollar comment as profile name', () {
    final cfg = parser.parse('olcrtc://wbstream?datachannel@$room#$key\$RU / free');
    expect(cfg.carrier, 'wbstream');
    expect(cfg.transport, 'datachannel');
    expect(cfg.roomId, room);
    expect(cfg.keyHex, key);
    expect(cfg.profileName, 'RU / free');
    expect(cfg.requiresWbToken, isTrue);
  });

  test('parses vp8channel with inline params and profile name', () {
    final cfg = parser.parse(
      'olcrtc://wbstream?vp8channel<vp8-fps=30&vp8-batch=64>@$room#$key\$RU / k1f1 olcRTC',
    );
    expect(cfg.carrier, 'wbstream');
    expect(cfg.transport, 'vp8channel');
    expect(cfg.roomId, room);
    expect(cfg.keyHex, key);
    expect(cfg.vp8Fps, 30);
    expect(cfg.vp8Batch, 64);
    expect(cfg.mimo, 0);
    expect(cfg.profileName, 'RU / k1f1 olcRTC');
    expect(cfg.requiresWbToken, isFalse);
  });

  test('parses without mimo', () {
    final cfg = parser.parse('olcrtc://wbstream?datachannel@$room#$key');
    expect(cfg.mimo, 0);
    expect(cfg.keyHex, key);
  });

  test('normalizes transport aliases and lowercases key', () {
    final vp8 = parser.parse('olcrtc://wbstream?vp8@$room#${key.toUpperCase()}');
    expect(vp8.transport, 'vp8channel');
    expect(vp8.keyHex, key);
    expect(vp8.requiresWbToken, isFalse);

    final dc = parser.parse('olcrtc://wbstream?dc@$room#$key');
    expect(dc.transport, 'datachannel');
  });

  test('defaults transport when query omitted', () {
    final cfg = parser.parse('olcrtc://wbstream@$room#$key');
    expect(cfg.transport, 'datachannel');
    expect(cfg.carrier, 'wbstream');
  });

  group('validation', () {
    test('rejects wrong scheme', () {
      expect(() => parser.parse('https://x'),
          throwsA(isA<InvalidLinkException>()));
    });
    test('rejects missing fragment', () {
      expect(() => parser.parse('olcrtc://wbstream?dc@$room'),
          throwsA(isA<InvalidLinkException>()));
    });
    test('rejects missing room', () {
      expect(() => parser.parse('olcrtc://wbstream?dc#$key'),
          throwsA(isA<InvalidLinkException>()));
    });
    test('rejects short key', () {
      expect(() => parser.parse('olcrtc://wbstream?dc@$room#abcd'),
          throwsA(isA<InvalidLinkException>()));
    });
    test('rejects non-hex key', () {
      final bad = 'z' * 64;
      expect(() => parser.parse('olcrtc://wbstream?dc@$room#$bad'),
          throwsA(isA<InvalidLinkException>()));
    });
    test('rejects unknown transport', () {
      expect(() => parser.parse('olcrtc://wbstream?carrierpigeon@$room#$key'),
          throwsA(isA<InvalidLinkException>()));
    });
  });
}
