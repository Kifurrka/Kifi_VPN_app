import 'package:equatable/equatable.dart';
import 'package:vless_vpn_app/domain/entities/tspu_audit_result.dart';
import 'package:vless_vpn_app/domain/entities/tspu_audit_settings.dart';

enum TspuAuditPhase { idle, disconnectingVpn, running, completed }

class TspuAuditState extends Equatable {
  final TspuAuditSettings settings;
  final TspuAuditPhase phase;
  final List<String> logs;
  final List<TspuTestResult> tests;
  final TspuAuditReport? report;
  final String? summary;
  final String? errorMessage;
  final int? currentTestId;

  const TspuAuditState({
    required this.settings,
    this.phase = TspuAuditPhase.idle,
    this.logs = const [],
    this.tests = const [],
    this.report,
    this.summary,
    this.errorMessage,
    this.currentTestId,
  });

  factory TspuAuditState.initial(TspuAuditSettings settings) =>
      TspuAuditState(settings: settings);

  bool get isRunning =>
      phase == TspuAuditPhase.running || phase == TspuAuditPhase.disconnectingVpn;

  bool get canCopy => phase == TspuAuditPhase.completed && logs.isNotEmpty;

  TspuTestStatus statusFor(int testId) {
    if (currentTestId == testId && phase == TspuAuditPhase.running) {
      return TspuTestStatus.running;
    }
    final match = tests.where((t) => t.id == testId);
    if (match.isEmpty) return TspuTestStatus.pending;
    return match.first.status;
  }

  TspuAuditState copyWith({
    TspuAuditSettings? settings,
    TspuAuditPhase? phase,
    List<String>? logs,
    List<TspuTestResult>? tests,
    TspuAuditReport? report,
    String? summary,
    String? errorMessage,
    int? currentTestId,
    bool clearReport = false,
    bool clearError = false,
    bool clearCurrentTest = false,
  }) {
    return TspuAuditState(
      settings: settings ?? this.settings,
      phase: phase ?? this.phase,
      logs: logs ?? this.logs,
      tests: tests ?? this.tests,
      report: clearReport ? null : (report ?? this.report),
      summary: summary ?? this.summary,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      currentTestId:
          clearCurrentTest ? null : (currentTestId ?? this.currentTestId),
    );
  }

  @override
  List<Object?> get props => [
        settings,
        phase,
        logs,
        tests,
        report,
        summary,
        errorMessage,
        currentTestId,
      ];
}
