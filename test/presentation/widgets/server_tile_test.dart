import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/ping_thresholds.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/presentation/widgets/server_tile.dart';

void main() {
  final server = Server(
    id: 'id-1',
    name: 'Very Long Server Name That Should Ellipsize',
    address: '2001:0db8:85a3:0000:0000:8a2e:0370:7334',
    port: 443,
    uuid: 'uuid-1',
  );

  Widget wrap({
    required double width,
    required ServerTile tile,
    double textScale = 1.0,
  }) {
    return MaterialApp(
      theme: AppTheme.dark(),
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: SizedBox(width: width, child: tile),
        ),
      ),
    );
  }

  ServerTile buildTile({ServerTilePingOverride? pingOverride}) {
    return ServerTile(
      server: server,
      isSelected: false,
      onTap: () {},
      onDelete: () {},
      pingTarget: PingTarget.telegram,
      pingThresholds: PingThresholds.defaults,
      pingOverride: pingOverride,
    );
  }

  testWidgets('does not overflow at 280px with full ping values', (tester) async {
    await tester.pumpWidget(
      wrap(
        width: 280,
        tile: buildTile(
          pingOverride: const ServerTilePingOverride(
            latencyMs: 999,
            hasPingResult: true,
            targetLatencyMs: 999,
            hasTargetPingResult: true,
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('does not overflow at 240px while pinging', (tester) async {
    await tester.pumpWidget(
      wrap(
        width: 240,
        tile: buildTile(
          pingOverride: const ServerTilePingOverride(
            isPinging: true,
            isTargetPinging: false,
            hasPingResult: false,
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('does not overflow at 200px with placeholders', (tester) async {
    await tester.pumpWidget(
      wrap(
        width: 200,
        tile: buildTile(
          pingOverride: const ServerTilePingOverride(),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('does not overflow at text scale 1.5', (tester) async {
    await tester.pumpWidget(
      wrap(
        width: 280,
        textScale: 1.5,
        tile: buildTile(
          pingOverride: const ServerTilePingOverride(
            latencyMs: 120,
            hasPingResult: true,
            targetLatencyMs: 340,
            hasTargetPingResult: true,
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
