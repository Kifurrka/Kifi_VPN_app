import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/utils/singbox_config_builder.dart';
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

    test('uses default TUN MTU', () {
      final json = builder.build(testServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final tun = (map['inbounds'] as List).firstWhere((i) => i['type'] == 'tun');

      expect(tun['mtu'], AppConstants.tunMtu);
    });

    test('omits tls fragment', () {
      final json = builder.build(testServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final vless =
          (map['outbounds'] as List).firstWhere((o) => o['type'] == 'vless');
      final tls = vless['tls'] as Map<String, dynamic>;

      expect(tls.containsKey('fragment'), isFalse);
      expect(tls.containsKey('record_fragment'), isFalse);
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
        fingerprint: '',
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
      expect(tls['alpn'], ['http/1.1']);
      expect((tls['utls'] as Map)['enabled'], isFalse);
      expect(tls.containsKey('fragment'), isFalse);
    });

    test('VLESS XHTTP Reality outbound includes transport and TLS', () {
      final xhttpServer = testServer.copyWith(
        network: 'xhttp',
        wsPath: '/api',
        wsHost: 'cdn.example.com',
        xhttpMode: 'auto',
      );

      final json = builder.build(xhttpServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final vless =
          (map['outbounds'] as List).firstWhere((o) => o['type'] == 'vless');
      final transport = vless['transport'] as Map<String, dynamic>;
      final tls = vless['tls'] as Map<String, dynamic>;
      final reality = tls['reality'] as Map<String, dynamic>;

      expect(transport['type'], 'xhttp');
      expect(transport['path'], '/api');
      expect(transport['host'], 'cdn.example.com');
      expect(transport['mode'], 'packet-up');
      expect(tls['alpn'], ['h2', 'http/1.1']);
      expect(reality['enabled'], isTrue);
      expect(reality['public_key'], 'testPublicKey123');
    });

    test('VLESS XHTTP Reality includes spider_x when set', () {
      final xhttpServer = testServer.copyWith(
        network: 'xhttp',
        spiderX: '/spider-path',
      );

      final map = jsonDecode(builder.build(xhttpServer)) as Map<String, dynamic>;
      final vless =
          (map['outbounds'] as List).firstWhere((o) => o['type'] == 'vless');
      final reality =
          (vless['tls'] as Map)['reality'] as Map<String, dynamic>;

      expect(reality['spider_x'], '/spider-path');
    });

    test('VLESS XHTTP auto mode uses stream-up when downloadSettings present', () {
      final xhttpServer = testServer.copyWith(
        network: 'xhttp',
        xhttpMode: 'auto',
        xhttpExtra:
            '{"downloadSettings":{"address":"cdn.example.com","port":443,"path":"/dl"}}',
      );

      final map = jsonDecode(builder.build(xhttpServer)) as Map<String, dynamic>;
      final transport = ((map['outbounds'] as List)
              .firstWhere((o) => o['type'] == 'vless') as Map)['transport']
          as Map<String, dynamic>;

      expect(transport['mode'], 'stream-up');
      expect((transport['download'] as Map)['server'], 'cdn.example.com');
    });

    test('VLESS XHTTP VPN uses DoH DNS through proxy', () {
      final xhttpServer = testServer.copyWith(
        network: 'xhttp',
        serverName: 'apple.com',
        wsPath: '/xhttp',
      );

      final map = jsonDecode(builder.build(xhttpServer)) as Map<String, dynamic>;
      final dns = map['dns'] as Map<String, dynamic>;
      final remote = (dns['servers'] as List)
          .firstWhere((s) => (s as Map)['tag'] == 'dns-remote') as Map;

      expect(remote['address'], 'https://1.1.1.1/dns-query');
      expect(remote['detour'], 'vless-primary');

      final bootstrapRule = (dns['rules'] as List)
          .firstWhere((r) => (r as Map)['domain'] != null) as Map;
      expect(bootstrapRule['domain'], contains('apple.com'));

      final tun = ((map['inbounds'] as List).first) as Map<String, dynamic>;
      expect(tun['stack'], 'mixed');
    });

    test('VLESS XHTTP applies extra transport tuning from share link', () {
      final xhttpServer = testServer.copyWith(
        network: 'xhttp',
        wsPath: '/api',
        xhttpExtra:
            '{"scMaxEachPostBytes":"1000000","scMinPostsIntervalMs":"30","xmux":{"maxConcurrency":4}}',
      );

      final map = jsonDecode(builder.build(xhttpServer)) as Map<String, dynamic>;
      final vless =
          (map['outbounds'] as List).firstWhere((o) => o['type'] == 'vless');
      final transport = vless['transport'] as Map<String, dynamic>;

      expect(transport['scMaxEachPostBytes'], '1000000');
      expect(transport['scMinPostsIntervalMs'], '30');
      expect((transport['xmux'] as Map)['max_connections'], 4);
    });

    test('VLESS TCP Reality uses concrete tunnel DNS upstream', () {
      final map = jsonDecode(builder.build(testServer)) as Map<String, dynamic>;
      final remote = ((map['dns'] as Map)['servers'] as List)
          .firstWhere((s) => (s as Map)['tag'] == 'dns-remote') as Map;

      expect(remote['address'], '1.1.1.1');
      expect(remote['detour'], 'vless-primary');
    });

    test('VLESS outbound includes WebSocket transport', () {
      final wsServer = testServer.copyWith(
        network: 'ws',
        wsPath: '/vless-ws',
        wsHost: 'ws.example.com',
      );
      final json = builder.build(wsServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final vless =
          (map['outbounds'] as List).firstWhere((o) => o['type'] == 'vless');

      final transport = vless['transport'] as Map<String, dynamic>;
      expect(transport['type'], 'ws');
      expect(transport['path'], '/vless-ws');
      expect((transport['headers'] as Map)['Host'], 'ws.example.com');
    });

    test('VMess TLS+WS with fingerprint includes ALPN and uTLS', () {
      final vmessServer = Server(
        id: 'vmess-fp',
        name: 'VMess FP',
        address: 'vmess.host',
        port: 443,
        uuid: '550e8400-e29b-41d4-a716-446655440002',
        security: 'tls',
        serverName: 'vmess.host',
        network: 'ws',
        protocol: Server.protocolVmess,
        wsPath: '/ws',
        wsHost: 'vmess.host',
        fingerprint: 'chrome',
      );

      final json = builder.build(vmessServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final vmess =
          (map['outbounds'] as List).firstWhere((o) => o['type'] == 'vmess');
      final tls = vmess['tls'] as Map<String, dynamic>;

      expect(tls['alpn'], ['http/1.1']);
      expect((tls['utls'] as Map)['enabled'], isTrue);
      expect((tls['utls'] as Map)['fingerprint'], 'chrome');
    });

    test('builds trojan outbound with ws transport', () {
      final trojan = Server(
        id: 'trojan-id',
        name: 'Trojan',
        address: 'trojan.host',
        port: 443,
        uuid: '',
        protocol: Server.protocolTrojan,
        password: 'secret',
        serverName: 'trojan.host',
        network: 'ws',
        wsPath: '/trojan-ws',
        wsHost: 'trojan.host',
      );

      final map = jsonDecode(builder.build(trojan)) as Map<String, dynamic>;
      final trojanOutbound = (map['outbounds'] as List)
          .firstWhere((o) => o['type'] == 'trojan') as Map<String, dynamic>;

      expect(trojanOutbound['password'], 'secret');
      final transport = trojanOutbound['transport'] as Map<String, dynamic>;
      expect(transport['type'], 'ws');
      expect(transport['path'], '/trojan-ws');
      expect((trojanOutbound['tls'] as Map)['server_name'], 'trojan.host');
    });

    test('builds hysteria2 and tuic outbounds', () {
      final hy2 = Server(
        id: 'hy2',
        name: 'Hy2',
        address: 'hy2.host',
        port: 443,
        uuid: '',
        protocol: Server.protocolHysteria2,
        password: 'pw',
        serverName: 'hy2.host',
        obfsType: 'salamander',
        obfsPassword: 'obfs',
      );
      final tuic = Server(
        id: 'tuic',
        name: 'TUIC',
        address: 'tuic.host',
        port: 443,
        uuid: 'uuid',
        protocol: Server.protocolTuic,
        password: 'pw',
        alpn: 'h3',
      );

      final hy2Map = jsonDecode(builder.build(hy2)) as Map<String, dynamic>;
      final hy2Outbound = (hy2Map['outbounds'] as List)
          .firstWhere((o) => o['type'] == 'hysteria2');
      expect(hy2Outbound['password'], 'pw');
      expect((hy2Outbound['obfs'] as Map)['type'], 'salamander');
      // No bandwidth in the link -> fields omitted so the client stays on BBR.
      expect(hy2Outbound.containsKey('up_mbps'), isFalse);
      expect(hy2Outbound.containsKey('down_mbps'), isFalse);

      final tuicMap = jsonDecode(builder.build(tuic)) as Map<String, dynamic>;
      final tuicOutbound = (tuicMap['outbounds'] as List)
          .firstWhere((o) => o['type'] == 'tuic');
      expect((tuicOutbound['tls'] as Map)['alpn'], ['h3']);
    });

    test('Hysteria2 preserves explicit bandwidth from link', () {
      final hy2 = Server(
        id: 'hy2',
        name: 'Hy2',
        address: 'hy2.host',
        port: 443,
        uuid: '',
        protocol: Server.protocolHysteria2,
        password: 'pw',
        serverName: 'hy2.host',
        upMbps: 50,
        downMbps: 200,
      );

      final map = jsonDecode(builder.build(hy2)) as Map<String, dynamic>;
      final outbound = (map['outbounds'] as List)
          .firstWhere((o) => o['type'] == 'hysteria2');
      expect(outbound['up_mbps'], 50);
      expect(outbound['down_mbps'], 200);
    });

    test('Hysteria2 uses DoH DNS upstream through proxy detour', () {
      final hy2 = Server(
        id: 'hy2',
        name: 'Hy2',
        address: 'hy2.host',
        port: 443,
        uuid: '',
        protocol: Server.protocolHysteria2,
        password: 'pw',
        serverName: 'hy2.host',
      );

      final map = jsonDecode(builder.build(hy2)) as Map<String, dynamic>;
      final remote = ((map['dns'] as Map)['servers'] as List)
          .firstWhere((s) => (s as Map)['tag'] == 'dns-remote') as Map;

      expect(remote['address'], 'https://1.1.1.1/dns-query');
      expect(remote['detour'], 'vless-primary');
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
      expect(remote['address'], '1.1.1.1');
      expect(remote['detour'], 'vless-primary');

      expect(dns['final'], 'dns-remote');

      final bootstrapRule = rules.firstWhere(
        (r) => (r as Map)['domain'] != null,
      ) as Map<String, dynamic>;
      expect(bootstrapRule['domain'], [
        'vpn.k1f1.xyz',
        'safe.k1f1.xyz',
        'apple.com',
        'example.com',
      ]);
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
        fingerprint: '',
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
        fingerprint: '',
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

    test('Android route bypasses VK domains to direct', () {
      if (Platform.isWindows || Platform.isMacOS) {
        // isDesktopVpn is true on desktop hosts — VK bypass is Android-only.
        return;
      }
      final json = builder.build(testServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final rules = (map['route'] as Map)['rules'] as List;

      final vkBypass = rules.cast<Map<String, dynamic>>().firstWhere(
        (r) => r['domain_suffix'] != null,
        orElse: () => throw StateError('VK domain_suffix bypass rule missing'),
      );
      expect(vkBypass['outbound'], 'direct');
      expect(vkBypass['domain_suffix'], contains('vk.com'));
      expect(vkBypass['domain_suffix'], contains('vk.ru'));
      expect(vkBypass['domain_suffix'], contains('vkuserphoto.ru'));
      expect(vkBypass['domain_suffix'], contains('okcdn.ru'));
    });

    test('vk_turn_proxy uses single wireguard outbound via hub port 9000', () {
      final server = Server(
        id: AppConstants.vkTurnProxyServerId,
        name: 'VK TURN',
        address: '203.0.113.1',
        port: 9000,
        uuid: '',
        protocol: Server.protocolVkTurnProxy,
        password: 'wg-private-key',
        publicKey: 'wg-peer-public-key',
        wsHost: '10.0.0.2/32',
      );

      final json = builder.build(
        server,
        turnBypassIps: const ['198.51.100.10/32'],
        vkTurnProxyMtu: 1360,
        vkTurnProxyDns: '1.1.1.1',
      );
      final map = jsonDecode(json) as Map<String, dynamic>;
      final outbounds = map['outbounds'] as List;
      final wgOutbounds =
          outbounds.where((o) => o['type'] == 'wireguard').toList();
      expect(wgOutbounds.length, 1);
      expect(outbounds.where((o) => o['type'] == 'loadbalance'), isEmpty);

      final wg = wgOutbounds.single as Map<String, dynamic>;
      expect(wg['tag'], AppConstants.vkTurnWgOutboundTag(0));
      expect(wg['detour'], 'direct');
      expect(wg['server'], '127.0.0.1');
      expect(wg['server_port'], AppConstants.vkTurnListenBasePort);
      expect(wg['private_key'], 'wg-private-key');
      expect(wg['peer_public_key'], 'wg-peer-public-key');
      expect(wg['mtu'], 1360);

      final dnsOut = outbounds.firstWhere((o) => o['tag'] == 'dns-out');
      // libbox rejects detour on type:dns outbound; DNS isolation uses server detour + route rules.
      expect(dnsOut.containsKey('detour'), isFalse);

      final inbounds = map['inbounds'] as List;
      if (!Platform.isWindows && !Platform.isMacOS) {
        final tun = inbounds.first as Map<String, dynamic>;
        expect(tun['address'], [AppConstants.tunAddress]);
        expect(tun.containsKey('inet6_address'), isFalse);
        expect(tun['mtu'], 1360);
        expect(tun['exclude_package'], contains('com.vpnapp'));
      }

      if (!Platform.isWindows && !Platform.isMacOS) {
        final rules = (map['route'] as Map)['rules'] as List;
        final domainBypass = rules.first as Map<String, dynamic>;
        expect(domainBypass['outbound'], 'direct');
        expect(domainBypass['domain_suffix'], contains('vk.com'));
        expect(domainBypass['domain_suffix'], contains('wb.ru'));

        final bridgeDnsDirectBypass = rules.cast<Map<String, dynamic>>().where(
          (r) =>
              r['outbound'] == 'direct' &&
              (r['ip_cidr'] as List?)?.contains('8.8.8.8/32') == true,
        );
        expect(
          bridgeDnsDirectBypass,
          isEmpty,
          reason: 'resolver IPs must route via wg-out-0 in full mode',
        );

        final localhostBypass = rules.cast<Map<String, dynamic>>().firstWhere(
          (r) => (r['ip_cidr'] as List?)?.contains('127.0.0.0/8') == true,
        );
        expect(localhostBypass['outbound'], 'direct');
        expect(localhostBypass['ip_cidr'], contains('127.0.0.0/8'));

        final route = map['route'] as Map<String, dynamic>;
        expect(route['override_android_vpn'], isTrue);
        expect(route['final'], AppConstants.vkTurnWgOutboundTag(0));

        final directBypass = rules.cast<Map<String, dynamic>>().firstWhere(
          (r) =>
              (r['ip_cidr'] as List?)?.contains('198.51.100.10/32') ?? false,
          orElse: () => throw StateError(
            'TURN/VPS bypass rule missing for vk_turn_proxy',
          ),
        );
        expect(directBypass['outbound'], 'direct');
        expect(
          (directBypass['ip_cidr'] as List).cast<String>(),
          containsAll([
            '203.0.113.1/32',
            '198.51.100.10/32',
          ]),
        );
        expect(
          (directBypass['ip_cidr'] as List).cast<String>(),
          isNot(contains('1.1.1.1/32')),
        );

        final dnsProtocolRule = rules.cast<Map<String, dynamic>>().firstWhere(
          (r) => r['protocol'] == 'dns',
          orElse: () => throw StateError('protocol:dns rule missing'),
        );
        expect(dnsProtocolRule['outbound'], 'dns-out');

        final dnsPinRule = rules.cast<Map<String, dynamic>>().firstWhere(
          (r) =>
              (r['ip_cidr'] as List?)?.contains('8.8.8.8/32') == true &&
              r['outbound'] == AppConstants.vkTurnWgOutboundTag(0),
          orElse: () => throw StateError('DNS pin to wg-out-0 missing'),
        );
        expect(dnsPinRule['ip_cidr'], contains('1.1.1.1/32'));
      }

      final dns = map['dns'] as Map<String, dynamic>;
      expect(dns['final'], 'dns-direct');
      final directDns = (dns['servers'] as List)
          .firstWhere((s) => (s as Map)['tag'] == 'dns-direct');
      expect(directDns['address'], '1.1.1.1');
      expect(directDns['detour'], AppConstants.vkTurnWgOutboundTag(0));

      final direct = outbounds.firstWhere((o) => o['type'] == 'direct');
      expect(direct['network_strategy'], 'default');
    });

    test('vk_turn_proxy bootstrap omits wireguard and routes final to direct', () {
      final server = Server(
        id: AppConstants.vkTurnProxyServerId,
        name: 'VK TURN',
        address: '203.0.113.1',
        port: 9000,
        uuid: '',
        protocol: Server.protocolVkTurnProxy,
        password: 'wg-private-key',
        publicKey: 'wg-peer-public-key',
        wsHost: '10.0.0.2/32',
      );

      final json = builder.build(server, vkTurnBootstrap: true);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final outbounds = map['outbounds'] as List;
      expect(outbounds.where((o) => o['type'] == 'wireguard'), isEmpty);
      expect(outbounds.where((o) => o['type'] == 'direct').length, 1);

      final route = map['route'] as Map<String, dynamic>;
      expect(route['final'], 'direct');

      if (!Platform.isWindows && !Platform.isMacOS) {
        final rules = (route['rules'] as List).cast<Map<String, dynamic>>();
        final bridgeDnsBypass = rules.firstWhere(
          (r) =>
              r['outbound'] == 'direct' &&
              (r['ip_cidr'] as List?)?.contains('8.8.8.8/32') == true,
          orElse: () => throw StateError('bootstrap bridge DNS bypass missing'),
        );
        expect(bridgeDnsBypass['ip_cidr'], contains('77.88.8.8/32'));
      }

      final dns = map['dns'] as Map<String, dynamic>;
      final directDns = (dns['servers'] as List)
          .firstWhere((s) => (s as Map)['tag'] == 'dns-direct');
      expect(directDns['detour'], 'direct');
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
        fingerprint: '',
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

  group('SingBoxConfigBuilder.buildSingleOutboundProbeConfig', () {
    test('routes all traffic through one proxy outbound', () {
      final json = builder.buildSingleOutboundProbeConfig(testServer);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final route = map['route'] as Map<String, dynamic>;
      expect(route['final'], 'node-test-id');
      final outbounds = map['outbounds'] as List;
      expect(outbounds.where((o) => o['type'] == 'vless').length, 1);
    });

    test('xhttp probe bootstraps proxy hostnames in DNS', () {
      final xhttp = testServer.copyWith(
        network: 'xhttp',
        serverName: 'apple.com',
        wsHost: 'cdn.example.com',
        wsPath: '/api',
      );
      final map =
          jsonDecode(builder.buildSingleOutboundProbeConfig(xhttp))
              as Map<String, dynamic>;
      final dnsRules = (map['dns'] as Map)['rules'] as List;
      final bootstrapDomains = (dnsRules.first as Map)['domain'] as List;
      expect(bootstrapDomains, contains('apple.com'));
      expect(bootstrapDomains, contains('cdn.example.com'));
    });
  });

  test('VLESS WS TLS outbound includes ALPN http/1.1', () {
    final wsServer = testServer.copyWith(
      security: 'tls',
      network: 'ws',
      wsPath: '/ws',
      wsHost: 'cdn.example.com',
      serverName: 'cdn.example.com',
      flow: '',
      publicKey: '',
      shortId: '',
    );
    final outbound = builder.buildOutboundMap(wsServer);
    final tls = outbound['tls'] as Map<String, dynamic>;
    final transport = outbound['transport'] as Map<String, dynamic>;
    expect(tls['enabled'], isTrue);
    expect(tls['alpn'], ['http/1.1']);
    expect(transport['type'], 'ws');
  });

  test('Hysteria2 outbound defaults tls alpn to h3', () {
    final hy2 = Server(
      id: 'hy2',
      name: 'Hy2',
      address: 'host',
      port: 443,
      uuid: '',
      protocol: Server.protocolHysteria2,
      password: 'pw',
    );
    final outbound = builder.buildOutboundMap(hy2);
    final tls = outbound['tls'] as Map<String, dynamic>;
    expect(tls['alpn'], ['h3']);
  });

  test('Hysteria2 obfs block omitted when obfsPassword is empty', () {
    final hy2 = Server(
      id: 'hy2',
      name: 'Hy2',
      address: 'host',
      port: 443,
      uuid: '',
      protocol: Server.protocolHysteria2,
      password: 'pw',
      obfsType: 'salamander',
      obfsPassword: '',
    );
    final outbound = builder.buildOutboundMap(hy2);
    expect(outbound.containsKey('obfs'), isFalse);
  });

  test('Hysteria2 outbound includes server_ports and bandwidth', () {
    final hy2 = Server(
      id: 'hy2',
      name: 'Hy2',
      address: 'host',
      port: 443,
      uuid: '',
      protocol: Server.protocolHysteria2,
      password: 'pw',
      serverPorts: '1000-2000',
      upMbps: 50,
      downMbps: 100,
      pinSha256: 'pin',
      alpn: 'h3',
    );
    final outbound = builder.buildOutboundMap(hy2);
    expect(outbound['server_ports'], ['1000-2000']);
    expect(outbound['up_mbps'], 50);
    expect(outbound['down_mbps'], 100);
    final tls = outbound['tls'] as Map<String, dynamic>;
    expect(tls['pin_sha256'], 'pin');
    expect(tls['alpn'], ['h3']);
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

    test('includes service outbounds, dns route rule, and routes final to direct', () {
      final json = builder.buildBatchUrlTestProbeConfig(
        [testServer],
        testUrl: PingTarget.telegram.testUrl,
      );
      final map = jsonDecode(json) as Map<String, dynamic>;
      final outbounds = map['outbounds'] as List;
      final tags = outbounds.map((o) => o['tag'] as String).toList();

      expect(tags, containsAll(['direct', 'block', 'dns-out']));
      final route = map['route'] as Map<String, dynamic>;
      expect(route['final'], 'direct');
      final rules = route['rules'] as List;
      expect(rules, isNotEmpty);
      expect((rules.first as Map)['protocol'], 'dns');
      expect((rules.first as Map)['outbound'], 'dns-out');

      final urltest = outbounds.firstWhere((o) => o['type'] == 'urltest');
      expect(urltest['interval'], '1m');
      expect(urltest['idle_timeout'], '0m');
      expect(urltest['tolerance'], 1);
    });

    test('probe DNS bootstraps proxy hostnames from servers in batch', () {
      final servers = [
        testServer.copyWith(serverName: 'apple.com'),
        testServer.copyWith(id: 'id-2', name: 'Node 2', wsHost: 'cdn.example.com'),
      ];
      final testUrl = PingTarget.telegram.testUrl;

      final json = builder.buildBatchUrlTestProbeConfig(
        servers,
        testUrl: testUrl,
      );
      final map = jsonDecode(json) as Map<String, dynamic>;

      final dns = map['dns'] as Map<String, dynamic>;
      final dnsRules = dns['rules'] as List;
      expect(dnsRules, hasLength(1));
      final bootstrapDomains = (dnsRules.first as Map)['domain'] as List;
      expect(bootstrapDomains, contains('apple.com'));
      expect(bootstrapDomains, contains('cdn.example.com'));
    });

    test('excludes xhttp servers from batch urltest outbounds by default', () {
      final xhttp = testServer.copyWith(
        id: 'xhttp-1',
        network: 'xhttp',
        wsPath: '/api',
      );
      final json = builder.buildBatchUrlTestProbeConfig(
        [testServer, xhttp],
        testUrl: PingTarget.telegram.testUrl,
      );
      final map = jsonDecode(json) as Map<String, dynamic>;
      final outbounds = map['outbounds'] as List;

      expect(outbounds.where((o) => o['type'] == 'vless').length, 1);
      final urltest = outbounds.firstWhere((o) => o['type'] == 'urltest');
      expect(urltest['outbounds'], ['node-test-id']);
    });

    test('allowXhttp includes xhttp outbounds in batch urltest group', () {
      final xhttp = testServer.copyWith(
        id: 'xhttp-1',
        network: 'xhttp',
        wsPath: '/api',
      );
      final json = builder.buildBatchUrlTestProbeConfig(
        [xhttp],
        testUrl: PingTarget.telegram.testUrl,
        allowXhttp: true,
      );
      final map = jsonDecode(json) as Map<String, dynamic>;
      final outbounds = map['outbounds'] as List;

      expect(outbounds.where((o) => o['type'] == 'vless').length, 1);
      final urltest = outbounds.firstWhere((o) => o['type'] == 'urltest');
      expect(urltest['outbounds'], ['node-xhttp-1']);
    });

    test('probe DNS uses direct resolvers with DoH fallback', () {
      final servers = [
        testServer,
        testServer.copyWith(id: 'id-2', name: 'Node 2'),
      ];

      final json = builder.buildBatchUrlTestProbeConfig(
        servers,
        testUrl: PingTarget.telegram.testUrl,
      );
      final map = jsonDecode(json) as Map<String, dynamic>;

      final dns = map['dns'] as Map<String, dynamic>;
      final dnsServers = dns['servers'] as List;
      expect(dnsServers, hasLength(3));

      final direct = dnsServers.firstWhere(
        (s) => (s as Map)['address'] == '1.1.1.1',
      ) as Map<String, dynamic>;
      expect(direct['detour'], 'direct');

      final remote = dnsServers.firstWhere(
        (s) => (s as Map)['address'] == 'https://dns.google/dns-query',
      ) as Map<String, dynamic>;
      expect(remote['tag'], 'dns-remote');
      expect(remote['detour'], 'direct');
      expect(dns['final'], 'dns-direct');

      expect(dns.containsKey('fakeip'), isFalse);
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
        fingerprint: '',
        security: 'tls',
        network: 'ws',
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
