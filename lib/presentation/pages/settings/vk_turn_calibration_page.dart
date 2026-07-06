import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/constants/route_constants.dart';
import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/core/localization/app_strings.dart';
import 'package:vless_vpn_app/core/services/vk_turn_calibration_service.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/domain/entities/vk_turn_calibration_result.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/vk_turn_calibration/vk_turn_calibration_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/vk_turn_calibration/vk_turn_calibration_state.dart';
import 'package:vless_vpn_app/presentation/widgets/section_header.dart';
import 'package:vless_vpn_app/presentation/widgets/tech_grid_background.dart';
import 'package:vless_vpn_app/presentation/widgets/vk_turn_proxy_captcha_listener.dart';
import 'package:vless_vpn_app/services/tunnel_config_storage.dart';

class VkTurnCalibrationPage extends StatelessWidget {
  const VkTurnCalibrationPage({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return VkTurnProxyCaptchaListener(
      child: BlocProvider(
        create: (_) => VkTurnCalibrationCubit(
          service: sl<VkTurnCalibrationService>(),
          strings: strings,
        )..refreshSessionReady(),
        child: const _VkTurnCalibrationView(),
      ),
    );
  }
}

class _VkTurnCalibrationView extends StatefulWidget {
  const _VkTurnCalibrationView();

  @override
  State<_VkTurnCalibrationView> createState() => _VkTurnCalibrationViewState();
}

class _VkTurnCalibrationViewState extends State<_VkTurnCalibrationView> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _runCalibration() async {
    await context.read<VkTurnCalibrationCubit>().runCalibration();
  }

  Future<void> _copyReport(VkTurnCalibrationCubit cubit) async {
    await Clipboard.setData(ClipboardData(text: cubit.buildCopyReport()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.strings.vkTurnCalibrationReportCopied)),
    );
  }

  void _leavePage() {
    final cubit = context.read<VkTurnCalibrationCubit>();
    if (cubit.state.isRunning) {
      cubit.cancelCalibration();
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(RouteConstants.settings);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final strings = context.strings;
    final hasProfile = TunnelConfigStorage.instance.hasProfile;

    return TechGridBackground(
      showGlow: false,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _leavePage();
        },
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(
              icon: Icon(Icons.arrow_back_rounded, color: colors.textPrimary),
              onPressed: _leavePage,
            ),
            title: Text(
              strings.vkTurnCalibrationTitle,
              style: AppTypography.display('', color: colors.textPrimary, size: 20),
            ),
          ),
          body: BlocConsumer<VkTurnCalibrationCubit, VkTurnCalibrationState>(
          listener: (context, state) {
            if (state.errorMessage != null) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(state.errorMessage!)),
              );
            }
            _scrollToBottom();
          },
          builder: (context, state) {
            final cubit = context.read<VkTurnCalibrationCubit>();
            return ListView(
              padding: const EdgeInsets.all(16),
              controller: _scrollController,
              children: [
                Text(
                  strings.vkTurnCalibrationSubtitle,
                  style: AppTypography.mono(
                    '',
                    color: colors.textSecondary,
                    size: 11,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  strings.vkTurnCalibrationDisclaimer,
                  style: AppTypography.mono(
                    '',
                    color: colors.textSecondary,
                    size: 10,
                  ),
                ),
                if (!hasProfile) ...[
                  const SizedBox(height: 12),
                  Text(
                    strings.vkTurnCalibrationNoProfile,
                    style: AppTypography.mono(
                      '',
                      color: AppColors.disconnected,
                      size: 11,
                    ),
                  ),
                ] else if (!state.sessionReady && !state.isRunning) ...[
                  const SizedBox(height: 12),
                  Text(
                    strings.vkTurnCalibrationRequiresConnect,
                    style: AppTypography.mono(
                      '',
                      color: AppColors.connecting,
                      size: 11,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                if (state.isRunning || state.phase == VkTurnCalibrationPhase.completed)
                  LinearProgressIndicator(
                    value: state.isRunning ? state.progressFraction : 1,
                    backgroundColor: colors.border,
                    color: AppColors.primary,
                  ),
                if (state.currentStep != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    state.currentStep!,
                    style: AppTypography.mono(
                      '',
                      color: AppColors.primary,
                      size: 11,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: !hasProfile || !state.canRun
                            ? null
                            : _runCalibration,
                        icon: state.isRunning
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.play_arrow_rounded),
                        label: Text(
                          state.isRunning
                              ? strings.vkTurnCalibrationRunning
                              : strings.vkTurnCalibrationRun,
                        ),
                      ),
                    ),
                    if (state.isRunning) ...[
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: cubit.cancelCalibration,
                        child: Text(strings.vkTurnCalibrationCancel),
                      ),
                    ],
                  ],
                ),
                if (!state.isRunning) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: cubit.refreshSessionReady,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(strings.vkTurnCalibrationRefreshSession),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SectionHeader(title: 'TERMINAL'),
                _TerminalView(logs: state.logs, colors: colors),
                if (state.report != null) ...[
                  const SizedBox(height: 16),
                  SectionHeader(title: strings.vkTurnCalibrationResultTitle),
                  _ResultCard(report: state.report!, strings: strings),
                  const SizedBox(height: 12),
                  if (state.canApply)
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => cubit.applyRecommendations(),
                        icon: const Icon(Icons.check_rounded),
                        label: Text(strings.vkTurnCalibrationApply),
                      ),
                    ),
                  if (state.applied) ...[
                    const SizedBox(height: 8),
                    Text(
                      strings.vkTurnCalibrationApplied,
                      style: AppTypography.mono(
                        '',
                        color: AppColors.connected,
                        size: 11,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: state.canCopy ? () => _copyReport(cubit) : null,
                      icon: const Icon(Icons.copy_rounded),
                      label: Text(strings.vkTurnCalibrationCopyReport),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Center(
                  child: TextButton(
                    onPressed: _leavePage,
                    child: Text(strings.backToSettings),
                  ),
                ),
              ],
            );
          },
        ),
      ),
      ),
    );
  }
}

class _TerminalView extends StatelessWidget {
  final List<String> logs;
  final dynamic colors;

  const _TerminalView({required this.logs, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 220,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.border),
        color: colors.card,
      ),
      child: logs.isEmpty
          ? Center(
              child: Text(
                '—',
                style: AppTypography.mono(
                  '',
                  color: colors.textSecondary,
                  size: 11,
                ),
              ),
            )
          : ListView.builder(
              itemCount: logs.length,
              itemBuilder: (context, i) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  logs[i],
                  style: AppTypography.mono(
                    '',
                    color: colors.textPrimary,
                    size: 10,
                  ),
                ),
              ),
            ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  final VkTurnCalibrationReport report;
  final AppStrings strings;

  const _ResultCard({required this.report, required this.strings});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.border),
        color: colors.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _row(
            strings.vkTurnCalibrationOriginal,
            'MTU ${report.original.mtu}',
            colors,
          ),
          const SizedBox(height: 8),
          _row(
            strings.vkTurnCalibrationRecommended,
            'MTU ${report.recommendedMtu}',
            colors,
            highlight: true,
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value, dynamic colors, {bool highlight = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.mono(
            '',
            color: colors.textSecondary,
            size: 10,
          ),
        ),
        Text(
          value,
          style: AppTypography.heading(
            '',
            color: highlight ? AppColors.primary : colors.textPrimary,
            size: 13,
          ),
        ),
      ],
    );
  }
}
