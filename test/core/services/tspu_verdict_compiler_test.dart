import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/localization/app_strings.dart';
import 'package:vless_vpn_app/core/services/tspu_verdict_compiler.dart';
import 'package:vless_vpn_app/domain/entities/tspu_audit_settings.dart';
import 'package:vless_vpn_app/domain/entities/tspu_audit_result.dart';

void main() {
  const compiler = TspuVerdictCompiler();
  const en = AppStringsEn();
  const ru = AppStringsRu();

  TspuAuditReport reportWith(List<TspuVerdictKey> keys) => TspuAuditReport(
        tests: const [],
        logs: const [],
        failedVerdictKeys: keys,
        completedAt: DateTime(2026, 6, 9),
      );

  group('TspuVerdictCompiler', () {
    test('returns clean summary when no failures', () {
      expect(compiler.compileSummary(en, []), en.tspuSummaryClean);
    });

    test('detects aggressive profile for DNS + port53 + IP-SNI', () {
      final summary = compiler.compileSummary(
        en,
        [
          TspuVerdictKey.systemDnsPoisoned,
          TspuVerdictKey.dnsPortBlocked,
          TspuVerdictKey.ipSniMatching,
        ],
      );
      expect(summary, en.tspuSummaryAggressive);
    });

    test('detects whitelist when tests 1+2+3 fail', () {
      final summary = compiler.compileSummary(
        ru,
        [
          TspuVerdictKey.systemDnsPoisoned,
          TspuVerdictKey.dnsPortBlocked,
          TspuVerdictKey.whitelistMode,
        ],
      );
      expect(summary, ru.tspuSummaryWhitelist);
    });

    test('maps verdict keys to localized text', () {
      expect(
        compiler.verdictText(en, TspuVerdictKey.systemDnsPoisoned),
        en.tspuVerdictSystemDns,
      );
      expect(
        compiler.verdictText(ru, TspuVerdictKey.balancerProtection),
        ru.tspuVerdictBalancer,
      );
    });

    test('buildCopyReport includes header and verdicts', () {
      final text = compiler.buildCopyReport(
        strings: en,
        settings: TspuAuditSettings.defaults.copyWith(ruvdsIp: '1.2.3.4'),
        report: reportWith([TspuVerdictKey.dnsPortBlocked]),
        displayLogs: const ['[FAIL] Test 2/7: timeout'],
      );
      expect(text, contains('Network Audit'));
      expect(text, contains('1.2.3.4'));
      expect(text, contains(en.tspuVerdictDnsPort));
      expect(text, contains('[FAIL] Test 2/7'));
    });

    test('enrichReport attaches summary', () {
      final enriched = compiler.enrichReport(
        en,
        reportWith([
          TspuVerdictKey.systemDnsPoisoned,
          TspuVerdictKey.dnsPortBlocked,
        ]),
      );
      expect(enriched.summaryKey, en.tspuSummaryDnsBlocked);
    });
  });
}
