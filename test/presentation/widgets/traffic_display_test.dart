import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/ping_thresholds.dart';
import 'package:vless_vpn_app/presentation/widgets/latency_badge.dart';
import 'package:vless_vpn_app/presentation/widgets/traffic_display.dart';

void main() {
  testWidgets('shows ping spinners when isNodePinging and isTargetPinging',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: SizedBox(
            width: 280,
            child: TrafficDisplay(
              uploadBytesPerSec: 1024,
              downloadBytesPerSec: 2048,
              hasNodeResult: true,
              hasTargetResult: true,
              isNodePinging: true,
              isTargetPinging: true,
              pingTarget: PingTarget.telegram,
              pingThresholds: PingThresholds.defaults,
            ),
          ),
        ),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('does not overflow at narrow width with large text scale',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
          child: Scaffold(
            body: SizedBox(
              width: 320,
              child: TrafficDisplay(
                uploadBytesPerSec: 999999,
                downloadBytesPerSec: 999999,
                totalUploadBytes: 999999999,
                totalDownloadBytes: 999999999,
                hasNodeResult: true,
                hasTargetResult: true,
                nodeLatencyMs: 42,
                targetLatencyMs: 120,
                pingTarget: PingTarget.telegram,
                pingThresholds: PingThresholds.defaults,
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.byType(LatencyBadge), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('centers ping badges horizontally in the panel', (tester) async {
    const panelWidth = 320.0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: panelWidth,
              child: TrafficDisplay(
                uploadBytesPerSec: 0,
                downloadBytesPerSec: 0,
                hasNodeResult: true,
                hasTargetResult: true,
                nodeLatencyMs: 10,
                targetLatencyMs: 20,
                pingTarget: PingTarget.telegram,
                pingThresholds: PingThresholds.defaults,
              ),
            ),
          ),
        ),
      ),
    );

    final panelCenter = tester.getCenter(find.byType(TrafficDisplay));
    final badges = find.byType(LatencyBadge);
    expect(badges, findsNWidgets(2));

    final firstCenter = tester.getCenter(badges.first);
    final secondCenter = tester.getCenter(badges.at(1));
    final badgesMidpoint = Offset(
      (firstCenter.dx + secondCenter.dx) / 2,
      (firstCenter.dy + secondCenter.dy) / 2,
    );

    expect((badgesMidpoint.dx - panelCenter.dx).abs(), lessThan(8));
    expect(tester.takeException(), isNull);
  });
}
