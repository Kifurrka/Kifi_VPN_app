import 'package:flutter/material.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';
import 'package:vless_vpn_app/services/tunnel_config_storage.dart';

/// Dev-only editors for VK TURN WireGuard / bridge parameters.
class VkTurnTunnelParamsCard extends StatefulWidget {
  const VkTurnTunnelParamsCard({super.key});

  @override
  State<VkTurnTunnelParamsCard> createState() => _VkTurnTunnelParamsCardState();
}

class _VkTurnTunnelParamsCardState extends State<VkTurnTunnelParamsCard> {
  final _storage = TunnelConfigStorage.instance;
  late bool _turnUdp;
  late int _mtu;
  late int _streams;
  late bool _hasProfile;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _hasProfile = _storage.hasProfile;
    _turnUdp = _storage.turnUdp;
    _mtu = AppConstants.snapVkTurnMtu(_storage.mtu);
    _streams = _storage.streamCount.clamp(1, AppConstants.vkTurnProxyMaxStreams);
  }

  Future<void> _saveTurnUdp(bool value) async {
    await _storage.saveTurnUdp(value);
    if (!mounted) return;
    setState(() => _turnUdp = value);
  }

  Future<void> _saveMtu(int value) async {
    final snapped = AppConstants.snapVkTurnMtu(value);
    await _storage.saveMtu(snapped);
    if (!mounted) return;
    setState(() => _mtu = snapped);
  }

  Future<void> _saveStreams(int value) async {
    final clamped = value.clamp(1, AppConstants.vkTurnProxyMaxStreams);
    await _storage.saveStreamCount(clamped);
    if (!mounted) return;
    setState(() => _streams = clamped);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final strings = context.strings;
    final enabled = _hasProfile;
    final mtuDivisions =
        (AppConstants.vkTurnProxyMaxMtu - AppConstants.vkTurnProxyMinMtu) ~/
            AppConstants.vkTurnProxyMtuStep;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.border),
        color: colors.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Text(
              strings.vkTurnProxyTunnelParamsHelp,
              style: AppTypography.mono(
                '',
                color: colors.textSecondary,
                size: 10,
              ),
            ),
          ),
          if (!enabled)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Text(
                strings.vkTurnProxyTunnelParamsRequiresProfile,
                style: AppTypography.mono(
                  '',
                  color: colors.textSecondary,
                  size: 10,
                ),
              ),
            ),
          SwitchListTile(
            title: Text(
              strings.vkTurnProxyTurnUdpLabel,
              style: AppTypography.heading(
                '',
                color: colors.textPrimary,
                size: 14,
              ),
            ),
            subtitle: Text(
              strings.vkTurnProxyTurnUdpSubtitle,
              style: AppTypography.mono(
                '',
                color: colors.textSecondary,
                size: 10,
              ),
            ),
            value: _turnUdp,
            activeThumbColor: AppColors.primary,
            onChanged: enabled ? _saveTurnUdp : null,
          ),
          const Divider(height: 1),
          ListTile(
            title: Text(
              strings.vkTurnProxyMtuLabel,
              style: AppTypography.heading(
                '',
                color: colors.textPrimary,
                size: 14,
              ),
            ),
            subtitle: Text(
              '$_mtu · step ${AppConstants.vkTurnProxyMtuStep}',
              style: AppTypography.mono(
                '',
                color: colors.textSecondary,
                size: 11,
              ),
            ),
            trailing: SizedBox(
              width: 180,
              child: Slider(
                value: _mtu.toDouble(),
                min: AppConstants.vkTurnProxyMinMtu.toDouble(),
                max: AppConstants.vkTurnProxyMaxMtu.toDouble(),
                divisions: mtuDivisions,
                label: '$_mtu',
                onChanged: enabled
                    ? (v) => _saveMtu(AppConstants.snapVkTurnMtu(v.round()))
                    : null,
              ),
            ),
          ),
          const Divider(height: 1),
          ListTile(
            title: Text(
              strings.vkTurnProxyStreamsLabel,
              style: AppTypography.heading(
                '',
                color: colors.textPrimary,
                size: 14,
              ),
            ),
            subtitle: Text(
              enabled ? '1–${AppConstants.vkTurnProxyMaxStreams}' : '—',
              style: AppTypography.mono(
                '',
                color: colors.textSecondary,
                size: 11,
              ),
            ),
            trailing: _StreamCounter(
              value: _streams,
              min: 1,
              max: AppConstants.vkTurnProxyMaxStreams,
              enabled: enabled,
              onChanged: _saveStreams,
            ),
          ),
        ],
      ),
    );
  }
}

class _StreamCounter extends StatelessWidget {
  final int value;
  final int min;
  final int max;
  final bool enabled;
  final ValueChanged<int> onChanged;

  const _StreamCounter({
    required this.value,
    required this.min,
    required this.max,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final canDec = enabled && value > min;
    final canInc = enabled && value < max;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: canDec ? () => onChanged(value - 1) : null,
            icon: Icon(Icons.remove, color: colors.textPrimary, size: 20),
          ),
          SizedBox(
            width: 36,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: AppTypography.heading('', color: colors.textPrimary, size: 16),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: canInc ? () => onChanged(value + 1) : null,
            icon: Icon(Icons.add, color: colors.textPrimary, size: 20),
          ),
        ],
      ),
    );
  }
}
