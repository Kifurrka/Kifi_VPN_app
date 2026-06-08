import 'package:flutter/material.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';

Color latencyColor(int? latencyMs) {
  if (latencyMs == null) return AppColors.disconnected;
  if (latencyMs < 150) return AppColors.connected;
  if (latencyMs < 350) return AppColors.connecting;
  return AppColors.disconnected;
}

class LatencyBadge extends StatelessWidget {
  final bool isPinging;
  final bool hasResult;
  final int? latencyMs;
  final String prefix;
  final IconData? icon;

  const LatencyBadge({
    super.key,
    required this.isPinging,
    required this.hasResult,
    required this.latencyMs,
    this.prefix = '',
    this.icon,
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
      return const SizedBox.shrink();
    }

    final label = latencyMs == null ? '—' : '$latencyMs ms';
    final color = latencyColor(latencyMs);
    final text = prefix.isEmpty ? label : '$prefix: $label';

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 10, color: color),
          const SizedBox(width: 3),
        ],
        Text(
          text,
          style: AppTypography.mono('', color: color, size: 10),
        ),
      ],
    );
  }
}
