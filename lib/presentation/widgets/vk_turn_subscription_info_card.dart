import 'package:flutter/material.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/models/tunnel_config.dart';
import 'package:vless_vpn_app/services/tunnel_config_storage.dart';

/// Dev-only readout of the imported vk-turn subscription fields.
class VkTurnSubscriptionInfoCard extends StatelessWidget {
  const VkTurnSubscriptionInfoCard({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final config = TunnelConfigStorage.instance.config;

    if (!config.isWgProfile) {
      return _Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            'Подписка VK TURN не импортирована. '
            'Добавьте vk-turn:// через Add на экране Nodes.',
            style: AppTypography.mono(
              '',
              color: colors.textSecondary,
              size: 10,
            ),
          ),
        ),
      );
    }

    final rows = _profileRows(config);

    return _Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              config.displayName,
              style: AppTypography.heading(
                '',
                color: colors.textPrimary,
                size: 13,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Данные из vk-turn:// (WireGuard, read-only)',
              style: AppTypography.mono(
                '',
                color: colors.textSecondary,
                size: 9,
              ),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) const SizedBox(height: 6),
              _InfoRow(label: rows[i].$1, value: rows[i].$2),
            ],
          ],
        ),
      ),
    );
  }

  static List<(String, String)> _profileRows(TunnelConfig config) {
    return [
      ('VPS', config.serverAddress),
      ('TURN port', '${config.turnPort}'),
      ('VK-TURN peer', config.peerAddr),
      ('TURN mode', config.turnMode),
      ('Peer type', config.turnPeerType),
      ('Streams', '${config.streamCount}'),
      ('TURN UDP', config.turnUdp ? 'да' : 'нет'),
      ('DNS', config.dnsServer),
      ('MTU', '${config.mtu}'),
      ('WG local', config.wgLocalAddress),
      ('WG private', _maskSecret(config.wgPrivateKey)),
      ('WG peer pub', _maskSecret(config.wgPeerPublicKey)),
      ('Session UUID', _maskMiddle(config.sessionUuid, keep: 8)),
      if (config.turnMode != 'wb')
        ('VK call link', _maskVkLink(config.vkCallLink)),
    ];
  }

  static String _maskSecret(String value) {
    if (value.isEmpty) return '—';
    if (value.length <= 8) return '••••••••';
    return '${value.substring(0, 4)}…${value.substring(value.length - 4)} '
        '(${value.length} симв.)';
  }

  static String _maskMiddle(String value, {int keep = 6}) {
    if (value.isEmpty) return '—';
    if (value.length <= keep * 2) return value;
    return '${value.substring(0, keep)}…${value.substring(value.length - 4)}';
  }

  static String _maskVkLink(String link) {
    if (link.isEmpty) return '—';
    final uri = Uri.tryParse(link);
    if (uri == null) return _maskMiddle(link, keep: 12);
    final path = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : uri.path;
    return '…/${_maskMiddle(path, keep: 6)}';
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 96,
          child: Text(
            label,
            style: AppTypography.mono(
              '',
              color: colors.textSecondary,
              size: 10,
            ),
          ),
        ),
        Expanded(
          child: SelectableText(
            value,
            style: AppTypography.mono('', color: colors.textPrimary, size: 10),
          ),
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;

  const _Card({required this.child});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.border),
        color: colors.card,
      ),
      child: child,
    );
  }
}
