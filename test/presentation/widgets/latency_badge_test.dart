import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/presentation/widgets/latency_badge.dart';

void main() {
  group('latencyColor', () {
    test('returns disconnected color for null', () {
      expect(latencyColor(null), AppColors.disconnected);
    });

    test('returns connected color below 150ms', () {
      expect(latencyColor(100), AppColors.connected);
      expect(latencyColor(149), AppColors.connected);
    });

    test('returns connecting color between 150 and 350ms', () {
      expect(latencyColor(150), AppColors.connecting);
      expect(latencyColor(349), AppColors.connecting);
    });

    test('returns disconnected color at 350ms and above', () {
      expect(latencyColor(350), AppColors.disconnected);
      expect(latencyColor(500), AppColors.disconnected);
    });
  });
}
