import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';
import 'package:vless_vpn_app/presentation/pages/home/home_page.dart';

void main() {
  final server = Server(
    id: 'id-1',
    name: 'Test',
    address: 'host.com',
    port: 443,
    uuid: 'uuid-1',
  );
  const splitConfig = SplitTunnelConfig();

  test('buildRecommendedServerConnectionEvent uses connect when disconnected', () {
    final event = buildRecommendedServerConnectionEvent(
      vpnState: VpnConnectionState.initial(),
      server: server,
      splitConfig: splitConfig,
    );

    expect(event, isA<VpnConnectRequested>());
  });

  test('buildRecommendedServerConnectionEvent uses switch when connected', () {
    final event = buildRecommendedServerConnectionEvent(
      vpnState: const VpnConnectionState(
        vpnStatus: VpnStatus(status: VpnConnectionStatus.connected),
      ),
      server: server,
      splitConfig: splitConfig,
    );

    expect(event, isA<VpnSwitchServerRequested>());
  });

  test('buildRecommendedServerConnectionEvent skips vpn event when connecting', () {
    final event = buildRecommendedServerConnectionEvent(
      vpnState: const VpnConnectionState(
        vpnStatus: VpnStatus(status: VpnConnectionStatus.connecting),
      ),
      server: server,
      splitConfig: splitConfig,
    );

    expect(event, isNull);
  });
}
