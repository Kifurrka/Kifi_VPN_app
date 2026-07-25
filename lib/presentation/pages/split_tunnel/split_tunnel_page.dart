import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/constants/route_constants.dart';
import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/data/datasources/installed_apps_datasource.dart';
import 'package:vless_vpn_app/domain/entities/split_tunnel_rule.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/split_tunnel/split_tunnel_cubit.dart';
import 'package:vless_vpn_app/presentation/widgets/ambient/ambient_background.dart';

class SplitTunnelPage extends StatefulWidget {
  /// When set (embedded inline inside the Settings morph panel), collapses
  /// back to the settings list instead of navigating away, and replaces
  /// the back arrow with a close (X) action in the same app-bar row.
  final VoidCallback? onClose;

  const SplitTunnelPage({super.key, this.onClose});

  @override
  State<SplitTunnelPage> createState() => _SplitTunnelPageState();
}

class _SplitTunnelPageState extends State<SplitTunnelPage> {
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadApps();
  }

  Future<void> _loadApps() async {
    try {
      await context.read<SplitTunnelCubit>().loadApps(sl<InstalledAppsDatasource>());
    } on PlatformException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.strings.couldNotLoadApps('${e.message}'))),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.strings.couldNotLoadApps('$e'))),
        );
      }
    }
  }

  Future<void> _autoConfigure() async {
    final messenger = ScaffoldMessenger.of(context);
    final strings = context.strings;
    final count = await context.read<SplitTunnelCubit>().autoConfigureRussianApps();
    messenger.showSnackBar(
      SnackBar(content: Text(strings.autoConfigureDone(count))),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final strings = context.strings;
    final isDesktop = Platform.isWindows || Platform.isLinux || Platform.isMacOS;

    return AmbientVpnBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: widget.onClose ?? () => context.go(RouteConstants.settings),
          ),
          title: Text(
            strings.splitTitle,
            style: AppTypography.display('', color: colors.textPrimary, size: 22),
          ),
        ),
        floatingActionButton: BlocBuilder<SplitTunnelCubit, SplitTunnelState>(
          builder: (context, state) {
            if (state is! SplitTunnelLoaded || isDesktop) {
              return const SizedBox.shrink();
            }
            return FloatingActionButton.extended(
              onPressed: _autoConfigure,
              icon: const Icon(Icons.auto_fix_high_rounded),
              label: Text(
                strings.autoConfigure,
                style: AppTypography.label('', size: 11),
              ),
            );
          },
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
                      strings.loadingLabel(isDesktop),
                      style: AppTypography.mono('', color: colors.textSecondary),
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

            if (state is! SplitTunnelLoaded) {
              return const SizedBox.shrink();
            }

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: TextField(
                    controller: _searchController,
                    onChanged: context.read<SplitTunnelCubit>().search,
                    decoration: InputDecoration(
                      hintText: strings.searchHint(isDesktop),
                      prefixIcon:
                          Icon(Icons.search_rounded, color: colors.textSecondary),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: _ModeChip(
                          label: strings.excludeLabel(isDesktop),
                          selected:
                              state.config.mode == SplitTunnelMode.excludeApps,
                          onTap: () => context
                              .read<SplitTunnelCubit>()
                              .setMode(SplitTunnelMode.excludeApps),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _ModeChip(
                          label: strings.includeLabel(isDesktop),
                          selected:
                              state.config.mode == SplitTunnelMode.includeApps,
                          onTap: () => context
                              .read<SplitTunnelCubit>()
                              .setMode(SplitTunnelMode.includeApps),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                    itemCount: state.filteredRules.length,
                    itemBuilder: (context, index) {
                      final rule = state.filteredRules[index];
                      return _AppRuleTile(rule: rule);
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary.withValues(alpha: 0.15) : colors.card,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(
            color: selected ? AppColors.primary : colors.border,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: AppTypography.label(
            '',
            color: selected ? AppColors.primary : colors.textSecondary,
            size: 11,
          ),
        ),
      ),
    );
  }
}

class _AppRuleTile extends StatelessWidget {
  final AppRule rule;

  const _AppRuleTile({required this.rule});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.border),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Material(
          color: colors.card,
          child: SwitchListTile(
        value: rule.isEnabled,
        secondary: _AppIcon(rule: rule),
        title: Text(
          rule.appName,
          style: AppTypography.heading('', color: colors.textPrimary, size: 14),
        ),
        subtitle: Text(
          rule.packageName,
          style: AppTypography.mono('', color: colors.textSecondary, size: 10),
        ),
        onChanged: (_) =>
            context.read<SplitTunnelCubit>().toggleApp(rule.packageName),
          ),
        ),
      ),
    );
  }
}

class _AppIcon extends StatelessWidget {
  final AppRule rule;
  const _AppIcon({required this.rule});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final icon = rule.iconBytes;
    if (icon != null && icon.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.memory(
          icon,
          width: 36,
          height: 36,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => _fallback(colors),
        ),
      );
    }
    return _fallback(colors);
  }

  Widget _fallback(AppThemeColors colors) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: colors.border.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(Icons.apps_rounded, color: colors.textSecondary, size: 20),
    );
  }
}
