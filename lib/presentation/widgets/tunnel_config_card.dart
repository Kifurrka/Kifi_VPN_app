import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/core/services/vk_turn_calibration_service.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/core/utils/vpn_connection_waits.dart';
import 'package:vless_vpn_app/models/tunnel_config.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';
import 'package:vless_vpn_app/presentation/widgets/vk_captcha_webview_sheet.dart';
import 'package:vless_vpn_app/services/tunnel_config_storage.dart';
import 'package:vless_vpn_app/services/vk_turn_connect_flow.dart';
import 'package:vless_vpn_app/services/vk_turn_proxy_service.dart';

/// VK TURN (WireGuard) connect tile in the server list.
class TunnelConfigCard extends StatefulWidget {
  /// Fires on tap before toggling; `willConnect` is false for
  /// disconnect/cancel taps. Used for ambient tap effects.
  final void Function(bool willConnect)? onToggleTap;

  const TunnelConfigCard({super.key, this.onToggleTap});

  @override
  State<TunnelConfigCard> createState() => _TunnelConfigCardState();
}

class _TunnelConfigCardState extends State<TunnelConfigCard> {
  bool _loading = false;
  bool _collapsed = false;
  bool _disconnecting = false;
  int _peakPhaseRank = 0;
  String _statusTitle = '';
  String _statusDetail = '';
  StreamSubscription<VkTurnProxyStatus>? _statusSub;
  String _captchaRedirectUri = '';

  @override
  void initState() {
    super.initState();
    _collapsed = TunnelConfigStorage.instance.tileCollapsed;
    unawaited(_initService());
  }

  void _setCollapsed(bool value) {
    setState(() => _collapsed = value);
    unawaited(TunnelConfigStorage.instance.saveTileCollapsed(value));
  }

  Future<void> _initService() async {
    await TunnelConfigStorage.instance.ensureLegacyMigration();
    if (!Platform.isAndroid) return;
    await VkTurnProxyService.instance.init();
    _statusSub = VkTurnProxyService.instance.statusStream.listen(_onStatus);
    final status = await VkTurnProxyService.instance.getStatus();
    if (!mounted) return;
    final vpnState = context.read<VpnConnectionBloc>().state;
    if (_isVkVpnActive(vpnState)) {
      VkTurnProxyService.instance.setCaptchaPresentationEnabled(true);
      _peakPhaseRank = 50;
      _applyConnectedPanelStatus(status);
    } else if (VkTurnProxyService.instance.isBridgeActive &&
        (status.ready ||
            status.state == 'running' ||
            status.readyStreams >= 1)) {
      // VPN status may arrive after bridge; refresh when tab opens mid-session.
      unawaited(_syncConnectedPanelIfLive());
    } else {
      _applyStatus(status);
    }
  }

  Future<void> _syncConnectedPanelIfLive() async {
    if (!mounted) return;
    final vpnState = context.read<VpnConnectionBloc>().state;
    if (!_isVkVpnActive(vpnState)) return;
    VkTurnProxyService.instance.setCaptchaPresentationEnabled(true);
    _peakPhaseRank = 50;
    final status = await VkTurnProxyService.instance.getStatus();
    if (!mounted) return;
    _applyConnectedPanelStatus(status);
  }

  void _applyConnectedPanelStatus(VkTurnProxyStatus status) {
    if (!mounted) return;
    if (status.redirectUri.isNotEmpty) {
      _captchaRedirectUri = status.redirectUri;
    }
    final streamTarget = TunnelConfigStorage.instance.streamCount.clamp(
      1,
      AppConstants.vkTurnProxyMaxStreams,
    );
    final labels = VkTurnProxyService.connectedPanelLabels(
      status,
      streamTarget: streamTarget,
    );
    setState(() {
      _statusTitle = labels.title;
      _statusDetail = labels.detail;
    });
  }

  void _applyStatus(VkTurnProxyStatus status) {
    if (!mounted) return;
    if (status.redirectUri.isNotEmpty) {
      _captchaRedirectUri = status.redirectUri;
    }
    final rank = VkTurnProxyService.phaseRank(status.phase);
    if (rank > _peakPhaseRank) _peakPhaseRank = rank;
    setState(() {
      _statusTitle =
          VkTurnProxyService.phaseTitle(status, peakRank: _peakPhaseRank);
      _statusDetail =
          VkTurnProxyService.phaseDetail(status, peakRank: _peakPhaseRank);
    });
  }

  void _resetIdlePanel() {
    if (!mounted) return;
    if (_statusTitle.isEmpty &&
        _statusDetail.isEmpty &&
        _peakPhaseRank == 0 &&
        _captchaRedirectUri.isEmpty) {
      return;
    }
    setState(() {
      _statusTitle = '';
      _statusDetail = '';
      _peakPhaseRank = 0;
      _captchaRedirectUri = '';
    });
  }

  void _syncIdlePanelIfNeeded(VpnConnectionState vpnState) {
    if (_isVkVpnActive(vpnState) ||
        _loading ||
        _disconnecting ||
        VkTurnProxyService.instance.isUserConnectInProgress ||
        VkTurnProxyService.instance.isBridgeActive) {
      return;
    }
    _resetIdlePanel();
  }

  void _onStatus(VkTurnProxyStatus status) {
    if (!mounted) return;
    // While a disconnect is in flight, ignore late captcha_required/connecting
    // events from still-retrying streams so the card doesn't snap back to
    // "connecting" after the user cancelled.
    if (_disconnecting) return;
    final vpnBloc = context.read<VpnConnectionBloc>();
    final vpnState = vpnBloc.state;
    final vkConnected = _isVkVpnActive(vpnState);
    final connectInProgress =
        VkTurnProxyService.instance.isUserConnectInProgress;

    if (connectInProgress && !_loading) {
      setState(() => _loading = true);
    } else if (!connectInProgress &&
        _loading &&
        !vkConnected &&
        !vpnState.isConnected) {
      setState(() => _loading = false);
    }

    if (!VkTurnProxyService.instance.captchaPresentationEnabled && _loading) {
      return;
    }

    if (vkConnected && !_loading) {
      _applyConnectedPanelStatus(status);
      return;
    }

    final streamTarget = TunnelConfigStorage.instance.streamCount;
    final streamsWarming = vkConnected && status.readyStreams < streamTarget;
    if (_loading ||
        VkTurnProxyService.instance.isUserConnectInProgress ||
        status.state == 'running' ||
        (status.captchaRequired && !vkConnected) ||
        streamsWarming) {
      _applyStatus(status);
      if (streamsWarming && mounted && !_loading) {
        _applyConnectedPanelStatus(status);
      }
      return;
    }

    _syncIdlePanelIfNeeded(vpnState);
  }

  @override
  void dispose() {
    _statusSub?.cancel();
    super.dispose();
  }

  TunnelConfig _readConfig() =>
      TunnelConfigStorage.instance.config.forConnect();

  bool _isVkVpnActive(VpnConnectionState vpnState) {
    return VkTurnProxyService.instance.isVkTurnVpnLive(
      vpnStatus: vpnState.vpnStatus.status,
      currentServer: vpnState.currentServer,
    );
  }

  Future<void> _toggleConnection() async {
    if (_disconnecting) return;
    final vpnBloc = context.read<VpnConnectionBloc>();
    if (_loading || _isVkVpnActive(vpnBloc.state)) {
      await _disconnect();
      return;
    }
    await _connect();
  }

  Future<void> _connect() async {
    if (_loading ||
        _disconnecting ||
        VkTurnProxyService.instance.isUserConnectInProgress) {
      return;
    }
    if (sl<VkTurnCalibrationService>().isRunning) {
      _showSnackBar(context.strings.vkTurnCalibrationBlocked, isError: true);
      return;
    }

    await context.read<ServerListCubit>().cancelPing();

    final config = _readConfig();
    final vpnBloc = context.read<VpnConnectionBloc>();

    setState(() {
      _loading = true;
      _peakPhaseRank = 0;
      _statusTitle = 'Этап 1/5';
      _statusDetail = 'Запуск VK TURN proxy (без VPN)…';
      _captchaRedirectUri = '';
    });

    try {
      await VkTurnConnectFlow.run(
        config: config,
        vpnBloc: vpnBloc,
        isActive: () => mounted,
        initialPeakRank: _peakPhaseRank,
        onPhase: (title, detail) {
          if (!mounted) return;
          setState(() {
            _statusTitle = title;
            _statusDetail = detail;
          });
        },
        onStatus: (status, peakRank) {
          if (!mounted) return;
          if (status.redirectUri.isNotEmpty) {
            _captchaRedirectUri = status.redirectUri;
          }
          _peakPhaseRank = peakRank;
          setState(() {
            _statusTitle =
                VkTurnProxyService.phaseTitle(status, peakRank: peakRank);
            _statusDetail =
                VkTurnProxyService.phaseDetail(status, peakRank: peakRank);
          });
        },
        onMessage: (message, {required bool isError}) {
          _showSnackBar(message, isError: isError);
        },
      );

      if (!mounted) return;
      final vpnState = vpnBloc.state;
      if (_isVkVpnActive(vpnState) && vpnState.isConnected) {
        _peakPhaseRank = 50;
        final status = await VkTurnProxyService.instance.getStatus();
        _applyConnectedPanelStatus(status);
        unawaited(
          context.read<ServerListCubit>().selectServer(
                AppConstants.vkTurnProxyServerId,
              ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _cancelConnect() async {
    VkTurnProxyService.instance.cancelConnectSession();
    final vpnBloc = context.read<VpnConnectionBloc>();
    final needsVpn =
        vpnBloc.state.isConnected || vpnBloc.state.vpnStatus.isConnecting;

    try {
      await VkTurnProxyService.instance.abortConnectFlow();
      if (needsVpn) {
        vpnBloc.add(VpnDisconnectRequested());
        try {
          await waitForVpnBlocDisconnected(vpnBloc);
        } on TimeoutException {
          // Native disconnect watchdog will reconcile notification state.
        }
      }
      await VkTurnProxyService.instance.stop();
    } catch (e) {
      if (mounted) _showSnackBar('$e', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _statusTitle = '';
          _statusDetail = '';
          _peakPhaseRank = 0;
          _captchaRedirectUri = '';
        });
      }
    }
  }

  Future<void> _disconnect() async {
    if (_disconnecting) return;
    _disconnecting = true;
    VkTurnProxyService.instance.cancelConnectSession();
    setState(() => _loading = true);
    try {
      if (mounted) {
        context.read<VpnConnectionBloc>().add(VpnDisconnectRequested());
      }
      try {
        await waitForVpnBlocDisconnected(context.read<VpnConnectionBloc>());
      } on TimeoutException {
        // Continue — native layer may already be disconnected.
      }
      await VkTurnProxyService.instance.stop();
      if (mounted) {
        setState(() {
          _statusTitle = '';
          _statusDetail = '';
          _peakPhaseRank = 0;
          _captchaRedirectUri = '';
        });
      }
    } catch (e) {
      if (mounted) _showSnackBar('$e', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _disconnecting = false;
        });
      } else {
        _disconnecting = false;
      }
    }
  }

  void _showSnackBar(String message, {required bool isError}) {
    final colors = context.colors;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: AppTypography.mono('', color: colors.textPrimary, size: 12),
          ),
          backgroundColor: colors.card,
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: isError ? 6 : 4),
        ),
      );
  }

  Future<void> _handleTileTap() async {
    if (_loading) {
      widget.onToggleTap?.call(false);
      await _cancelConnect();
      return;
    }
    final willConnect =
        !_isVkVpnActive(context.read<VpnConnectionBloc>().state);
    widget.onToggleTap?.call(willConnect);
    await _toggleConnection();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final storage = TunnelConfigStorage.instance;
    final profileName =
        storage.profileName.isNotEmpty ? storage.profileName : 'VK TURN';
    final vpnState = context.watch<VpnConnectionBloc>().state;
    final vkLive = _isVkVpnActive(vpnState);
    final vkActive = vkLive || _loading;
    final showStatus = _statusTitle.isNotEmpty || _loading || vkLive;
    final selectedColor = AppColors.accent;
    // Fluid Ambient glass, mirrors ServerTile — desaturated grey base.
    final glassColor = context.isDarkTheme
        ? Colors.white.withValues(alpha: 0.10)
        : const Color(0xFFF6F6FA).withValues(alpha: 0.55);

    return BlocListener<VpnConnectionBloc, VpnConnectionState>(
      listenWhen: (previous, current) =>
          previous.vpnStatus.status != current.vpnStatus.status ||
          previous.currentServer?.id != current.currentServer?.id,
      listener: (context, state) {
        if (_isVkVpnActive(state)) {
          unawaited(_syncConnectedPanelIfLive());
          return;
        }
        _syncIdlePanelIfNeeded(state);
      },
      child: Padding(
        // Collapsed is just a compact chip — no vertical breathing room; the
        // expanded card gets a little so the collapse arrow isn't cramped.
        padding: _collapsed
            ? const EdgeInsets.symmetric(horizontal: 16)
            : const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Collapse arrow lives above the expanded card.
            if (!_collapsed)
              InkWell(
                onTap: () => _setCollapsed(true),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 12, 6),
                  child: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            // Stretches between the compact chip and the full-width card.
            AnimatedSize(
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              alignment: Alignment.centerLeft,
              // Frosted glass: blur the ambient light behind the tile.
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _collapsed
                          ? () => _setCollapsed(false)
                          : storage.hasProfile && !_disconnecting
                              ? () => unawaited(_handleTileTap())
                              : null,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      child: Ink(
                        decoration: BoxDecoration(
                          color: vkActive
                              ? selectedColor.withValues(alpha: 0.14)
                              : glassColor,
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          border: vkActive
                              ? Border.all(
                                  color: selectedColor.withValues(alpha: 0.4),
                                )
                              : null,
                          boxShadow: vkActive
                              ? [
                                  BoxShadow(
                                    color:
                                        selectedColor.withValues(alpha: 0.18),
                                    blurRadius: 24,
                                    spreadRadius: 1,
                                  ),
                                ]
                              : null,
                        ),
                        child: _collapsed
                            ? _CollapsedChip(
                                vkLive: vkLive,
                                loading: _loading,
                                colors: colors,
                              )
                            : SizedBox(
                                width: double.infinity,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 10),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Row(
                                        children: [
                                          const _VkLogo(size: 14),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              profileName,
                                              style: AppTypography.heading(
                                                '',
                                                color: colors.textPrimary,
                                                size: 15,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          if (_loading)
                                            const SizedBox(
                                              width: 14,
                                              height: 14,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: AppColors.accent,
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        storage.hasProfile
                                            ? 'Маскировка под звонки VK'
                                            : 'Импорт: vk-turn:// через Add',
                                        style: AppTypography.mono(
                                          '',
                                          color: colors.textSecondary,
                                          size: 11,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      if (showStatus) ...[
                                        const SizedBox(height: 6),
                                        _StatusLine(
                                          title: _statusTitle,
                                          detail: _statusDetail,
                                          loading: _loading,
                                          captchaRedirectUri:
                                              _captchaRedirectUri,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// VK TURN tucked away into a short chip; tap to stretch it back open.
class _CollapsedChip extends StatelessWidget {
  final bool vkLive;
  final bool loading;
  final AppThemeColors colors;

  const _CollapsedChip({
    required this.vkLive,
    required this.loading,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final dotColor = vkLive
        ? AppColors.connected
        : loading
            ? AppColors.connecting
            : colors.textSecondary.withValues(alpha: 0.4);

    // Short chip: arrow on the left, "vk turn", sized to its content.
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 2, 12, 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.keyboard_arrow_right_rounded,
            size: 20,
            color: colors.textSecondary,
          ),
          const SizedBox(width: 4),
          Text(
            'vk turn',
            style: AppTypography.mono(
              '',
              color: colors.textSecondary,
              size: 11,
            ),
            maxLines: 1,
          ),
          if (loading) ...[
            const SizedBox(width: 8),
            const SizedBox(
              width: 10,
              height: 10,
              child: CircularProgressIndicator(
                strokeWidth: 1.5,
                color: AppColors.accent,
              ),
            ),
          ] else if (vkLive) ...[
            const SizedBox(width: 8),
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One-line status inside the VK TURN server tile.
class _StatusLine extends StatelessWidget {
  final String title;
  final String detail;
  final bool loading;
  final String captchaRedirectUri;

  const _StatusLine({
    required this.title,
    required this.detail,
    required this.loading,
    required this.captchaRedirectUri,
  });

  bool get _isCaptcha =>
      title.contains('Капча') || detail.toLowerCase().contains('капч');

  bool get _isError => title.contains('Ошибка');

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const vkBlue = Color(0xFF0077FF);
    final statusColor = _isCaptcha
        ? vkBlue
        : _isError
            ? AppColors.disconnected
            : colors.textSecondary;
    final text = [
      if (title.isNotEmpty) title,
      if (detail.isNotEmpty) detail,
    ].join(' · ');
    final showCaptchaButton = _isCaptcha &&
        captchaRedirectUri.isNotEmpty &&
        VkTurnProxyService.instance.captchaPresentationEnabled;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              _isCaptcha
                  ? Icons.security_rounded
                  : _isError
                      ? Icons.error_outline_rounded
                      : loading
                          ? Icons.hourglass_top_rounded
                          : Icons.info_outline_rounded,
              size: 12,
              color: statusColor,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                text,
                style: AppTypography.mono(
                  '',
                  color: statusColor,
                  size: 10,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (loading) ...[
              const SizedBox(width: 6),
              Text(
                'тап — отмена',
                style: AppTypography.mono(
                  '',
                  color: colors.textSecondary.withValues(alpha: 0.7),
                  size: 9,
                ),
              ),
            ],
          ],
        ),
        if (showCaptchaButton)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              ),
              onPressed: () => VkCaptchaWebViewSheet.show(
                context,
                redirectUri: captchaRedirectUri,
                startRevealed: true,
              ),
              icon: const Icon(Icons.open_in_browser, size: 14),
              label: const Text('Открыть капчу'),
            ),
          ),
      ],
    );
  }
}

class _VkLogo extends StatelessWidget {
  final double size;
  const _VkLogo({required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size + 6,
      height: size + 6,
      decoration: BoxDecoration(
        color: const Color(0xFF0077FF),
        borderRadius: BorderRadius.circular((size + 6) / 4),
      ),
      child: Center(
        child: Text(
          'VK',
          style: TextStyle(
            color: Colors.white,
            fontSize: size * 0.58,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
      ),
    );
  }
}

/// Stops VK TURN bridge and VPN before subscription removal.
Future<void> stopVkTurnConnection(BuildContext context) async {
  final vpnBloc = context.read<VpnConnectionBloc>();
  VkTurnProxyService.instance.cancelConnectSession();
  if (vpnBloc.state.isConnected || vpnBloc.state.vpnStatus.isConnecting) {
    vpnBloc.add(VpnDisconnectRequested());
    await waitForVpnBlocDisconnected(vpnBloc);
  } else if (VkTurnProxyService.instance.isBridgeActive) {
    await VkTurnProxyService.instance.stop();
  }
}
