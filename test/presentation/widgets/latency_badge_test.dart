import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/domain/entities/ping_thresholds.dart';
import 'package:vless_vpn_app/presentation/widgets/latency_badge.dart';

void main() {
  group('latencyColor', () {
    const custom = PingThresholds(greenMaxMs: 100, yellowMaxMs: 200);

    test('returns disconnected color for null', () {
      expect(latencyColor(null), AppColors.disconnected);
    });

    test('returns connected color below green threshold', () {
      expect(latencyColor(99, thresholds: custom), AppColors.connected);
    });

    test('returns connecting color between green and yellow thresholds', () {
      expect(latencyColor(100, thresholds: custom), AppColors.connecting);
      expect(latencyColor(199, thresholds: custom), AppColors.connecting);
    });

    test('returns disconnected color at yellow threshold and above', () {
      expect(latencyColor(200, thresholds: custom), AppColors.disconnected);
      expect(latencyColor(500, thresholds: custom), AppColors.disconnected);
    });
  });
}
