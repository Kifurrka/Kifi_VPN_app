import 'package:equatable/equatable.dart';

class VkTurnCalibrationSnapshot extends Equatable {
  final int mtu;
  final int streamCount;
  final bool turnUdp;

  const VkTurnCalibrationSnapshot({
    required this.mtu,
    required this.streamCount,
    required this.turnUdp,
  });

  @override
  List<Object?> get props => [mtu, streamCount, turnUdp];
}

class VkTurnCalibrationIterationResult extends Equatable {
  final int mtu;
  final int streams;
  final bool turnUdp;
  final bool passed;
  final double successRate;
  final int? medianLatencyMs;
  final int? probePayloadBytes;
  final String? failureReason;
  final String phase;

  const VkTurnCalibrationIterationResult({
    required this.mtu,
    required this.streams,
    required this.turnUdp,
    required this.passed,
    required this.successRate,
    this.medianLatencyMs,
    this.probePayloadBytes,
    this.failureReason,
    required this.phase,
  });

  @override
  List<Object?> get props => [
        mtu,
        streams,
        turnUdp,
        passed,
        successRate,
        medianLatencyMs,
        probePayloadBytes,
        failureReason,
        phase,
      ];
}

class VkTurnCalibrationReport extends Equatable {
  final VkTurnCalibrationSnapshot original;
  final int recommendedMtu;
  final int recommendedStreams;
  final bool recommendedTurnUdp;
  final List<VkTurnCalibrationIterationResult> iterations;

  const VkTurnCalibrationReport({
    required this.original,
    required this.recommendedMtu,
    required this.recommendedStreams,
    required this.recommendedTurnUdp,
    required this.iterations,
  });

  bool get hasRecommendation => recommendedMtu != original.mtu;

  @override
  List<Object?> get props => [
        original,
        recommendedMtu,
        recommendedStreams,
        recommendedTurnUdp,
        iterations,
      ];
}

enum VkTurnCalibrationPhase { idle, mtu, completed }

sealed class VkTurnCalibrationEvent {}

class VkTurnCalibrationLogEvent extends VkTurnCalibrationEvent {
  final String line;
  VkTurnCalibrationLogEvent(this.line);
}

class VkTurnCalibrationPhaseChanged extends VkTurnCalibrationEvent {
  final VkTurnCalibrationPhase phase;
  VkTurnCalibrationPhaseChanged(this.phase);
}

class VkTurnCalibrationStepEvent extends VkTurnCalibrationEvent {
  final String step;
  VkTurnCalibrationStepEvent(this.step);
}

class VkTurnCalibrationCompleted extends VkTurnCalibrationEvent {
  final VkTurnCalibrationReport report;
  VkTurnCalibrationCompleted(this.report);
}
