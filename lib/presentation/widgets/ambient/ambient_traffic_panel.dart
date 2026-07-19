import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/ping_thresholds.dart';
import 'package:vless_vpn_app/presentation/widgets/latency_badge.dart';

/// Fluid Ambient traffic infographic: no card, no borders — large airy
/// numerals and a thin "pulse" thread that comes alive with traffic.
class AmbientTrafficPanel extends StatefulWidget {
  final int uploadBytesPerSec;
  final int downloadBytesPerSec;
  final int totalUploadBytes;
  final int totalDownloadBytes;
  final bool showLiveTraffic;
  final String? warmupHint;
  final bool hasNodeResult;
  final bool hasTargetResult;
  final int? nodeLatencyMs;
  final int? targetLatencyMs;
  final bool isNodePinging;
  final bool isTargetPinging;
  final PingTarget pingTarget;
  final PingThresholds pingThresholds;

  const AmbientTrafficPanel({
    super.key,
    required this.uploadBytesPerSec,
    required this.downloadBytesPerSec,
    this.totalUploadBytes = 0,
    this.totalDownloadBytes = 0,
    this.showLiveTraffic = true,
    this.warmupHint,
    this.hasNodeResult = false,
    this.hasTargetResult = false,
    this.nodeLatencyMs,
    this.targetLatencyMs,
    this.isNodePinging = false,
    this.isTargetPinging = false,
    this.pingTarget = PingTarget.defaultTarget,
    this.pingThresholds = PingThresholds.defaults,
  });

  @override
  State<AmbientTrafficPanel> createState() => _AmbientTrafficPanelState();
}

class _AmbientTrafficPanelState extends State<AmbientTrafficPanel>
    with SingleTickerProviderStateMixin {
  static const _maxSamples = 48;

  late final AnimationController _pulse;
  final List<double> _downSamples = [];
  final List<double> _upSamples = [];

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );
    // Only animate the flowing thread while live traffic is shown; a frozen
    // thread when disconnected avoids a permanent full-speed repaint.
    if (widget.showLiveTraffic) _pulse.repeat();
  }

  @override
  void didUpdateWidget(covariant AmbientTrafficPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.showLiveTraffic) {
      if (oldWidget.showLiveTraffic) {
        _downSamples.clear();
        _upSamples.clear();
        _pulse.stop();
      }
      return;
    }
    if (!_pulse.isAnimating) _pulse.repeat();
    if (oldWidget.downloadBytesPerSec != widget.downloadBytesPerSec ||
        oldWidget.uploadBytesPerSec != widget.uploadBytesPerSec) {
      _push(_downSamples, widget.downloadBytesPerSec.toDouble());
      _push(_upSamples, widget.uploadBytesPerSec.toDouble());
    }
  }

  void _push(List<double> samples, double value) {
    samples.add(value);
    if (samples.length > _maxSamples) samples.removeAt(0);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  ({String value, String unit}) _splitRate(int bytesPerSec) {
    if (bytesPerSec < 1024) {
      return (value: '$bytesPerSec', unit: 'B/s');
    }
    if (bytesPerSec < 1024 * 1024) {
      return (value: (bytesPerSec / 1024).toStringAsFixed(1), unit: 'KB/s');
    }
    return (
      value: (bytesPerSec / (1024 * 1024)).toStringAsFixed(2),
      unit: 'MB/s',
    );
  }

  String _formatTotal(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final live = widget.showLiveTraffic;
    final down = _splitRate(widget.downloadBytesPerSec);
    final up = _splitRate(widget.uploadBytesPerSec);

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 400),
      opacity: live ? 1.0 : 0.45,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                live ? down.value : '—',
                style: AppTypography.fluid(
                  '',
                  color: colors.textPrimary,
                  size: 46,
                ),
                maxLines: 1,
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.arrow_downward_rounded,
                      size: 13,
                      color: AppColors.primary.withValues(alpha: 0.85),
                    ),
                    Text(
                      down.unit,
                      style: AppTypography.fluid(
                        '',
                        color: colors.textSecondary,
                        size: 13,
                        weight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.arrow_upward_rounded,
                      size: 13,
                      color: AppColors.accent.withValues(alpha: 0.85),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      live ? '${up.value} ${up.unit}' : '—',
                      style: AppTypography.fluid(
                        '',
                        color: colors.textSecondary,
                        size: 15,
                        weight: FontWeight.w400,
                      ),
                      maxLines: 1,
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(
            height: 40,
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _pulse,
                builder: (context, _) => CustomPaint(
                  painter: _PulseThreadPainter(
                    phase: _pulse.value,
                    live: live,
                    downSamples: List.of(_downSamples),
                    upSamples: List.of(_upSamples),
                    downColor: AppColors.primary,
                    upColor: AppColors.accent,
                    idleColor: colors.textSecondary,
                  ),
                  size: Size.infinite,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  live
                      ? 'Σ  ↓ ${_formatTotal(widget.totalDownloadBytes)}   ↑ ${_formatTotal(widget.totalUploadBytes)}'
                      : '',
                  style: AppTypography.mono(
                    '',
                    color: colors.textSecondary.withValues(alpha: 0.8),
                    size: 10,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              LatencyBadge(
                isPinging: widget.isNodePinging,
                hasResult: widget.hasNodeResult,
                latencyMs: widget.nodeLatencyMs,
                prefix: 'Node',
                icon: Icons.lan_outlined,
                showPlaceholder: true,
                thresholds: widget.pingThresholds,
                useErrorColor: false,
              ),
              const SizedBox(width: 12),
              LatencyBadge(
                isPinging: widget.isTargetPinging,
                hasResult: widget.hasTargetResult,
                latencyMs: widget.targetLatencyMs,
                prefix: widget.pingTarget.shortLabel,
                icon: widget.pingTarget.icon,
                showPlaceholder: true,
                thresholds: widget.pingThresholds,
              ),
            ],
          ),
          if (widget.warmupHint != null && widget.warmupHint!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              widget.warmupHint!,
              style: AppTypography.mono(
                '',
                color: colors.textSecondary.withValues(alpha: 0.75),
                size: 9,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}

/// Thin luminous thread: a gentle idle wave that turns into a live speed
/// graph when data flows.
class _PulseThreadPainter extends CustomPainter {
  final double phase;
  final bool live;
  final List<double> downSamples;
  final List<double> upSamples;
  final Color downColor;
  final Color upColor;
  final Color idleColor;

  const _PulseThreadPainter({
    required this.phase,
    required this.live,
    required this.downSamples,
    required this.upSamples,
    required this.downColor,
    required this.upColor,
    required this.idleColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final hasData = live &&
        (downSamples.any((v) => v > 0) || upSamples.any((v) => v > 0));

    if (!hasData) {
      _paintIdleWave(canvas, size);
      return;
    }

    final maxValue = math.max(
      downSamples.fold<double>(0, math.max),
      math.max(upSamples.fold<double>(0, math.max), 1.0),
    );
    _paintThread(canvas, size, upSamples, maxValue, upColor, glow: false);
    _paintThread(canvas, size, downSamples, maxValue, downColor, glow: true);
  }

  void _paintIdleWave(Canvas canvas, Size size) {
    final midY = size.height * 0.55;
    final t = phase * 2 * math.pi;
    final path = Path()..moveTo(0, midY);
    const step = 6.0;
    for (double x = 0; x <= size.width; x += step) {
      final k = x / size.width;
      final y = midY +
          math.sin(k * 4 * math.pi + t) * 2.2 +
          math.sin(k * 9 * math.pi - t * 1.7) * 1.1;
      path.lineTo(x, y);
    }
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        colors: [
          idleColor.withValues(alpha: 0),
          idleColor.withValues(alpha: 0.5),
          idleColor.withValues(alpha: 0),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawPath(path, paint);
  }

  Path _threadPath(Size size, List<double> samples, double maxValue) {
    final n = samples.length;
    final baseY = size.height - 3;
    final span = size.height - 8;
    final path = Path();
    if (n == 1) {
      final y = baseY - (samples[0] / maxValue) * span;
      path.moveTo(0, y);
      path.lineTo(size.width, y);
      return path;
    }
    final dx = size.width / (n - 1);
    Offset pointAt(int i) =>
        Offset(i * dx, baseY - (samples[i] / maxValue) * span);

    path.moveTo(pointAt(0).dx, pointAt(0).dy);
    for (var i = 1; i < n; i++) {
      final prev = pointAt(i - 1);
      final curr = pointAt(i);
      final mid = Offset((prev.dx + curr.dx) / 2, (prev.dy + curr.dy) / 2);
      path.quadraticBezierTo(prev.dx, prev.dy, mid.dx, mid.dy);
    }
    path.lineTo(pointAt(n - 1).dx, pointAt(n - 1).dy);
    return path;
  }

  void _paintThread(
    Canvas canvas,
    Size size,
    List<double> samples,
    double maxValue,
    Color color, {
    required bool glow,
  }) {
    if (samples.isEmpty) return;
    final path = _threadPath(size, samples, maxValue);

    if (glow) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..color = color.withValues(alpha: 0.22)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }

    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          colors: [
            color.withValues(alpha: 0.15),
            color.withValues(alpha: 0.95),
          ],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(covariant _PulseThreadPainter oldDelegate) => true;
}
