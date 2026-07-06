import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/domain/entities/tspu_audit_settings.dart';

void main() {
  group('TspuAuditSettings', () {
    test('defaults require RuVDS IP before run', () {
      expect(TspuAuditSettings.defaults.canRunAudit, isFalse);
    });

    test('canRunAudit accepts valid IPv4', () {
      const settings = TspuAuditSettings(ruvdsIp: '185.1.2.3');
      expect(settings.canRunAudit, isTrue);
    });

    test('canRunAudit rejects invalid IP', () {
      const settings = TspuAuditSettings(ruvdsIp: '999.1.2.3');
      expect(settings.canRunAudit, isFalse);
    });

    test('timeout is clamped to sane range', () {
      const settings = TspuAuditSettings(timeoutSec: 99);
      expect(settings.timeout.inSeconds, 30);
    });

    test('copyWith preserves unspecified fields', () {
      const original = TspuAuditSettings(ruvdsIp: '10.0.0.1');
      final copy = original.copyWith(customPort: 9000);
      expect(copy.ruvdsIp, '10.0.0.1');
      expect(copy.customPort, 9000);
    });
  });
}
