import 'package:equatable/equatable.dart';
import 'package:vless_vpn_app/domain/entities/vk_turn_calibration_result.dart';

class VkTurnCalibrationState extends Equatable {
  final VkTurnCalibrationPhase phase;
  final List<String> logs;
  final String? currentStep;
  final VkTurnCalibrationReport? report;
  final String? errorMessage;
  final bool applied;
  final bool sessionReady;

  const VkTurnCalibrationState({
    this.phase = VkTurnCalibrationPhase.idle,
    this.logs = const [],
    this.currentStep,
    this.report,
    this.errorMessage,
    this.applied = false,
    this.sessionReady = false,
  });

  bool get isRunning => phase == VkTurnCalibrationPhase.mtu;

  bool get canApply =>
      phase == VkTurnCalibrationPhase.completed &&
      report != null &&
      !applied &&
      report!.hasRecommendation;

  bool get canCopy => phase == VkTurnCalibrationPhase.completed && logs.isNotEmpty;

  bool get canRun => sessionReady && !isRunning;

  double? get progressFraction {
    return switch (phase) {
      VkTurnCalibrationPhase.idle => 0,
      VkTurnCalibrationPhase.mtu => null,
      VkTurnCalibrationPhase.completed => 1,
    };
  }

  VkTurnCalibrationState copyWith({
    VkTurnCalibrationPhase? phase,
    List<String>? logs,
    String? currentStep,
    VkTurnCalibrationReport? report,
    String? errorMessage,
    bool? applied,
    bool? sessionReady,
    bool clearReport = false,
    bool clearError = false,
    bool clearStep = false,
  }) {
    return VkTurnCalibrationState(
      phase: phase ?? this.phase,
      logs: logs ?? this.logs,
      currentStep: clearStep ? null : (currentStep ?? this.currentStep),
      report: clearReport ? null : (report ?? this.report),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      applied: applied ?? this.applied,
      sessionReady: sessionReady ?? this.sessionReady,
    );
  }

  @override
  List<Object?> get props => [
        phase,
        logs,
        currentStep,
        report,
        errorMessage,
        applied,
        sessionReady,
      ];
}
