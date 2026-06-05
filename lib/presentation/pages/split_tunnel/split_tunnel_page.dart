import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/presentation/blocs/split_tunnel/split_tunnel_cubit.dart';
import 'package:vless_vpn_app/presentation/widgets/tech_grid_background.dart';

class SplitTunnelPage extends StatefulWidget {
  const SplitTunnelPage({super.key});

  @override
  State<SplitTunnelPage> createState() => _SplitTunnelPageState();
}

class _SplitTunnelPageState extends State<SplitTunnelPage> {
  static const _channel = MethodChannel('com.vpnapp/installed_apps');
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadApps();
  }

  Future<void> _loadApps() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('getInstalledApps');
      if (!mounted) return;

      final rules = (raw ?? []).map((e) {
        final map = Map<String, String>.from(e as Map);
        return AppRule(
          packageName: map['packageName'] ?? '',
          appName: map['appName'] ?? '',
        );
      }).where((r) => r.packageName.isNotEmpty).toList();

      if (mounted) {
        context.read<SplitTunnelCubit>().load(rules);
      }
    } on PlatformException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not load apps: ${e.message}')),
        );
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return TechGridBackground(
      showGlow: false,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(
            'SPLIT',
            style: AppTypography.display('', color: colors.textPrimary, size: 22),
          ),
        ),
        body: BlocBuilder<SplitTunnelCubit, SplitTunnelState>(
          builder: (context, state) {
            if (state is SplitTunnelInitial || state is SplitTunnelLoading) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(color: AppColors.primary),
                    const SizedBox(height: 16),
                    Text(
                      'SCANNING INSTALLED APPS...',
                      style: AppTypography.label(
                        '',
                        color: colors.textSecondary,
                        size: 10,
                      ),
                    ),
                  ],
                ),
              );
            }

            if (state is SplitTunnelError) {
              return Center(
                child: Text(
                  state.message,
                  style: AppTypography.mono('', color: colors.textSecondary),
                ),
              );
            }

            if (state is SplitTunnelLoaded) {
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: colors.card,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: colors.border),
                      ),
                      child: Row(
                        children: [
                          _ModeTab(
                            label: 'EXCLUDE',
                            isActive:
                                state.config.mode == SplitTunnelMode.excludeApps,
                            onTap: () => context
                                .read<SplitTunnelCubit>()
                                .setMode(SplitTunnelMode.excludeApps),
                          ),
                          _ModeTab(
                            label: 'INCLUDE',
                            isActive:
                                state.config.mode == SplitTunnelMode.includeApps,
                            onTap: () => context
                                .read<SplitTunnelCubit>()
                                .setMode(SplitTunnelMode.includeApps),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                    child: Text(
                      state.config.mode == SplitTunnelMode.excludeApps
                          ? 'VPN for all traffic except selected apps'
                          : 'VPN only for selected apps',
                      style: AppTypography.mono(
                        '',
                        color: colors.textSecondary,
                        size: 11,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: TextField(
                      controller: _searchController,
                      onChanged: context.read<SplitTunnelCubit>().search,
                      decoration: InputDecoration(
                        hintText: 'search apps...',
                        prefixIcon: Icon(Icons.search_rounded,
                            color: colors.textSecondary),
                      ),
                    ),
                  ),
                  if (state.config.enabledPackages.isNotEmpty)
                    Padding(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.accent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: AppColors.accent.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Text(
                              '${state.config.enabledPackages.length} SELECTED',
                              style: AppTypography.label(
                                '',
                                color: AppColors.accent,
                                size: 10,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      itemCount: state.filteredRules.length,
                      itemBuilder: (context, index) {
                        final rule = state.filteredRules[index];
                        return _AppTile(
                          rule: rule,
                          onToggle: () => context
                              .read<SplitTunnelCubit>()
                              .toggleApp(rule.packageName),
                        );
                      },
                    ),
                  ),
                ],
              );
            }

            return const SizedBox.shrink();
          },
        ),
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _ModeTab({
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isActive ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: AppTypography.label(
              label,
              color: isActive ? Colors.white : colors.textSecondary,
              size: 10,
            ),
          ),
        ),
      ),
    );
  }
}

class _AppTile extends StatelessWidget {
  final AppRule rule;
  final VoidCallback onToggle;

  const _AppTile({required this.rule, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: rule.isEnabled
            ? AppColors.primary.withValues(alpha: 0.08)
            : colors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: rule.isEnabled
              ? AppColors.primary.withValues(alpha: 0.3)
              : colors.border,
        ),
      ),
      child: ListTile(
        dense: true,
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: colors.border.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(Icons.apps_rounded,
              size: 18, color: colors.textSecondary),
        ),
        title: Text(
          rule.appName,
          style: AppTypography.heading('', color: colors.textPrimary, size: 14),
        ),
        subtitle: Text(
          rule.packageName,
          style: AppTypography.mono('', color: colors.textSecondary, size: 10),
        ),
        trailing: Switch(value: rule.isEnabled, onChanged: (_) => onToggle()),
        onTap: onToggle,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
