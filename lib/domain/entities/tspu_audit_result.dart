import 'package:equatable/equatable.dart';

enum TspuTestStatus { pending, running, pass, fail, skip, error }

enum TspuVerdictKey {
  systemDnsPoisoned,
  dnsPortBlocked,
  whitelistMode,
  hostingAsnBlocked,
  ipSniMatching,
  portFiltering,
  balancerProtection,
}

class TspuTestResult extends Equatable {
  final int id;
  final TspuTestStatus status;
  final String detail;
  final TspuVerdictKey? verdictKey;

  const TspuTestResult({
    required this.id,
    required this.status,
    this.detail = '',
    this.verdictKey,
  });

  TspuTestResult copyWith({
    TspuTestStatus? status,
    String? detail,
    TspuVerdictKey? verdictKey,
    bool clearVerdictKey = false,
  }) {
    return TspuTestResult(
      id: id,
      status: status ?? this.status,
      detail: detail ?? this.detail,
      verdictKey: clearVerdictKey ? null : (verdictKey ?? this.verdictKey),
    );
  }

  @override
  List<Object?> get props => [id, status, detail, verdictKey];
}

class TspuAuditReport extends Equatable {
  final List<TspuTestResult> tests;
  final List<String> logs;
  final List<TspuVerdictKey> failedVerdictKeys;
  final String? summaryKey;
  final DateTime completedAt;

  const TspuAuditReport({
    required this.tests,
    required this.logs,
    this.failedVerdictKeys = const [],
    this.summaryKey,
    required this.completedAt,
  });

  @override
  List<Object?> get props =>
      [tests, logs, failedVerdictKeys, summaryKey, completedAt];
}

sealed class TspuAuditEvent {
  const TspuAuditEvent();
}

class TspuAuditLogEvent extends TspuAuditEvent {
  final String line;
  const TspuAuditLogEvent(this.line);
}

class TspuAuditTestStarted extends TspuAuditEvent {
  final int testId;
  const TspuAuditTestStarted(this.testId);
}

class TspuAuditTestFinished extends TspuAuditEvent {
  final TspuTestResult result;
  const TspuAuditTestFinished(this.result);
}

class TspuAuditCompleted extends TspuAuditEvent {
  final TspuAuditReport report;
  const TspuAuditCompleted(this.report);
}
