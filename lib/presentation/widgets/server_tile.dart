import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/domain/entities/ping_target.dart';
import 'package:vless_vpn_app/domain/entities/ping_thresholds.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/presentation/widgets/latency_badge.dart';
import 'package:vless_vpn_app/presentation/widgets/hold_to_trigger.dart';
import 'package:vless_vpn_app/presentation/widgets/server_tile_ping_badges.dart';

/// Static ping display for widget tests (skips BlocSelector).
class ServerTilePingOverride {
  final int? latencyMs;
  final bool isPinging;
  final bool hasPingResult;
  final int? targetLatencyMs;
  final bool isTargetPinging;
  final bool hasTargetPingResult;

  const ServerTilePingOverride({
    this.latencyMs,
    this.isPinging = false,
    this.hasPingResult = false,
    this.targetLatencyMs,
    this.isTargetPinging = false,
    this.hasTargetPingResult = false,
  });
}

class ServerTile extends StatelessWidget {
  final Server server;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback? onHoldTriggered;
  final bool holdEnabled;
  final PingTarget pingTarget;
  final PingThresholds pingThresholds;

  /// When set, ping badges use these values instead of [ServerListCubit].
  final ServerTilePingOverride? pingOverride;

  const ServerTile({
    super.key,
    required this.server,
    required this.isSelected,
    required this.onTap,
    required this.onDelete,
    this.onHoldTriggered,
    this.holdEnabled = false,
    this.pingTarget = PingTarget.defaultTarget,
    this.pingThresholds = PingThresholds.defaults,
    this.pingOverride,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final selectedColor = AppColors.accent;
    // Desaturated grey glass base — calmer than the indigo card colour.
    final glassBase =
        context.isDarkTheme ? Colors.white : const Color(0xFFF6F6FA);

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
            const Icon(Icons.delete_outline_rounded,
                color: AppColors.disconnected),
            const SizedBox(height: 4),
            Text(
              'DEL',
              style: AppTypography.label('',
                  color: AppColors.disconnected, size: 9),
            ),
          ],
        ),
      ),
      confirmDismiss: (_) async => true,
      onDismissed: (_) => onDelete(),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        // Frosted glass: blur the ambient light behind the tile.
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Material(
              color: Colors.transparent,
              child: HoldToTrigger(
                enabled: holdEnabled && onHoldTriggered != null,
                onTriggered: onHoldTriggered,
                onTap: onTap,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                child: Ink(
                  decoration: BoxDecoration(
                    // Matte fill over the backdrop blur — frosted glass.
                    color: isSelected
                        ? selectedColor.withValues(alpha: 0.14)
                        : glassBase.withValues(
                            alpha: context.isDarkTheme ? 0.10 : 0.55),
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    border: isSelected
                        ? Border.all(
                            color: selectedColor.withValues(alpha: 0.4),
                          )
                        : null,
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: selectedColor.withValues(alpha: 0.18),
                              blurRadius: 24,
                              spreadRadius: 1,
                            ),
                          ]
                        : null,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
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
                            _buildNodeBadge(),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child:
                                  _ProtocolTags(server: server, colors: colors),
                            ),
                            const SizedBox(width: 6),
                            _buildTargetBadge(),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNodeBadge() {
    final override = pingOverride;
    if (override != null) {
      return LatencyBadge(
        isPinging: override.isPinging,
        hasResult: override.hasPingResult,
        latencyMs: override.latencyMs,
        prefix: 'Node',
        icon: Icons.lan_outlined,
        showPlaceholder: true,
        fontSize: 11,
        thresholds: pingThresholds,
        useErrorColor: false,
      );
    }
    return ServerTileNodePingBadge(
      serverId: server.id,
      isQuicProtocol: server.isQuicProtocol,
      thresholds: pingThresholds,
    );
  }

  Widget _buildTargetBadge() {
    final override = pingOverride;
    if (override != null) {
      return LatencyBadge(
        isPinging: override.isTargetPinging,
        hasResult: override.hasTargetPingResult,
        latencyMs: override.targetLatencyMs,
        prefix: pingTarget.shortLabel,
        icon: pingTarget.icon,
        showPlaceholder: true,
        fontSize: 11,
        thresholds: pingThresholds,
      );
    }
    return ServerTileTargetPingBadge(
      serverId: server.id,
      pingTarget: pingTarget,
      thresholds: pingThresholds,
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
      children: server.displayProtocolTags
          .map((label) => _Tag(label, colors))
          .toList(),
    );
  }
}

class _Tag extends StatelessWidget {
  final String label;
  final AppThemeColors colors;

  const _Tag(this.label, this.colors);

  @override
  Widget build(BuildContext context) {
    // Frosted translucent chip — no fill colour fighting the glass tile.
    final frost = context.isDarkTheme
        ? Colors.white.withValues(alpha: 0.07)
        : Colors.black.withValues(alpha: 0.05);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: frost,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: AppTypography.label(label, color: colors.textSecondary, size: 9),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
