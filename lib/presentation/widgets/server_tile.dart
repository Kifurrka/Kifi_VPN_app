import 'package:flutter/material.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/ping_thresholds.dart';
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
  final PingThresholds pingThresholds;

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
    this.pingThresholds = PingThresholds.defaults,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final selectedColor = AppColors.accent;

    return Dismissible(
      key: Key(server.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        margin: const EdgeInsets.symmetric(vertical: 6),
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
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: Ink(
              decoration: BoxDecoration(
                color: isSelected
                    ? selectedColor.withValues(alpha: 0.12)
                    : colors.card,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(
                  color: isSelected ? selectedColor : colors.border,
                  width: isSelected ? 1.5 : 1,
                ),
                boxShadow: isSelected
                    ? [
                        BoxShadow(
                          color: selectedColor.withValues(alpha: 0.12),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.lan_rounded,
                          color: isSelected
                              ? selectedColor
                              : colors.textSecondary,
                          size: 16,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            server.name,
                            style: AppTypography.heading(
                              '',
                              color: colors.textPrimary,
                              size: 15,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            '${server.address}:${server.port}',
                            style: AppTypography.mono(
                              '',
                              color: colors.textSecondary,
                              size: 11,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _PingBadge(
                          isPinging: isPinging,
                          hasResult: hasPingResult,
                          latencyMs: latencyMs,
                          prefix: 'Node',
                          icon: Icons.lan_outlined,
                          thresholds: pingThresholds,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _ProtocolTags(server: server, colors: colors),
                        ),
                        const SizedBox(width: 6),
                        _PingBadge(
                          isPinging: isTargetPinging,
                          hasResult: hasTargetPingResult,
                          latencyMs: targetLatencyMs,
                          prefix: pingTarget.shortLabel,
                          icon: pingTarget.icon,
                          thresholds: pingThresholds,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProtocolTags extends StatelessWidget {
  final Server server;
  final AppThemeColors colors;

  const _ProtocolTags({required this.server, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 4,
      runSpacing: 2,
      children: [
        _Tag(server.isVmess ? 'VMESS' : 'VLESS', colors),
        if (server.security.isNotEmpty)
          _Tag(server.security.toUpperCase(), colors),
        _Tag(server.network.toUpperCase(), colors),
      ],
    );
  }
}

class _PingBadge extends StatelessWidget {
  final bool isPinging;
  final bool hasResult;
  final int? latencyMs;
  final String prefix;
  final IconData icon;
  final PingThresholds thresholds;

  const _PingBadge({
    required this.isPinging,
    required this.hasResult,
    required this.latencyMs,
    required this.prefix,
    required this.icon,
    required this.thresholds,
  });

  @override
  Widget build(BuildContext context) {
    return LatencyBadge(
      isPinging: isPinging,
      hasResult: hasResult,
      latencyMs: latencyMs,
      prefix: prefix,
      icon: icon,
      showPlaceholder: true,
      fontSize: 11,
      thresholds: thresholds,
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
