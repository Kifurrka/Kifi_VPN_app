import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';
import 'package:vless_vpn_app/presentation/widgets/tunnel_config_card.dart';

/// VK TURN block on the Nodes screen: hidden, locked teaser, or connect panel.
class VkTurnProxySection extends StatelessWidget {
  final bool sectionVisible;
  final bool unlocked;

  /// Passed through to [TunnelConfigCard] for ambient tap effects.
  final void Function(bool willConnect)? onToggleTap;

  const VkTurnProxySection({
    super.key,
    required this.sectionVisible,
    required this.unlocked,
    this.onToggleTap,
  });

  @override
  Widget build(BuildContext context) {
    if (!sectionVisible) return const SizedBox.shrink();
    if (!unlocked) return const VkTurnProxyLockedPlaque();

    return Dismissible(
      key: const ValueKey('vk_turn_proxy_panel'),
      direction: DismissDirection.horizontal,
      background: _SwipeBackground(
        icon: Icons.visibility_off_outlined,
        label: 'СКРЫТЬ',
        alignLeft: true,
        color: AppColors.accent,
      ),
      secondaryBackground: _SwipeBackground(
        icon: Icons.delete_outline_rounded,
        label: 'DEL',
        alignLeft: false,
        color: AppColors.disconnected,
      ),
      confirmDismiss: (direction) async {
        final cubit = context.read<ServerListCubit>();
        if (direction == DismissDirection.startToEnd) {
          await cubit.hideVkTurnPanel();
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'VK TURN скрыт. Включите в Dev Settings → «Показывать VK TURN»',
                ),
              ),
            );
          }
          return true;
        }

        await stopVkTurnConnection(context);
        if (!context.mounted) return false;
        await cubit.removeVkTurnSubscription();
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('VK TURN подписка удалена')),
          );
        }
        return true;
      },
      child: TunnelConfigCard(onToggleTap: onToggleTap),
    );
  }
}

class _SwipeBackground extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool alignLeft;
  final Color color;

  const _SwipeBackground({
    required this.icon,
    required this.label,
    required this.alignLeft,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: alignLeft ? Alignment.centerLeft : Alignment.centerRight,
      padding: EdgeInsets.only(
        left: alignLeft ? 20 : 0,
        right: alignLeft ? 0 : 20,
      ),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color),
          const SizedBox(height: 4),
          Text(
            label,
            style: AppTypography.label('', color: color, size: 9),
          ),
        ],
      ),
    );
  }
}

class VkTurnProxyLockedPlaque extends StatelessWidget {
  const VkTurnProxyLockedPlaque({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final strings = context.strings;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.card.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.border.withValues(alpha: 0.55)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.lock_outline_rounded,
            size: 16,
            color: colors.textSecondary.withValues(alpha: 0.85),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.vkTurnProxyLockedTitle,
                  style: AppTypography.heading(
                    '',
                    color: colors.textPrimary.withValues(alpha: 0.82),
                    size: 12,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  strings.vkTurnSubDescription,
                  style: AppTypography.mono(
                    '',
                    color: colors.textSecondary.withValues(alpha: 0.78),
                    size: 10,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
