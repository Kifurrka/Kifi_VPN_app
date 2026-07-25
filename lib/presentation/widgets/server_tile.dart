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
  /// Slow green pulse while the VPN is establishing this server's session.
  final bool isConnecting;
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
    this.isConnecting = false,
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
        // A matte translucent card instead of a per-tile BackdropFilter blur:
        // blurring the animated ambient background behind every visible tile was
        // the dominant scroll-jank cost. _TileSurface carries a slightly more
        // opaque fill so the card still reads over the ambient light.
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: Material(
              color: Colors.transparent,
              child: HoldToTrigger(
                enabled: holdEnabled && onHoldTriggered != null,
                onTriggered: onHoldTriggered,
                onTap: onTap,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                child: _TileSurface(
                  isSelected: isSelected,
                  isConnecting: isConnecting,
                  selectedColor: selectedColor,
                  glassBase: glassBase,
                  isDark: context.isDarkTheme,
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

/// Frosted tile surface. Renders the matte fill over the backdrop blur and,
/// while [isConnecting], overlays a slow green pulse so the user sees the
/// connection being established before it turns into the steady selected state.
class _TileSurface extends StatefulWidget {
  const _TileSurface({
    required this.isSelected,
    required this.isConnecting,
    required this.selectedColor,
    required this.glassBase,
    required this.isDark,
    required this.child,
  });

  final bool isSelected;
  final bool isConnecting;
  final Color selectedColor;
  final Color glassBase;
  final bool isDark;
  final Widget child;

  // Same hue as the connected state — the pulse reads as "becoming connected".
  static const Color _connecting = AppColors.connected;

  @override
  State<_TileSurface> createState() => _TileSurfaceState();
}

class _TileSurfaceState extends State<_TileSurface>
    with SingleTickerProviderStateMixin {
  // Created once (SingleTicker allows a single ticker for the state's lifetime),
  // then repeated/stopped — recreating it would assert.
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  );

  @override
  void initState() {
    super.initState();
    _syncPulse();
  }

  @override
  void didUpdateWidget(_TileSurface old) {
    super.didUpdateWidget(old);
    if (old.isConnecting != widget.isConnecting) _syncPulse();
  }

  void _syncPulse() {
    if (widget.isConnecting) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  BoxDecoration _decoration(double t) {
    final radius = BorderRadius.circular(AppRadius.lg);
    if (widget.isConnecting) {
      const green = _TileSurface._connecting;
      return BoxDecoration(
        color: green.withValues(alpha: 0.06 + 0.05 * t),
        borderRadius: radius,
        border: Border.all(
          color: green.withValues(alpha: 0.18 + 0.28 * t),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: green.withValues(alpha: 0.07 + 0.12 * t),
            blurRadius: 14 + 8 * t,
            spreadRadius: 1,
          ),
        ],
      );
    }
    if (widget.isSelected) {
      return BoxDecoration(
        color: widget.selectedColor.withValues(alpha: 0.14),
        borderRadius: radius,
        border: Border.all(color: widget.selectedColor.withValues(alpha: 0.4)),
        boxShadow: [
          BoxShadow(
            color: widget.selectedColor.withValues(alpha: 0.18),
            blurRadius: 24,
            spreadRadius: 1,
          ),
        ],
      );
    }
    return BoxDecoration(
      // Slightly more opaque than the old blurred glass so the card still reads
      // without the (expensive) per-tile BackdropFilter behind it.
      color: widget.glassBase.withValues(alpha: widget.isDark ? 0.10 : 0.68),
      borderRadius: radius,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isConnecting) {
      return Ink(decoration: _decoration(0), child: widget.child);
    }
    return AnimatedBuilder(
      animation: _pulse,
      builder: (_, child) => Ink(
        decoration: _decoration(Curves.easeInOut.transform(_pulse.value)),
        child: child,
      ),
      child: widget.child,
    );
  }
}
