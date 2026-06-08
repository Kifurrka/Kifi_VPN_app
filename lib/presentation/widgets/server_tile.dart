import 'package:flutter/material.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/presentation/widgets/latency_badge.dart';

class ServerTile extends StatelessWidget {
  final Server server;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  /// Measured latency in ms. Null = not measured or unreachable.
  final int? latencyMs;

  /// Whether a ping for this server is currently in-flight.
  final bool isPinging;

  /// True once a ping completed (so null latency means "unreachable").
  final bool hasPingResult;

  final int? targetLatencyMs;
  final bool isTargetPinging;
  final bool hasTargetPingResult;
  final PingTarget pingTarget;

  const ServerTile({
    super.key,
    required this.server,
    required this.isSelected,
    required this.onTap,
    required this.onDelete,
    this.latencyMs,
    this.isPinging = false,
    this.hasPingResult = false,
    this.targetLatencyMs,
    this.isTargetPinging = false,
    this.hasTargetPingResult = false,
    this.pingTarget = PingTarget.defaultTarget,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Dismissible(
      key: Key(server.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        margin: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.disconnected.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: AppColors.disconnected.withValues(alpha: 0.35),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.delete_outline_rounded, color: AppColors.disconnected),
            const SizedBox(height: 4),
            Text(
              'DEL',
              style: AppTypography.label('', color: AppColors.disconnected, size: 9),
            ),
          ],
        ),
      ),
      confirmDismiss: (_) async => true,
      onDismissed: (_) => onDelete(),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Ink(
            decoration: BoxDecoration(
              color: isSelected
                  ? AppColors.primary.withValues(alpha: 0.12)
                  : colors.card,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                color: isSelected ? AppColors.primary : colors.border,
                width: isSelected ? 1.5 : 1,
              ),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(vertical: 4),
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.primary.withValues(alpha: 0.18)
                          : colors.border.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.lan_rounded,
                      color:
                          isSelected ? AppColors.primary : colors.textSecondary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          server.name,
                          style: AppTypography.heading(
                            '',
                            color: colors.textPrimary,
                            size: 14,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${server.address}:${server.port}',
                          style: AppTypography.mono(
                            '',
                            color: colors.textSecondary,
                            size: 11,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            _Tag(
                              server.isVmess ? 'VMESS' : 'VLESS',
                              colors,
                            ),
                            if (server.security.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              _Tag(server.security.toUpperCase(), colors),
                            ],
                            const SizedBox(width: 6),
                            _Tag(server.network.toUpperCase(), colors),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      LatencyBadge(
                        isPinging: isPinging,
                        hasResult: hasPingResult,
                        latencyMs: latencyMs,
                        prefix: 'Node',
                      ),
                      if (hasTargetPingResult || isTargetPinging) ...[
                        const SizedBox(height: 4),
                        LatencyBadge(
                          isPinging: isTargetPinging,
                          hasResult: hasTargetPingResult,
                          latencyMs: targetLatencyMs,
                          prefix: pingTarget.shortLabel,
                          icon: pingTarget.icon,
                        ),
                      ],
                    ],
                  ),
                  if (isSelected) ...[
                    const SizedBox(width: 8),
                    const Icon(
                      Icons.check_circle_rounded,
                      color: AppColors.accent,
                      size: 22,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String label;
  final AppThemeColors colors;

  const _Tag(this.label, this.colors);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: colors.border.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: colors.border),
      ),
      child: Text(
        label,
        style: AppTypography.label(label, color: colors.textSecondary, size: 9),
      ),
    );
  }
}
