import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/core/utils/server_grouper.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';
import 'package:vless_vpn_app/presentation/widgets/add_server_sheet.dart';
import 'package:vless_vpn_app/presentation/widgets/section_header.dart';
import 'package:vless_vpn_app/presentation/widgets/server_tile.dart';
import 'package:vless_vpn_app/presentation/widgets/tech_grid_background.dart';

class ServersPage extends StatefulWidget {
  const ServersPage({super.key});

  @override
  State<ServersPage> createState() => _ServersPageState();
}

class _ServersPageState extends State<ServersPage> {
  @override
  void initState() {
    super.initState();
    context.read<ServerListCubit>().loadServers();
  }

  Future<void> _showAddSheet() async {
    final cubit = context.read<ServerListCubit>();
    final result = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: AddServerSheet(
          onAddLink: (link) async {
            final server = await cubit.addFromLink(link);
            return server != null ? 1 : null;
          },
          onAddSubscription: (url) async {
            final count = await cubit.addFromSubscriptionUrl(url);
            return count > 0 ? count : null;
          },
        ),
      ),
    );

    if ((result ?? 0) > 0 && mounted) {
      final msg = result == 1
          ? 'Node added'
          : '$result nodes imported';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _refreshSubscription() async {
    final cubit = context.read<ServerListCubit>();
    final changed = await cubit.refreshSubscription();
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          changed > 0
              ? '$changed node(s) updated'
              : 'Subscription is up to date',
        ),
      ),
    );
  }

  void _deleteServer(Server server) {
    final cubit = context.read<ServerListCubit>();
    final backup = server;

    cubit.removeServer(server.id);

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Removed "${server.name}"'),
        action: SnackBarAction(
          label: 'UNDO',
          onPressed: () => cubit.restoreServer(backup),
        ),
        duration: const Duration(seconds: 5),
      ),
    );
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
            'NODES',
            style: AppTypography.display('', color: colors.textPrimary, size: 22),
          ),
          actions: [
            BlocBuilder<ServerListCubit, ServerListState>(
              builder: (context, state) {
                return IconButton(
                  tooltip: 'Refresh subscription',
                  onPressed: state is ServerListLoaded ? _refreshSubscription : null,
                  icon: const Icon(Icons.sync_rounded),
                );
              },
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _showAddSheet,
          icon: const Icon(Icons.add_link_rounded),
          label: Text(
            'ADD',
            style: AppTypography.label('', size: 11),
          ),
        ),
        body: BlocBuilder<ServerListCubit, ServerListState>(
          builder: (context, state) {
            if (state is ServerListLoading) {
              return const Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              );
            }

            if (state is ServerListError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        color: AppColors.disconnected,
                        size: 48,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        state.message,
                        style: AppTypography.mono(
                          '',
                          color: colors.textSecondary,
                          size: 12,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () =>
                            context.read<ServerListCubit>().loadServers(),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              );
            }

            if (state is ServerListLoaded) {
              if (state.servers.isEmpty) {
                return _EmptyState(onAdd: _showAddSheet);
              }

              final isConnected = context
                  .watch<VpnConnectionBloc>()
                  .state
                  .isConnected;
              final groups = ServerGrouper.group(state.servers);

              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                itemCount: groups.length,
                itemBuilder: (context, groupIndex) {
                  final group = groups[groupIndex];

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SectionHeader(
                        title: group.title,
                        subtitle: group.subtitle,
                        trailing: group.id != 'direct'
                            ? IconButton(
                                tooltip: 'Refresh subscription',
                                onPressed: _refreshSubscription,
                                icon: Icon(
                                  Icons.cloud_sync_rounded,
                                  color: colors.textSecondary,
                                  size: 20,
                                ),
                              )
                            : null,
                      ),
                      ...group.servers.map((server) {
                        final isSelected =
                            server.id == state.selectedServerId;

                        return ServerTile(
                          server: server,
                          isSelected: isSelected,
                          onTap: () {
                            if (isConnected) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Disconnect before switching nodes',
                                  ),
                                ),
                              );
                              return;
                            }
                            context
                                .read<ServerListCubit>()
                                .selectServer(server.id);
                          },
                          onDelete: () => _deleteServer(server),
                        );
                      }),
                    ],
                  );
                },
              );
            }

            return const SizedBox.shrink();
          },
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onAdd;

  const _EmptyState({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.25),
                ),
              ),
              child: const Icon(
                Icons.dns_rounded,
                color: AppColors.primary,
                size: 36,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'NO NODES',
              style: AppTypography.display('', color: colors.textPrimary, size: 20),
            ),
            const SizedBox(height: 8),
            Text(
              'Add a vless:// link or subscription URL',
              style: AppTypography.mono(
                '',
                color: colors.textSecondary,
                size: 12,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_link_rounded),
              label: const Text('Add Node'),
            ),
          ],
        ),
      ),
    );
  }
}
