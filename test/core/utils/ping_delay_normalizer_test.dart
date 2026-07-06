import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/utils/ping_delay_normalizer.dart';

void main() {
  group('normalizeUrlTestDelay', () {
    test('returns null for 65535 sentinel', () {
      expect(normalizeUrlTestDelay(65535), isNull);
    });

    test('returns null for negative values', () {
      expect(normalizeUrlTestDelay(-1), isNull);
    });

    test('returns null for 0 (libbox not-yet-measured)', () {
      expect(normalizeUrlTestDelay(0), isNull);
    });

    test('returns valid delay unchanged', () {
      expect(normalizeUrlTestDelay(42), 42);
    });

    test('sanitizePingMap strips sentinel values', () {
      final sanitized = sanitizePingMap({
        'a': 42,
        'b': 65535,
        'c': null,
      });
      expect(sanitized['a'], 42);
      expect(sanitized['b'], isNull);
      expect(sanitized['c'], isNull);
    });
  });
}
