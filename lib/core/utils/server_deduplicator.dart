import 'dart:io';

import 'package:vless_vpn_app/domain/entities/server.dart';

/// Removes subscription duplicates where the same node appears as IP and domain.
class ServerDeduplicator {
  const ServerDeduplicator._();

  /// Stable node identity per protocol.
  static String identityKey(Server server) {
    return switch (server.protocol) {
      Server.protocolVless || Server.protocolVmess =>
        '${server.protocol}|${server.port}|${server.uuid}',
      Server.protocolTrojan || Server.protocolHysteria2 =>
        '${server.protocol}|${server.port}|${server.password}',
      Server.protocolTuic =>
        '${server.protocol}|${server.port}|${server.uuid}|${server.password}',
      _ => '${server.protocol}|${server.port}|${server.uuid}|${server.password}',
    };
  }

  static bool shouldDeduplicateForSubscription({
    required String subscriptionUrl,
    String? sourceGroup,
  }) =>
      subscriptionUrl.contains('k1f1.xyz') ||
      (sourceGroup?.contains('k1f1.xyz') ?? false);

  static bool isIpAddress(String host) {
    try {
      InternetAddress(host);
      return true;
    } catch (_) {
      return false;
    }
  }

  static List<Server> deduplicateDomainOverIp(List<Server> servers) {
    final grouped = <String, List<Server>>{};
    for (final server in servers) {
      grouped.putIfAbsent(identityKey(server), () => []).add(server);
    }

    final result = <Server>[];
    for (final group in grouped.values) {
      if (group.length == 1) {
        result.add(group.first);
        continue;
      }

      final domains = group.where((s) => !isIpAddress(s.address)).toList();
      if (domains.isNotEmpty) {
        result.add(domains.first);
      } else {
        result.add(group.first);
      }
    }

    return result;
  }

  /// True when subscription refresh should rewrite an existing node.
  static bool configChanged(Server a, Server b) =>
      a.name != b.name ||
      a.address != b.address ||
      a.port != b.port ||
      a.password != b.password ||
      a.uuid != b.uuid ||
      a.security != b.security ||
      a.publicKey != b.publicKey ||
      a.shortId != b.shortId ||
      a.serverName != b.serverName ||
      a.spiderX != b.spiderX ||
      a.flow != b.flow ||
      a.network != b.network ||
      a.serviceName != b.serviceName ||
      a.protocol != b.protocol ||
      a.wsPath != b.wsPath ||
      a.wsHost != b.wsHost ||
      a.xhttpMode != b.xhttpMode ||
      a.xhttpExtra != b.xhttpExtra ||
      a.alterId != b.alterId ||
      a.encryption != b.encryption ||
      a.tlsInsecure != b.tlsInsecure ||
      a.fingerprint != b.fingerprint ||
      a.obfsType != b.obfsType ||
      a.obfsPassword != b.obfsPassword ||
      a.congestionControl != b.congestionControl ||
      a.alpn != b.alpn ||
      a.serverPorts != b.serverPorts ||
      a.pinSha256 != b.pinSha256 ||
      a.upMbps != b.upMbps ||
      a.downMbps != b.downMbps ||
      a.udpOverStream != b.udpOverStream ||
      a.zeroRttHandshake != b.zeroRttHandshake;

  static List<String> findIpDuplicateIds(
    List<Server> stored,
    List<Server> reference,
  ) {
    final domainKeys = reference
        .where((s) => !isIpAddress(s.address))
        .map(identityKey)
        .toSet();

    return stored
        .where(
          (s) =>
              isIpAddress(s.address) && domainKeys.contains(identityKey(s)),
        )
        .map((s) => s.id)
        .toList();
  }
}
