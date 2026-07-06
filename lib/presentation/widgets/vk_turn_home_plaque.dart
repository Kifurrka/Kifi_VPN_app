import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/constants/route_constants.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/presentation/widgets/traffic_display.dart';
import 'package:vless_vpn_app/models/tunnel_config.dart';
import 'package:vless_vpn_app/services/tunnel_config_storage.dart';

/// Compact VK TURN plaque on the home screen (replaces selected server card).
class VkTurnHomePlaque extends StatelessWidget {
  final bool vpnConnected;
  final VkTurnProxyStatus? bridgeStatus;

  const VkTurnHomePlaque({
    super.key,
    required this.vpnConnected,
    this.bridgeStatus,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final storage = TunnelConfigStorage.instance;
    final profileName =
        storage.profileName.isNotEmpty ? storage.profileName : 'VK TURN';
    final streamTarget = storage.streamCount.clamp(
      1,
      AppConstants.vkTurnProxyMaxStreams,
    );
    final ready = bridgeStatus?.readyStreams ?? 0;
    final subtitle = vpnConnected && ready < streamTarget
        ? 'Потоки: $ready/$streamTarget · маскировка VK'
        : 'Маскировка под звонки VK';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => context.go(RouteConstants.servers),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: SizedBox(
          height: kHomePanelHeight,
          width: double.infinity,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  const Color(0xFF0077FF).withValues(alpha: 0.14),
                  AppColors.primary.withValues(alpha: 0.05),
                ],
              ),
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(
                color: const Color(0xFF0077FF).withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0077FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'VK',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profileName,
                        style: AppTypography.heading(
                          '',
                          color: colors.textPrimary,
                          size: 14,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: AppTypography.mono(
                          '',
                          color: colors.textSecondary,
                          size: 10,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: colors.textSecondary,
                  size: 22,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
