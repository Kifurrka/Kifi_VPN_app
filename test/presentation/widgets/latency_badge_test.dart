import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/presentation/widgets/latency_badge.dart';

void main() {
  testWidgets('UDP unavailable label uses neutral gray, not error red', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Builder(
          builder: (context) {
            return LatencyBadge(
              isPinging: false,
              hasResult: true,
              latencyMs: null,
              prefix: 'Node',
              unavailableLabel: 'UDP',
            );
          },
        ),
      ),
    );

    final text = tester.widget<Text>(find.text('Node: UDP'));
    expect(text.style?.color, AppColors.textSecondaryDark);
    expect(text.style?.color, isNot(AppColors.disconnected));
  });
}
