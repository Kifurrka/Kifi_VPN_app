import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/utils/singbox_config_builder.dart';
import 'package:vless_vpn_app/domain/entities/connection_settings.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

void main() {
  const builder = SingBoxConfigBuilder();

  final testServer = Server(
    id: 'test-id',
    name: 'Test Server',
    address: 'example.com',
    port: 443,
    uuid: '550e8400-e29b-41d4-a716-446655440000',
    flow: 'xtls-rprx-vision',
    security: 'reality',
    publicKey: 'testPublicKey123',
    shortId: 'abc123',
    fingerprint: 'chrome',
    serverName: 'apple.com',
    network: 'tcp',
  );

  group('SingBoxConfigBuilder', () {
    test('generates valid JSON', () {
      final json = builder.build(testServer);
      expect(() => jsonDecode(json), returnsNormally);
    });

    test('config contains vless outbound', () {
      final json = builder.build(testServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final outbounds = map['outbounds'] as List;
      final vless = outbounds.firstWhere((o) => o['type'] == 'vless');

      expect(vless['server'], 'example.com');
      expect(vless['server_port'], 443);
      expect(vless['uuid'], '550e8400-e29b-41d4-a716-446655440000');
      expect(vless.containsKey('flow'), isFalse);
    });

    test('config contains reality TLS settings', () {
      final json = builder.build(testServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final outbounds = map['outbounds'] as List;
      final vless = outbounds.firstWhere((o) => o['type'] == 'vless');
      final tls = vless['tls'] as Map<String, dynamic>;
      final reality = tls['reality'] as Map<String, dynamic>;

      expect(tls['enabled'], isTrue);
      expect(tls['server_name'], 'apple.com');
      expect(reality['public_key'], 'testPublicKey123');
      expect(reality['short_id'], 'abc123');
    });

    test('config contains TUN inbound', () {
      final json = builder.build(testServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final inbounds = map['inbounds'] as List;
      final tun = inbounds.firstWhere((i) => i['type'] == 'tun');

      expect(tun['auto_route'], isTrue);
    });

    test('applies custom MTU from connection settings', () {
      final json = builder.build(
        testServer,
        connectionSettings: const ConnectionSettings(mtu: 1300),
      );
      final map = jsonDecode(json) as Map<String, dynamic>;
      final tun = (map['inbounds'] as List).firstWhere((i) => i['type'] == 'tun');

      expect(tun['mtu'], 1300);
    });

    test('omits tls fragment when fragment disabled', () {
      final json = builder.build(testServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final vless =
          (map['outbounds'] as List).firstWhere((o) => o['type'] == 'vless');
      final tls = vless['tls'] as Map<String, dynamic>;

      expect(tls.containsKey('fragment'), isFalse);
      expect(tls.containsKey('record_fragment'), isFalse);
    });

    test('injects tls fragment bool fields when fragment enabled', () {
      final json = builder.build(
        testServer,
        connectionSettings: const ConnectionSettings(fragmentEnabled: true),
      );
      final map = jsonDecode(json) as Map<String, dynamic>;
      final vless =
          (map['outbounds'] as List).firstWhere((o) => o['type'] == 'vless');
      final tls = vless['tls'] as Map<String, dynamic>;

      expect(tls['enabled'], isTrue);
      expect(tls['insecure'], isFalse);
      expect(tls['fragment'], isTrue);
      expect(tls['record_fragment'], isFalse);
      expect(tls.containsKey('fragment_hint'), isFalse);
    });

    test('builds VMess outbound from imported link fields', () {
      final vmessServer = Server(
        id: 'vmess-id',
        name: 'VMess Backup',
        address: 'safe.k1f1.xyz',
        port: 8443,
        uuid: '550e8400-e29b-41d4-a716-446655440001',
        security: 'tls',
        serverName: 'safe.k1f1.xyz',
        network: 'ws',
        protocol: Server.protocolVmess,
        wsPath: '/ws',
        wsHost: 'safe.k1f1.xyz',
        encryption: 'auto',
      );

      final json = builder.build(vmessServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final outbounds = map['outbounds'] as List;
      final vmess = outbounds.firstWhere((o) => o['type'] == 'vmess');

      expect(vmess['tag'], 'cloudflare-backup');
      expect(vmess['server'], 'safe.k1f1.xyz');
      expect(vmess['server_port'], 8443);
      expect(vmess['security'], 'auto');
      expect(vmess['alter_id'], 0);

      final transport = vmess['transport'] as Map<String, dynamic>;
      expect(transport['type'], 'ws');
      expect(transport['path'], '/ws');
      expect((transport['headers'] as Map)['Host'], 'safe.k1f1.xyz');

      final tls = vmess['tls'] as Map<String, dynamic>;
      expect(tls['enabled'], isTrue);
      expect(tls['server_name'], 'safe.k1f1.xyz');
      expect((tls['utls'] as Map)['enabled'], isFalse);
      expect(tls.containsKey('fragment'), isFalse);
    });

    test('VLESS outbound omits WebSocket transport', () {
      final wsServer = testServer.copyWith(network: 'ws');
      final json = builder.build(wsServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final vless =
          (map['outbounds'] as List).firstWhere((o) => o['type'] == 'vless');

      expect(vless.containsKey('transport'), isFalse);
    });

    test('splits DNS into direct bootstrap and remote tunnel resolvers', () {
      final json = builder.build(testServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final dns = map['dns'] as Map<String, dynamic>;
      final servers = dns['servers'] as List;
      final rules = dns['rules'] as List;

      final direct = servers.firstWhere((s) => s['tag'] == 'dns-direct');
      expect(direct['address'], '1.1.1.1');
      expect(direct['detour'], 'direct');

      final remote = servers.firstWhere((s) => s['tag'] == 'dns-remote');
      expect(remote['address'], 'remote');
      expect(remote['detour'], 'vless-primary');

      expect(dns['final'], 'dns-remote');

      final bootstrapRule = rules.firstWhere(
        (r) => (r as Map)['domain'] != null,
      ) as Map<String, dynamic>;
      expect(bootstrapRule['domain'], ['vpn.k1f1.xyz', 'safe.k1f1.xyz']);
      expect(bootstrapRule['server'], 'dns-direct');

      final catchAll = rules.last as Map<String, dynamic>;
      expect(catchAll['server'], 'dns-remote');
      expect(catchAll['outbound'], 'any');
    });

    test('VMess uses link Host and SNI when present, k1f1 only as fallback', () {
      final vmessServer = Server(
        id: 'vmess-id',
        name: 'VMess Backup',
        address: '104.16.132.229',
        port: 8443,
        uuid: '550e8400-e29b-41d4-a716-446655440001',
        security: 'tls',
        serverName: 'custom.example.com',
        network: 'ws',
        protocol: Server.protocolVmess,
        wsPath: '/ws',
        wsHost: 'custom.example.com',
        encryption: 'auto',
      );

      final json = builder.build(vmessServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final vmess =
          (map['outbounds'] as List).firstWhere((o) => o['type'] == 'vmess');

      expect(vmess['server'], '104.16.132.229');
      expect(vmess['server_port'], 8443);

      final transport = vmess['transport'] as Map<String, dynamic>;
      expect((transport['headers'] as Map)['Host'], 'custom.example.com');

      final tls = vmess['tls'] as Map<String, dynamic>;
      expect(tls['server_name'], 'custom.example.com');
    });

    test('VMess falls back to k1f1 defaults when link fields are empty', () {
      final vmessServer = Server(
        id: 'vmess-id',
        name: 'VMess Backup',
        address: '',
        port: 0,
        uuid: '550e8400-e29b-41d4-a716-446655440001',
        security: 'tls',
        serverName: '',
        network: 'ws',
        protocol: Server.protocolVmess,
        wsPath: '',
        wsHost: '',
        encryption: 'auto',
      );

      final json = builder.build(vmessServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final vmess =
          (map['outbounds'] as List).firstWhere((o) => o['type'] == 'vmess');

      expect(
        ['104.16.132.229', '104.16.133.229', '172.67.73.4'],
        contains(vmess['server']),
      );
      expect(vmess['server_port'], 2053);

      final transport = vmess['transport'] as Map<String, dynamic>;
      expect((transport['headers'] as Map)['Host'], 'safe.k1f1.xyz');

      final tls = vmess['tls'] as Map<String, dynamic>;
      expect(tls['server_name'], 'safe.k1f1.xyz');
    });

    test('VLESS config has no fallback outbound and routes to vless-primary', () {
      final json = builder.build(testServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final outbounds = map['outbounds'] as List;

      expect(outbounds.any((o) => o['type'] == 'fallback'), isFalse);
      expect(outbounds.where((o) => o['type'] == 'vless').length, 1);

      final vless = outbounds.firstWhere((o) => o['type'] == 'vless');
      expect(vless['tag'], 'vless-primary');

      final route = map['route'] as Map<String, dynamic>;
      expect(route['final'], 'vless-primary');
    });

    test('VMess config routes DNS detour and final to cloudflare-backup', () {
      final vmessServer = Server(
        id: 'vmess-id',
        name: 'VMess',
        address: 'safe.k1f1.xyz',
        port: 8443,
        uuid: '550e8400-e29b-41d4-a716-446655440001',
        security: 'tls',
        network: 'ws',
        protocol: Server.protocolVmess,
        wsPath: '/ws',
      );

      final json = builder.build(vmessServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final outbounds = map['outbounds'] as List;

      expect(outbounds.any((o) => o['type'] == 'fallback'), isFalse);
      expect(outbounds.where((o) => o['type'] == 'vmess').length, 1);

      final route = map['route'] as Map<String, dynamic>;
      expect(route['final'], 'cloudflare-backup');

      final remote = (map['dns']['servers'] as List)
          .firstWhere((s) => s['tag'] == 'dns-remote');
      expect(remote['detour'], 'cloudflare-backup');
    });
  });

  group('SingBoxConfigBuilder.buildBatchUrlTestProbeConfig', () {
    test('N servers produce N proxy outbounds and one urltest group', () {
      final servers = [
        testServer,
        testServer.copyWith(id: 'id-2', name: 'Node 2'),
        testServer.copyWith(id: 'id-3', name: 'Node 3'),
      ];
      final json = builder.buildBatchUrlTestProbeConfig(
        servers,
        testUrl: 'https://www.gstatic.com/generate_204',
      );
      final map = jsonDecode(json) as Map<String, dynamic>;

      final inbounds = map['inbounds'] as List;
      expect(inbounds, hasLength(1));
      final probeInbound = inbounds.first as Map<String, dynamic>;
      expect(probeInbound['type'], 'mixed');
      expect(probeInbound['tag'], SingBoxConfigBuilder.probeCommandInboundTag);
      expect(probeInbound['listen'], '127.0.0.1');
      expect(probeInbound['listen_port'], SingBoxConfigBuilder.probeCommandInboundPort);

      final outbounds = map['outbounds'] as List;
      expect(outbounds.where((o) => o['type'] == 'vless').length, 3);

      final urltest = outbounds.firstWhere(
        (o) => o['tag'] == SingBoxConfigBuilder.urlTestGroupTag,
      ) as Map<String, dynamic>;
      expect(urltest['type'], 'urltest');
      expect(urltest['url'], 'https://www.gstatic.com/generate_204');
      expect(urltest['outbounds'], [
        'node-test-id',
        'node-id-2',
        'node-id-3',
      ]);
    });

    test('proxyOutboundTag is stable per server id', () {
      expect(
        SingBoxConfigBuilder.proxyOutboundTag(testServer),
        'node-test-id',
      );
    });

    test('includes service outbounds and routes final to direct', () {
      final json = builder.buildBatchUrlTestProbeConfig(
        [testServer],
        testUrl: PingTarget.telegram.testUrl,
      );
      final map = jsonDecode(json) as Map<String, dynamic>;
      final outbounds = map['outbounds'] as List;
      final tags = outbounds.map((o) => o['tag'] as String).toList();

      expect(tags, containsAll(['direct', 'block', 'dns-out']));
      expect((map['route'] as Map)['final'], 'direct');

      final urltest = outbounds.firstWhere((o) => o['type'] == 'urltest');
      expect(urltest['interval'], '1m');
      expect(urltest['idle_timeout'], '0m');
    });

    test('routes test domain through urltest with Google DoH DNS', () {
      final servers = [
        testServer,
        testServer.copyWith(id: 'id-2', name: 'Node 2'),
      ];
      final testUrl = PingTarget.telegram.testUrl;
      const testHost = 'api.telegram.org';

      final json = builder.buildBatchUrlTestProbeConfig(
        servers,
        testUrl: testUrl,
      );
      final map = jsonDecode(json) as Map<String, dynamic>;

      final routeRules = (map['route'] as Map)['rules'] as List;
      expect(routeRules, hasLength(1));
      expect((routeRules.first as Map)['domain'], [testHost]);
      expect(
        (routeRules.first as Map)['outbound'],
        SingBoxConfigBuilder.urlTestGroupTag,
      );

      final dns = map['dns'] as Map<String, dynamic>;
      final dnsServers = dns['servers'] as List;
      expect(dnsServers, hasLength(1));

      final remote = dnsServers.first as Map<String, dynamic>;
      expect(remote['tag'], 'dns-remote');
      expect(remote['address'], 'https://dns.google/dns-query');
      expect(remote['detour'], 'direct');

      expect(dns.containsKey('fakeip'), isFalse);
      expect(dns.containsKey('rules'), isFalse);
      expect(
        dnsServers.where((s) => (s as Map)['address'] == 'fakeip'),
        isEmpty,
      );
      expect(
        dnsServers.where((s) => (s as Map)['address'] == 'remote'),
        isEmpty,
      );
    });

    test('vmess servers use vmess outbound tags in urltest group', () {
      final vmess = testServer.copyWith(
        id: 'vmess-1',
        protocol: Server.protocolVmess,
      );
      final json = builder.buildBatchUrlTestProbeConfig(
        [vmess],
        testUrl: PingTarget.telegram.testUrl,
      );
      final map = jsonDecode(json) as Map<String, dynamic>;
      final outbounds = map['outbounds'] as List;

      expect(outbounds.any((o) => o['type'] == 'vmess'), isTrue);
      final urltest = outbounds.firstWhere((o) => o['type'] == 'urltest');
      expect(urltest['outbounds'], ['node-vmess-1']);
      expect(urltest['url'], PingTarget.telegram.testUrl);
    });
  });
}
