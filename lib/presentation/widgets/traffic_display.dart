import 'package:flutter/material.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';

class TrafficDisplay extends StatelessWidget {
  final int uploadBytesPerSec;
  final int downloadBytesPerSec;

  const TrafficDisplay({
    super.key,
    required this.uploadBytesPerSec,
    required this.downloadBytesPerSec,
  });

  String _format(int bytesPerSec) {
    if (bytesPerSec < 1024) return '${bytesPerSec} B/s';
    if (bytesPerSec < 1024 * 1024) {
      return '${(bytesPerSec / 1024).toStringAsFixed(1)} KB/s';
    }
    return '${(bytesPerSec / (1024 * 1024)).toStringAsFixed(2)} MB/s';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: colors.card.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _TrafficItem(
              icon: Icons.arrow_upward_rounded,
              label: 'TX',
              value: _format(uploadBytesPerSec),
              color: AppColors.accent,
            ),
          ),
          Container(
            width: 1,
            height: 40,
            color: colors.border,
          ),
          Expanded(
            child: _TrafficItem(
              icon: Icons.arrow_downward_rounded,
              label: 'RX',
              value: _format(downloadBytesPerSec),
              color: AppColors.primary,
            ),
          ),
        ],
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
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 14),
            const SizedBox(width: 6),
            Text(
              label,
              style: AppTypography.label(
                label,
                color: context.textSecondaryColor,
                size: 10,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: AppTypography.mono(value, color: color, size: 15),
        ),
      ],
    );
  }
}
