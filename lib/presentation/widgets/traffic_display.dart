import 'package:flutter/material.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/ping_thresholds.dart';
import 'package:vless_vpn_app/presentation/widgets/latency_badge.dart';

/// Matches [_HomePanel.height] on the Home screen when ping row is hidden.
const double kHomePanelHeight = 76;

/// Taller panel with speed, session totals and ping row.
const double kHomePanelHeightWithPing = 118;

double homePanelHeightForScale(BuildContext context, double base) {
  final scale = MediaQuery.textScalerOf(context).scale(1);
  if (scale <= 1.0) return base;
  // Grow with text scale so flex rows keep enough height for labels/values.
  return base + (scale - 1.0) * 64;
}

class TrafficDisplay extends StatelessWidget {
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

  const TrafficDisplay({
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

  String _formatRate(int bytesPerSec) {
    if (bytesPerSec < 1024) return '$bytesPerSec B/s';
    if (bytesPerSec < 1024 * 1024) {
      return '${(bytesPerSec / 1024).toStringAsFixed(1)} KB/s';
    }
    return '${(bytesPerSec / (1024 * 1024)).toStringAsFixed(2)} MB/s';
  }

  String _formatTotal(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final panelHeight = homePanelHeightForScale(
      context,
      kHomePanelHeightWithPing,
    );

    return SizedBox(
      height: panelHeight,
      width: double.infinity,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: colors.card.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          children: [
            Expanded(
              flex: 5,
              child: AnimatedOpacity(
                opacity: showLiveTraffic ? 1.0 : 0.35,
                duration: const Duration(milliseconds: 300),
                child: IgnorePointer(
                  ignoring: !showLiveTraffic,
                  child: Column(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Row(
                          children: [
                            Expanded(
                              child: _TrafficItem(
                                icon: Icons.arrow_upward_rounded,
                                label: 'TX',
                                value: _formatRate(uploadBytesPerSec),
                                color: AppColors.accent,
                              ),
                            ),
                            Container(
                              width: 1,
                              height: 32,
                              color: colors.border,
                            ),
                            Expanded(
                              child: _TrafficItem(
                                icon: Icons.arrow_downward_rounded,
                                label: 'RX',
                                value: _formatRate(downloadBytesPerSec),
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Row(
                          children: [
                            Expanded(
                              child: _TrafficTotalItem(
                                label: 'TX Σ',
                                value: _formatTotal(totalUploadBytes),
                                color: AppColors.accent,
                              ),
                            ),
                            Container(
                              width: 1,
                              height: 20,
                              color: colors.border,
                            ),
                            Expanded(
                              child: _TrafficTotalItem(
                                label: 'RX Σ',
                                value: _formatTotal(totalDownloadBytes),
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (warmupHint != null && warmupHint!.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                warmupHint!,
                style: AppTypography.mono(
                  '',
                  color: colors.textSecondary.withValues(alpha: 0.75),
                  size: 9,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 4),
            Container(height: 1, color: colors.border),
            const SizedBox(height: 4),
            Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LatencyBadge(
                      isPinging: isNodePinging,
                      hasResult: hasNodeResult,
                      latencyMs: nodeLatencyMs,
                      prefix: 'Node',
                      icon: Icons.lan_outlined,
                      showPlaceholder: true,
                      thresholds: pingThresholds,
                    ),
                    const SizedBox(width: 16),
                    LatencyBadge(
                      isPinging: isTargetPinging,
                      hasResult: hasTargetResult,
                      latencyMs: targetLatencyMs,
                      prefix: pingTarget.shortLabel,
                      icon: pingTarget.icon,
                      showPlaceholder: true,
                      thresholds: pingThresholds,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrafficItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _TrafficItem({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 13),
            const SizedBox(width: 4),
            Text(
              label,
              style: AppTypography.label(
                label,
                color: context.textSecondaryColor,
                size: 10,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: AppTypography.mono(value, color: color, size: 13),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _TrafficTotalItem extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _TrafficTotalItem({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: AppTypography.label(
              label,
              color: context.textSecondaryColor,
              size: 9,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            value,
            style: AppTypography.mono(value, color: color, size: 11),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
