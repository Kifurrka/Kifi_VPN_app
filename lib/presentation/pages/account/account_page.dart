import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/constants/route_constants.dart';
import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/core/services/bootstrap_connector.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/core/utils/app_log.dart';
import 'package:vless_vpn_app/core/utils/external_link_launcher.dart';
import 'package:vless_vpn_app/domain/entities/account.dart';
import 'package:vless_vpn_app/presentation/blocs/account/account_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';
import 'package:vless_vpn_app/presentation/widgets/ambient/ambient_background.dart';

/// Account screen: registers the device, links it to Telegram, and shows the
/// account's subscriptions (auto-imported into the server list as "our",
/// non-deletable groups).
class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return AmbientVpnBackground(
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
            'Аккаунт',
            style: AppTypography.heading('', color: colors.textPrimary, size: 16),
          ),
          actions: [
            BlocBuilder<AccountCubit, AccountState>(
              builder: (context, state) {
                if (state is! AccountLoaded) return const SizedBox.shrink();
                return IconButton(
                  tooltip: 'Выйти',
                  icon: Icon(Icons.logout_rounded, color: colors.textSecondary),
                  onPressed: () => _confirmLogout(context),
                );
              },
            ),
          ],
        ),
        body: BlocConsumer<AccountCubit, AccountState>(
          listener: _onStateChanged,
          builder: (context, state) {
            if (state is AccountLoading || state is AccountInitial) {
              return const Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              );
            }
            if (state is AccountBootstrapping) {
              return _BusyView(message: state.message);
            }
            if (state is AccountLinkRequired) {
              return _LinkRequiredView(
                onLink: () => _startLinking(context),
              );
            }
            if (state is AccountLinking) {
              return _LinkingView(
                onResend: () => _startLinking(context),
                onCancel: () => context.read<AccountCubit>().cancelLinking(),
              );
            }
            if (state is AccountLoaded) {
              return _AccountView(account: state.account);
            }
            if (state is AccountError) {
              return _ErrorView(
                message: state.message,
                onRetry: () => context.read<AccountCubit>().load(),
              );
            }
            return const SizedBox.shrink();
          },
        ),
      ),
    );
  }

  Future<void> _onStateChanged(
    BuildContext context,
    AccountState state,
  ) async {
    if (state is! AccountLoaded || state.subscriptionsImported) return;
    // Auto-import the account's subscriptions into the server list and mark
    // their groups as "ours" (non-deletable).
    final serverList = _readServerList(context);
    if (serverList != null) {
      final subs = state.account.usableSubscriptions;
      appLog(
        'AccountPage',
        'account loaded: ${state.account.subscriptions.length} sub(s), '
        '${subs.length} usable; '
        'importUrls=${subs.map((s) => s.importUrl).toList()}',
      );
      if (subs.isNotEmpty) {
        await serverList.importAccountSubscriptions(subs);
      }
      // Linking succeeded — the temporary bootstrap nodes are no longer needed
      // (the server also disables them automatically).
      await serverList.clearBootstrapServers();
    }
    if (context.mounted) {
      context.read<AccountCubit>().markSubscriptionsImported();
    }
  }

  ServerListCubit? _readServerList(BuildContext context) {
    try {
      return context.read<ServerListCubit>();
    } catch (_) {
      return null;
    }
  }

  Future<void> _startLinking(BuildContext context) async {
    final cubit = context.read<AccountCubit>();
    final serverList = _readServerList(context);
    final messenger = ScaffoldMessenger.of(context);

    // 1. Bring up the hidden bootstrap VPN so Telegram is reachable.
    if (serverList != null) {
      final boot = await cubit.requestBootstrap();
      if (boot == null) return; // error state already shown
      final ids = await serverList
          .importBootstrapServers(boot.subscriptionContentBase64);
      final connected = await sl<BootstrapConnector>()
          .connectFirstAvailable([ids.primaryId, ids.fallbackId]);
      if (!connected) {
        cubit.reportError(
          'Не удалось установить соединение. Попробуйте ещё раз.',
        );
        return;
      }
    }

    // 2. Start the one-time link and open Telegram.
    final link = await cubit.startLinking();
    if (link == null) return;
    final opened = await openExternalWithFallback(
      link.deeplink,
      fallback: link.webFallback,
    );
    if (!opened) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Не удалось открыть Telegram')),
      );
    }
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final cubit = context.read<AccountCubit>();
    final serverList = _readServerList(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Выйти из аккаунта?'),
        content: const Text(
          'Устройство будет отвязано. Подписки аккаунта останутся в списке, '
          'но станут обычными (их можно будет удалить).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Выйти'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await serverList?.clearAccountOwnedGroups();
    await cubit.logout();
  }
}

// ── Link-required ──────────────────────────────────────────────────────────

class _LinkRequiredView extends StatelessWidget {
  final VoidCallback onLink;

  const _LinkRequiredView({required this.onLink});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.link_rounded, size: 56, color: AppColors.primary),
            const SizedBox(height: 20),
            Text(
              'Привязать устройство к аккаунту?',
              textAlign: TextAlign.center,
              style: AppTypography.heading('',
                  color: colors.textPrimary, size: 18),
            ),
            const SizedBox(height: 10),
            Text(
              'Откроется Telegram-бот. Подтвердите привязку, и подписки '
              'аккаунта появятся здесь автоматически.',
              textAlign: TextAlign.center,
              style: AppTypography.mono('',
                  color: colors.textSecondary, size: 12),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: onLink,
                icon: const Icon(Icons.telegram, size: 20),
                label: const Text('Войти через Telegram'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Linking (polling) ──────────────────────────────────────────────────────

class _LinkingView extends StatelessWidget {
  final VoidCallback onResend;
  final VoidCallback onCancel;

  const _LinkingView({required this.onResend, required this.onCancel});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: AppColors.primary),
            const SizedBox(height: 24),
            Text(
              'Ожидаем подтверждения в Telegram…',
              textAlign: TextAlign.center,
              style: AppTypography.heading('',
                  color: colors.textPrimary, size: 16),
            ),
            const SizedBox(height: 10),
            Text(
              'Подтвердите привязку в боте. Экран обновится автоматически.',
              textAlign: TextAlign.center,
              style: AppTypography.mono('',
                  color: colors.textSecondary, size: 12),
            ),
            const SizedBox(height: 24),
            TextButton(
              onPressed: onResend,
              child: const Text('Открыть Telegram ещё раз'),
            ),
            TextButton(
              onPressed: onCancel,
              child: Text(
                'Отмена',
                style: TextStyle(color: colors.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Loaded account ─────────────────────────────────────────────────────────

class _AccountView extends StatelessWidget {
  final Account account;

  const _AccountView({required this.account});

  @override
  Widget build(BuildContext context) {
    final subs = account.subscriptions;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _ProfileCard(account: account),
        const SizedBox(height: 20),
        if (subs.isEmpty)
          _NoSubscriptions(
            onBuy: () => context.push(RouteConstants.accountStore),
          )
        else ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Подписки',
                style: AppTypography.heading('',
                    color: context.colors.textPrimary, size: 15),
              ),
              TextButton.icon(
                onPressed: () => context.push(RouteConstants.accountStore),
                icon: const Icon(Icons.add_shopping_cart_rounded, size: 16),
                label: const Text('Купить'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final sub in subs)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _SubscriptionCard(sub: sub),
            ),
        ],
      ],
    );
  }
}

class _ProfileCard extends StatelessWidget {
  final Account account;

  const _ProfileCard({required this.account});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tg = account.telegram;
    final name = tg?.displayName ?? 'Анонимный аккаунт';
    final initials = _initials(name);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [AppColors.primary, AppColors.primaryLight],
              ),
            ),
            child: Text(
              initials,
              style: AppTypography.heading('', color: Colors.white, size: 18),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: AppTypography.heading('',
                      color: colors.textPrimary, size: 16),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  tg?.username != null ? '@${tg!.username}' : 'Telegram',
                  style: AppTypography.mono('',
                      color: colors.textSecondary, size: 11),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _initials(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return (parts[0][0] + parts[1][0]).toUpperCase();
    }
    return trimmed.characters.first.toUpperCase();
  }
}

class _NoSubscriptions extends StatelessWidget {
  final VoidCallback onBuy;

  const _NoSubscriptions({required this.onBuy});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        children: [
          Icon(Icons.shopping_bag_outlined, size: 44, color: AppColors.primary),
          const SizedBox(height: 14),
          Text(
            'Нет активных подписок',
            style:
                AppTypography.heading('', color: colors.textPrimary, size: 15),
          ),
          const SizedBox(height: 6),
          Text(
            'Оформите подписку, чтобы получить доступ к серверам.',
            textAlign: TextAlign.center,
            style:
                AppTypography.mono('', color: colors.textSecondary, size: 12),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: onBuy,
              child: const Text('Купить подписку'),
            ),
          ),
        ],
      ),
    );
  }
}

class _SubscriptionCard extends StatelessWidget {
  final AccountSubscription sub;

  const _SubscriptionCard({required this.sub});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  sub.serviceName.isEmpty ? 'Подписка' : sub.serviceName,
                  style: AppTypography.heading('',
                      color: colors.textPrimary, size: 15),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _StatusChip(status: sub.status),
            ],
          ),
          if (sub.tariffName != null && sub.tariffName!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              sub.tariffName!,
              style:
                  AppTypography.mono('', color: colors.textSecondary, size: 11),
            ),
          ],
          const SizedBox(height: 12),
          _InfoRow(
            icon: Icons.schedule_rounded,
            label: 'Действует до',
            value: sub.isUnlimitedTime ? '∞' : _formatDate(sub.expiresAt!),
          ),
          const SizedBox(height: 6),
          _TrafficRow(sub: sub),
        ],
      ),
    );
  }

  String _formatDate(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year}';
  }
}

class _TrafficRow extends StatelessWidget {
  final AccountSubscription sub;

  const _TrafficRow({required this.sub});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final used = sub.usedTrafficBytes;
    final limit = sub.dataLimitBytes;
    final valueText = limit == null
        ? '${_formatBytes(used)} / ∞'
        : '${_formatBytes(used)} / ${_formatBytes(limit)}';

    double? progress;
    if (limit != null && limit > 0) {
      progress = (used / limit).clamp(0.0, 1.0);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _InfoRow(
          icon: Icons.data_usage_rounded,
          label: 'Трафик',
          value: valueText,
        ),
        if (progress != null) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: colors.border,
              valueColor: AlwaysStoppedAnimation(
                progress > 0.9 ? AppColors.connecting : AppColors.primary,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        Icon(icon, size: 15, color: colors.textSecondary),
        const SizedBox(width: 8),
        Text(
          label,
          style: AppTypography.mono('', color: colors.textSecondary, size: 12),
        ),
        const Spacer(),
        Text(
          value,
          style: AppTypography.mono('', color: colors.textPrimary, size: 12),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  final AccountSubscriptionStatus status;

  const _StatusChip({required this.status});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      AccountSubscriptionStatus.active => ('Активна', AppColors.connected),
      AccountSubscriptionStatus.limited => ('Лимит', AppColors.connecting),
      AccountSubscriptionStatus.expired => ('Истекла', AppColors.disconnected),
      AccountSubscriptionStatus.disabled => ('Отключена', AppColors.disconnected),
      AccountSubscriptionStatus.unknown => ('—', context.colors.textSecondary),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: AppTypography.label('', color: color, size: 10),
      ),
    );
  }
}

class _BusyView extends StatelessWidget {
  final String message;

  const _BusyView({required this.message});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: AppColors.primary),
            const SizedBox(height: 24),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTypography.heading('',
                  color: colors.textPrimary, size: 16),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded,
                size: 48, color: AppColors.disconnected),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style:
                  AppTypography.mono('', color: colors.textSecondary, size: 12),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: onRetry,
              child: const Text('Повторить'),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final str = value >= 100 || unit == 0
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
  return '$str ${units[unit]}';
}
