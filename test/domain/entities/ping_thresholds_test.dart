import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/domain/entities/ping_thresholds.dart';

void main() {
  test('normalized enforces minimum gap between thresholds', () {
    const raw = PingThresholds(greenMaxMs: 400, yellowMaxMs: 420);
    final normalized = raw.normalized();

    expect(normalized.yellowMaxMs - normalized.greenMaxMs,
        greaterThanOrEqualTo(PingThresholds.minGapMs));
  });
}
