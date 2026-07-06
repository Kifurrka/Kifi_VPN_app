import 'package:equatable/equatable.dart';

/// Latency color bands: green below [greenMaxMs], yellow below [yellowMaxMs], red at or above.
class PingThresholds extends Equatable {
  final int greenMaxMs;
  final int yellowMaxMs;

  const PingThresholds({
    this.greenMaxMs = 800,
    this.yellowMaxMs = 5000,
  });

  static const PingThresholds defaults = PingThresholds();

  static const int minMs = 50;
  static const int maxMs = 10000;
  static const int minGapMs = 50;

  PingThresholds normalized() {
    var green = greenMaxMs.clamp(minMs, maxMs - minGapMs);
    var yellow = yellowMaxMs.clamp(green + minGapMs, maxMs);
    if (yellow < green + minGapMs) {
      yellow = green + minGapMs;
    }
    return PingThresholds(greenMaxMs: green, yellowMaxMs: yellow);
  }

  PingThresholds copyWith({int? greenMaxMs, int? yellowMaxMs}) {
    return PingThresholds(
      greenMaxMs: greenMaxMs ?? this.greenMaxMs,
      yellowMaxMs: yellowMaxMs ?? this.yellowMaxMs,
    ).normalized();
  }

  @override
  List<Object?> get props => [greenMaxMs, yellowMaxMs];
}
