import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/core/localization/app_strings.dart';
import 'package:vless_vpn_app/core/services/tspu_forensic_service.dart';
import 'package:vless_vpn_app/core/services/tspu_verdict_compiler.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/domain/entities/tspu_audit_result.dart';
import 'package:vless_vpn_app/domain/entities/tspu_audit_settings.dart';
import 'package:vless_vpn_app/domain/usecases/disconnect_vpn.dart';
import 'package:vless_vpn_app/domain/usecases/get_tspu_audit_settings.dart';
import 'package:vless_vpn_app/domain/usecases/get_vpn_status.dart';
import 'package:vless_vpn_app/domain/usecases/set_tspu_audit_settings.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/tspu_audit/tspu_audit_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/tspu_audit/tspu_audit_state.dart';
import 'package:vless_vpn_app/presentation/widgets/section_header.dart';
import 'package:vless_vpn_app/presentation/widgets/tech_grid_background.dart';

class TspuAuditPage extends StatelessWidget {
  const TspuAuditPage({super.key});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<TspuAuditSettings>(
      future: sl<GetTspuAuditSettings>()(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return TechGridBackground(
            showGlow: false,
            child: Scaffold(
              backgroundColor: Colors.transparent,
              appBar: AppBar(backgroundColor: Colors.transparent),
              body: const Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              ),
            ),
          );
        }

        final strings = context.strings;
        return BlocProvider(
          create: (_) => TspuAuditCubit(
            initialSettings: snapshot.data!,
            forensicService: sl<TspuForensicService>(),
            verdictCompiler: sl<TspuVerdictCompiler>(),
            disconnectVpn: sl<DisconnectVpn>(),
            getVpnStatus: sl<GetVpnStatus>(),
            setTspuAuditSettings: sl<SetTspuAuditSettings>(),
            strings: strings,
          ),
          child: const _TspuAuditView(),
        );
      },
    );
  }
}

class _TspuAuditView extends StatefulWidget {
  const _TspuAuditView();

  @override
  State<_TspuAuditView> createState() => _TspuAuditViewState();
}

class _TspuAuditViewState extends State<_TspuAuditView> {
  final _scrollController = ScrollController();
  late final TextEditingController _ruvdsController;
  late final TextEditingController _foreignController;
  late final TextEditingController _portController;
  late final TextEditingController _balancerController;
  late final TextEditingController _frontingController;
  late final TextEditingController _timeoutController;
  late final TextEditingController _whitelistController;
  bool _controllersReady = false;

  @override
  void initState() {
    super.initState();
    final settings = context.read<TspuAuditCubit>().state.settings;
    _ruvdsController = TextEditingController(text: settings.ruvdsIp);
    _foreignController = TextEditingController(text: settings.foreignTestIp);
    _portController = TextEditingController(text: '${settings.customPort}');
    _balancerController = TextEditingController(text: settings.balancerIp);
    _frontingController =
        TextEditingController(text: settings.domainFrontingHost);
    _timeoutController = TextEditingController(text: '${settings.timeoutSec}');
    _whitelistController = TextEditingController(
      text: settings.whitelistUrls.join('\n'),
    );
    _controllersReady = true;
  }

  @override
  void dispose() {
    _scrollController.dispose();
    if (_controllersReady) {
      _ruvdsController.dispose();
      _foreignController.dispose();
      _portController.dispose();
      _balancerController.dispose();
      _frontingController.dispose();
      _timeoutController.dispose();
      _whitelistController.dispose();
    }
    super.dispose();
  }

  TspuAuditSettings _readSettingsFromFields() {
    final whitelist = _whitelistController.text
        .split(RegExp(r'[\n,]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    return TspuAuditSettings(
      ruvdsIp: _ruvdsController.text.trim(),
      foreignTestIp: _foreignController.text.trim(),
      customPort: int.tryParse(_portController.text.trim()) ?? 8448,
      balancerIp: _balancerController.text.trim(),
      domainFrontingHost: _frontingController.text.trim(),
      timeoutSec: int.tryParse(_timeoutController.text.trim()) ?? 5,
      whitelistUrls: whitelist.isEmpty
          ? TspuAuditSettings.defaults.whitelistUrls
          : whitelist,
    );
  }

  Future<void> _saveSettings() async {
    await context.read<TspuAuditCubit>().updateSettings(_readSettingsFromFields());
  }

  Future<void> _runAudit() async {
    await _saveSettings();
    if (!mounted) return;
    await context.read<TspuAuditCubit>().runAudit();
  }

  Future<void> _copyReport(TspuAuditCubit cubit) async {
    final text = cubit.buildCopyReport();
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.strings.tspuReportCopied)),
    );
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

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final colors = context.colors;

    return TechGridBackground(
      showGlow: false,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: Icon(Icons.arrow_back_rounded, color: colors.textPrimary),
            onPressed: () => context.pop(),
          ),
          title: Text(
            strings.tspuAuditTitle,
            style: AppTypography.heading('', color: colors.textPrimary, size: 16),
          ),
          actions: [
            BlocBuilder<TspuAuditCubit, TspuAuditState>(
              buildWhen: (a, b) => a.canCopy != b.canCopy,
              builder: (context, state) {
                return IconButton(
                  tooltip: strings.tspuCopyReport,
                  icon: Icon(Icons.copy_rounded, color: colors.textSecondary),
                  onPressed: state.canCopy
                      ? () => _copyReport(context.read<TspuAuditCubit>())
                      : null,
                );
              },
            ),
          ],
        ),
        body: BlocConsumer<TspuAuditCubit, TspuAuditState>(
          listenWhen: (a, b) => a.logs.length != b.logs.length || a.errorMessage != b.errorMessage,
          listener: (context, state) {
            _scrollToBottom();
            if (state.errorMessage != null) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(state.errorMessage!)),
              );
            }
          },
          builder: (context, state) {
            final cubit = context.read<TspuAuditCubit>();
            return ListView(
              padding: const EdgeInsets.all(16),
              controller: _scrollController,
              children: [
                Text(
                  strings.tspuAuditSubtitle,
                  style: AppTypography.mono(
                    '',
                    color: colors.textSecondary,
                    size: 11,
                  ),
                ),
                const SizedBox(height: 12),
                SectionHeader(title: strings.testSection),
                _SettingsCard(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        _field(strings.tspuRuvdsIpLabel, _ruvdsController,
                            hint: strings.tspuRuvdsIpHint),
                        _field(strings.tspuForeignIpLabel, _foreignController),
                        _field(strings.tspuCustomPortLabel, _portController,
                            keyboard: TextInputType.number),
                        _field(strings.tspuBalancerIpLabel, _balancerController),
                        _field(
                            strings.tspuFrontingHostLabel, _frontingController),
                        _field(strings.tspuTimeoutLabel, _timeoutController,
                            keyboard: TextInputType.number),
                        _field(
                          strings.tspuWhitelistUrlsLabel,
                          _whitelistController,
                          hint: strings.tspuWhitelistUrlsHint,
                          maxLines: 4,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _TestStatusRow(state: state, strings: strings),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: state.isRunning ? null : _runAudit,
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
                      state.phase == TspuAuditPhase.disconnectingVpn
                          ? strings.tspuVpnDisconnecting
                          : state.isRunning
                              ? strings.tspuAuditRunning
                              : strings.tspuRunAudit,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SectionHeader(title: 'TERMINAL'),
                _TerminalView(logs: state.logs, colors: colors),
                if (state.phase == TspuAuditPhase.completed) ...[
                  const SizedBox(height: 16),
                  SectionHeader(title: strings.tspuDiagnosisTitle),
                  _DiagnosisPanel(
                    verdicts: cubit.failedVerdicts(),
                    summary: state.summary,
                    colors: colors,
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: state.canCopy
                          ? () => _copyReport(cubit)
                          : null,
                      icon: const Icon(Icons.copy_rounded),
                      label: Text(strings.tspuCopyReport),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    String? hint,
    TextInputType keyboard = TextInputType.text,
    int maxLines = 1,
  }) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controller,
        keyboardType: keyboard,
        maxLines: maxLines,
        enabled: !context.watch<TspuAuditCubit>().state.isRunning,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        ),
        style: AppTypography.mono('', color: colors.textPrimary, size: 12),
        onSubmitted: (_) => _saveSettings(),
        onEditingComplete: _saveSettings,
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  final Widget child;
  const _SettingsCard({required this.child});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.border),
        color: colors.card,
      ),
      child: child,
    );
  }
}

class _TestStatusRow extends StatelessWidget {
  final TspuAuditState state;
  final AppStrings strings;

  const _TestStatusRow({required this.state, required this.strings});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: List.generate(7, (i) {
        final id = i + 1;
        final status = state.statusFor(id);
        return _StatusDot(id: id, status: status);
      }),
    );
  }
}

class _StatusDot extends StatelessWidget {
  final int id;
  final TspuTestStatus status;

  const _StatusDot({required this.id, required this.status});

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      TspuTestStatus.pass => AppColors.connected,
      TspuTestStatus.fail => AppColors.disconnected,
      TspuTestStatus.skip => AppColors.connecting,
      TspuTestStatus.error => AppColors.disconnected,
      TspuTestStatus.running => AppColors.primary,
      TspuTestStatus.pending =>
        context.colors.textSecondary.withValues(alpha: 0.35),
    };

    return Column(
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            boxShadow: status == TspuTestStatus.running
                ? [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.5),
                      blurRadius: 6,
                    ),
                  ]
                : null,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '$id',
          style: AppTypography.mono(
            '',
            color: context.colors.textSecondary,
            size: 9,
          ),
        ),
      ],
    );
  }
}

class _TerminalView extends StatelessWidget {
  final List<String> logs;
  final AppThemeColors colors;

  const _TerminalView({required this.logs, required this.colors});

  @override
  Widget build(BuildContext context) {
    final text = logs.isEmpty ? '> ready_' : logs.join('\n');
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: SelectableText(
          text,
          style: AppTypography.mono('', color: colors.textPrimary, size: 11),
        ),
      ),
    );
  }
}

class _DiagnosisPanel extends StatelessWidget {
  final List<String> verdicts;
  final String? summary;
  final AppThemeColors colors;

  const _DiagnosisPanel({
    required this.verdicts,
    required this.summary,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (verdicts.isEmpty)
              Text(
                strings.tspuSummaryClean,
                style: AppTypography.mono(
                  '',
                  color: AppColors.connected,
                  size: 11,
                ),
              )
            else
              ...verdicts.map(
                (v) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    '• $v',
                    style: AppTypography.mono(
                      '',
                      color: colors.textPrimary,
                      size: 11,
                    ),
                  ),
                ),
              ),
            if (summary != null && verdicts.isNotEmpty) ...[
              const Divider(height: 16),
              Text(
                summary!,
                style: AppTypography.heading(
                  '',
                  color: AppColors.connecting,
                  size: 13,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
