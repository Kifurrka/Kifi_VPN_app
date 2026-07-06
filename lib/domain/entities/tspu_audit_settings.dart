import 'package:equatable/equatable.dart';

/// Configurable parameters for TSPU network forensic audit.
class TspuAuditSettings extends Equatable {
  final String ruvdsIp;
  final String foreignTestIp;
  final int customPort;
  final String balancerIp;
  final String domainFrontingHost;
  final int timeoutSec;
  final List<String> systemDnsHosts;
  final List<String> dnsServers;
  final List<String> whitelistUrls;

  const TspuAuditSettings({
    this.ruvdsIp = '',
    this.foreignTestIp = '88.218.122.81',
    this.customPort = 8448,
    this.balancerIp = '213.59.253.7',
    this.domainFrontingHost = 'yandex.ru',
    this.timeoutSec = 5,
    this.systemDnsHosts = const ['play.google.com', 'apple.com'],
    this.dnsServers = const ['8.8.8.8', '1.1.1.1'],
    this.whitelistUrls = const [
      'https://www.gosuslugi.ru',
      'https://pfr.gov.ru',
      'https://www.nalog.gov.ru',
      'https://mos.ru',
    ],
  });

  static const TspuAuditSettings defaults = TspuAuditSettings();

  Duration get timeout => Duration(seconds: timeoutSec.clamp(3, 30));

  bool get canRunAudit {
    final ip = ruvdsIp.trim();
    if (ip.isEmpty) return false;
    return _isValidIp(ip);
  }

  static bool _isValidIp(String value) {
    final parts = value.split('.');
    if (parts.length != 4) return false;
    for (final part in parts) {
      final n = int.tryParse(part);
      if (n == null || n < 0 || n > 255) return false;
    }
    return true;
  }

  TspuAuditSettings copyWith({
    String? ruvdsIp,
    String? foreignTestIp,
    int? customPort,
    String? balancerIp,
    String? domainFrontingHost,
    int? timeoutSec,
    List<String>? systemDnsHosts,
    List<String>? dnsServers,
    List<String>? whitelistUrls,
  }) {
    return TspuAuditSettings(
      ruvdsIp: ruvdsIp ?? this.ruvdsIp,
      foreignTestIp: foreignTestIp ?? this.foreignTestIp,
      customPort: customPort ?? this.customPort,
      balancerIp: balancerIp ?? this.balancerIp,
      domainFrontingHost: domainFrontingHost ?? this.domainFrontingHost,
      timeoutSec: timeoutSec ?? this.timeoutSec,
      systemDnsHosts: systemDnsHosts ?? this.systemDnsHosts,
      dnsServers: dnsServers ?? this.dnsServers,
      whitelistUrls: whitelistUrls ?? this.whitelistUrls,
    );
  }

  @override
  List<Object?> get props => [
        ruvdsIp,
        foreignTestIp,
        customPort,
        balancerIp,
        domainFrontingHost,
        timeoutSec,
        systemDnsHosts,
        dnsServers,
        whitelistUrls,
      ];
}
