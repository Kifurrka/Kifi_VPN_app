import 'package:flutter/material.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/domain/entities/ping_thresholds.dart';

Color latencyColor(
  int? latencyMs, {
  PingThresholds thresholds = PingThresholds.defaults,
}) {
  if (latencyMs == null) return AppColors.disconnected;
  final t = thresholds.normalized();
  if (latencyMs < t.greenMaxMs) return AppColors.connected;
  if (latencyMs < t.yellowMaxMs) return AppColors.connecting;
  return AppColors.disconnected;
}

class LatencyBadge extends StatelessWidget {
  final bool isPinging;
  final bool hasResult;
  final int? latencyMs;
  final String prefix;
  final IconData? icon;
  final bool showPlaceholder;
  final double fontSize;
  final PingThresholds thresholds;
  final String? unavailableLabel;

  /// When false, values that would render red (failed/slow ping) fall back
  /// to the neutral secondary colour instead.
  final bool useErrorColor;

  const LatencyBadge({
    super.key,
    required this.isPinging,
    required this.hasResult,
    required this.latencyMs,
    this.prefix = '',
    this.icon,
    this.showPlaceholder = false,
    this.fontSize = 10,
    this.thresholds = PingThresholds.defaults,
    this.unavailableLabel,
    this.useErrorColor = true,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    if (isPinging) {
      return SizedBox(
        width: 14,
        height: 14,
        child: CircularProgressIndicator(
          strokeWidth: 1.5,
          color: colors.textSecondary,
        ),
      );
    }

    if (!hasResult) {
      if (!showPlaceholder) {
        return const SizedBox.shrink();
      }

      final text = prefix.isEmpty ? '—' : '$prefix: —';
      return _BadgeRow(
        text: text,
        color: colors.textSecondary,
        icon: icon,
        fontSize: fontSize,
      );
    }

    final label =
        latencyMs == null ? (unavailableLabel ?? '—') : '$latencyMs ms';
    var color = latencyMs == null && unavailableLabel != null
        ? colors.textSecondary
        : latencyColor(latencyMs, thresholds: thresholds);
    if (!useErrorColor && color == AppColors.disconnected) {
      color = colors.textSecondary;
    }
    final text = prefix.isEmpty ? label : '$prefix: $label';

    return _BadgeRow(
      text: text,
      color: color,
      icon: icon,
      fontSize: fontSize,
    );
  }
}

class _BadgeRow extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  final double fontSize;

  const _BadgeRow({
    required this.text,
    required this.color,
    this.icon,
    required this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final hasWidthCap = constraints.maxWidth < double.infinity;

        final textWidget = Text(
          text,
          style: AppTypography.mono('', color: color, size: fontSize),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          softWrap: false,
        );

        if (!hasWidthCap) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: fontSize, color: color),
                const SizedBox(width: 2),
              ],
              textWidget,
            ],
          );
        }

        return Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: fontSize, color: color),
              const SizedBox(width: 2),
            ],
            Expanded(child: textWidget),
          ],
        );
      },
    );
  }
}
