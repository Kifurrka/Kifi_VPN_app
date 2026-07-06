import 'dart:io';

import 'package:vless_vpn_app/core/localization/app_strings.dart';
import 'package:vless_vpn_app/domain/entities/tspu_audit_result.dart';
import 'package:vless_vpn_app/domain/entities/tspu_audit_settings.dart';

/// Builds human-readable verdicts and copyable audit reports.
class TspuVerdictCompiler {
  const TspuVerdictCompiler();

  String verdictText(AppStrings strings, TspuVerdictKey key) =>
      switch (key) {
        TspuVerdictKey.systemDnsPoisoned => strings.tspuVerdictSystemDns,
        TspuVerdictKey.dnsPortBlocked => strings.tspuVerdictDnsPort,
        TspuVerdictKey.whitelistMode => strings.tspuVerdictWhitelist,
        TspuVerdictKey.hostingAsnBlocked => strings.tspuVerdictHostingAsn,
        TspuVerdictKey.ipSniMatching => strings.tspuVerdictIpSni,
        TspuVerdictKey.portFiltering => strings.tspuVerdictPortFiltering,
        TspuVerdictKey.balancerProtection => strings.tspuVerdictBalancer,
      };

  String? compileSummary(AppStrings strings, List<TspuVerdictKey> failedKeys) {
    if (failedKeys.isEmpty) return strings.tspuSummaryClean;

    final set = failedKeys.toSet();
    if (set.contains(TspuVerdictKey.systemDnsPoisoned) &&
        set.contains(TspuVerdictKey.dnsPortBlocked) &&
        set.contains(TspuVerdictKey.ipSniMatching)) {
      return strings.tspuSummaryAggressive;
    }
    if (set.contains(TspuVerdictKey.systemDnsPoisoned) &&
        set.contains(TspuVerdictKey.dnsPortBlocked) &&
        set.contains(TspuVerdictKey.whitelistMode)) {
      return strings.tspuSummaryWhitelist;
    }
    if (set.contains(TspuVerdictKey.systemDnsPoisoned) &&
        set.contains(TspuVerdictKey.dnsPortBlocked)) {
      return strings.tspuSummaryDnsBlocked;
    }
    if (set.contains(TspuVerdictKey.whitelistMode)) {
      return strings.tspuSummaryWhitelistOnly;
    }
    if (set.contains(TspuVerdictKey.ipSniMatching)) {
      return strings.tspuSummaryIpSni;
    }
    if (set.contains(TspuVerdictKey.portFiltering)) {
      return strings.tspuSummaryPortFilter;
    }
    return strings.tspuSummaryGeneric;
  }

  String buildCopyReport({
    required AppStrings strings,
    required TspuAuditSettings settings,
    required TspuAuditReport report,
    required List<String> displayLogs,
  }) {
    final buffer = StringBuffer()
      ..writeln('=== ${strings.tspuAuditTitle} ===')
      ..writeln('${strings.tspuReportTimestamp}: ${report.completedAt.toIso8601String()}')
      ..writeln('${strings.tspuReportPlatform}: ${Platform.operatingSystem}')
      ..writeln('')
      ..writeln('--- ${strings.tspuReportSettings} ---')
      ..writeln('RuVDS IP: ${settings.ruvdsIp}')
      ..writeln('Foreign IP: ${settings.foreignTestIp}')
      ..writeln('Custom port: ${settings.customPort}')
      ..writeln('Balancer IP: ${settings.balancerIp}')
      ..writeln('Fronting host: ${settings.domainFrontingHost}')
      ..writeln('Timeout: ${settings.timeoutSec}s')
      ..writeln('')
      ..writeln('--- ${strings.tspuReportLogs} ---');
    for (final line in displayLogs) {
      buffer.writeln(line);
    }
    buffer.writeln('');
    buffer.writeln('--- ${strings.tspuDiagnosisTitle} ---');
    if (report.failedVerdictKeys.isEmpty) {
      buffer.writeln(strings.tspuSummaryClean);
    } else {
      for (final key in report.failedVerdictKeys) {
        buffer.writeln('• ${verdictText(strings, key)}');
      }
      buffer.writeln('');
      final summary = compileSummary(strings, report.failedVerdictKeys);
      if (summary != null) buffer.writeln(summary);
    }
    return buffer.toString();
  }

  TspuAuditReport enrichReport(
    AppStrings strings,
    TspuAuditReport report,
  ) {
    final summary = compileSummary(strings, report.failedVerdictKeys);
    return TspuAuditReport(
      tests: report.tests,
      logs: report.logs,
      failedVerdictKeys: report.failedVerdictKeys,
      summaryKey: summary,
      completedAt: report.completedAt,
    );
  }
}
