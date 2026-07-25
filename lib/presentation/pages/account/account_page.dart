import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/constants/route_constants.dart';
import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/core/services/secure_storage_service.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/core/utils/app_log.dart';
import 'package:vless_vpn_app/core/utils/deep_link_service.dart';
import 'package:vless_vpn_app/core/utils/external_link_launcher.dart';
import 'package:vless_vpn_app/domain/entities/account.dart';
import 'package:vless_vpn_app/domain/entities/yandex_channel.dart';
import 'package:vless_vpn_app/presentation/blocs/account/account_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/yandex_account/yandex_account_cubit.dart';
import 'package:vless_vpn_app/presentation/widgets/ambient/ambient_background.dart';
import 'package:vless_vpn_app/presentation/widgets/yandex_form_submit_sheet.dart';

/// Account screen: registers the device, links it to Telegram, and shows the
/// account's subscriptions (auto-imported into the server list as "our",
/// non-deletable groups).
class AccountPage extends StatefulWidget {
  /// Overrides the back button: when embedded in the header's morphing
  /// dropdown (see AccountMorphButton) this collapses the panel instead of
  /// popping the underlying route.
  final VoidCallback? onClose;

  const AccountPage({super.key, this.onClose});

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  @override
  void initState() {
    super.initState();
    // A Yandex OAuth code can arrive while this screen isn't mounted yet
    // (cold start after the app process was killed while backgrounded for
    // the system browser) — main.dart persists it durably and routes back
    // here; pick it up once the frame is up so `context` is safe to use.
    WidgetsBinding.instance.addPostFrameCallback((_) => _resumePendingOAuth());
  }

  Future<void> _resumePendingOAuth() async {
    final storage = sl<SecureStorageService>();
    final code = await storage.readYandexPendingOAuthCode();
    if (code == null || code.isEmpty) return;
    await storage.clearYandexPendingOAuthCode();
    if (!mounted) return;
    final cubit = context.read<YandexAccountCubit>();
    await cubit.yandexAuth(
      (formUrl) => YandexFormSubmitSheet.submit(context, formUrl),
      code,
    );
  }

  @override
  Widget build(BuildContext rootContext) {
    final colors = rootContext.colors;

    return AmbientVpnBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          toolbarHeight: 40,
          automaticallyImplyLeading: widget.onClose == null,
          leading: widget.onClose == null
              ? IconButton(
                  icon: Icon(Icons.arrow_back_rounded,
                      color: colors.textPrimary),
                  onPressed: () => rootContext.pop(),
                )
              : null,
          title: Text(
            'Аккаунт',
            style: AppTypography.heading('', color: colors.textPrimary, size: 15),
          ),
          actions: [
            BlocBuilder<AccountCubit, AccountState>(
              builder: (context, state) {
                if (state is! AccountLoaded) return const SizedBox.shrink();
                return IconButton(
                  tooltip: 'Выйти',
                  icon: Icon(Icons.logout_rounded, color: colors.textSecondary),
                  onPressed: () => _confirmLogout(rootContext),
                );
              },
            ),
            if (widget.onClose != null)
              IconButton(
                tooltip: 'Закрыть',
                icon: Icon(Icons.close_rounded, color: colors.textPrimary),
                onPressed: widget.onClose,
              ),
          ],
        ),
        body: BlocConsumer<YandexAccountCubit, YandexAccountState>(
          listener: _onYandexStateChanged,
          builder: (context, yandexState) {
            if (yandexState is YandexAccountSubmitting) {
              return const _BusyView(message: 'Отправляем запрос…');
            }
            if (yandexState is YandexAccountWaiting) {
              return const _BusyView(
                message: 'Ждём ответа сервера…',
              );
            }
            if (yandexState is YandexAccountLoaded) {
              return _YandexAccountView(
                result: yandexState.result,
                onYandex: () => _startYandexOAuth(rootContext),
                onCode: () => _startYandexCode(rootContext),
                onTelegram: () => _startLinking(rootContext),
              );
            }
            if (yandexState is YandexAccountPaymentRequired) {
              return _YandexPaymentRequiredView(
                state: yandexState,
                onYandex: () => _startYandexOAuth(rootContext),
                onCode: () => _startYandexCode(rootContext),
                onTelegram: () => _startLinking(rootContext),
              );
            }
            if (yandexState is YandexAccountError) {
              return _ErrorView(
                message: yandexState.message,
                onRetry: () => rootContext.read<YandexAccountCubit>().reset(),
              );
            }
            return _buildTelegramFlow(rootContext);
          },
        ),
      ),
    );
  }

  // [rootContext] stays mounted for the page's whole lifetime — unlike the
  // nested BlocConsumer builder contexts below, it survives the moment
  // YandexAccountCubit emits and the outer builder swaps this whole subtree
  // out for a busy/result view. Any action that touches YandexAccountCubit
  // (and thus can trigger that swap mid-flight, e.g. opening the
  // form-submit sheet) MUST use [rootContext], not the builder's `context`.
  Widget _buildTelegramFlow(BuildContext rootContext) {
    return BlocConsumer<AccountCubit, AccountState>(
      listener: _onStateChanged,
      builder: (context, state) {
        // `tgapp.k1f1.xyz` is a direct VPS connection, not real Telegram
        // infra — it can be blocked on restricted mobile data the same way
        // yandex.k1f1.xyz was. Never let that check block or dead-end the
        // whole screen: Яндекс/код must stay reachable regardless of
        // whether this finished, is still running, or failed.
        if (state is AccountLoading || state is AccountInitial) {
          return _LinkRequiredView(
            onTelegram: () => _startLinking(context),
            onYandex: () => _startYandexOAuth(rootContext),
            onCode: () => _startYandexCode(rootContext),
            telegramStatus: 'Проверяем Telegram…',
          );
        }
        if (state is AccountLinkRequired) {
          return _LinkRequiredView(
            onTelegram: () => _startLinking(context),
            onYandex: () => _startYandexOAuth(rootContext),
            onCode: () => _startYandexCode(rootContext),
          );
        }
        if (state is AccountLinking) {
          return _LinkingView(
            onResend: () => _startLinking(context),
            onCancel: () => context.read<AccountCubit>().cancelLinking(),
          );
        }
        if (state is AccountLoaded) {
          return _AccountView(
            account: state.account,
            onYandex: () => _startYandexOAuth(rootContext),
            onCode: () => _startYandexCode(rootContext),
            onTelegram: () => _startLinking(context),
          );
        }
        if (state is AccountError) {
          return _LinkRequiredView(
            onTelegram: () => context.read<AccountCubit>().load(),
            onYandex: () => _startYandexOAuth(rootContext),
            onCode: () => _startYandexCode(rootContext),
            telegramStatus: 'Telegram недоступен — попробуйте Яндекс или Wi-Fi',
            telegramStatusIsError: true,
          );
        }
        return const SizedBox.shrink();
      },
    );
  }

  Future<void> _onYandexStateChanged(
    BuildContext context,
    YandexAccountState state,
  ) async {
    if (state is! YandexAccountLoaded) return;
    final serverList = _readServerList(context);
    if (serverList == null) return;
    final subs = state.result.subscriptions
        .map(_toAccountSubscription)
        .toList();
    appLog('AccountPage', 'yandex channel loaded: ${subs.length} sub(s)');
    if (subs.isNotEmpty) {
      await serverList.importAccountSubscriptions(subs);
    }
  }

  AccountSubscription _toAccountSubscription(YandexChannelSubscription s) {
    return AccountSubscription(
      id: '${s.productType}:${s.importUrl ?? s.tariffName}',
      serviceName: s.tariffName,
      status: AccountSubscriptionStatus.active,
      expiresAt: s.expiresAt,
      importUrl: s.importUrl,
      subscriptionContentBase64: s.subscriptionContentBase64,
      tariffName: s.tariffName,
      productType: s.productType,
    );
  }

  Future<void> _startYandexOAuth(BuildContext context) async {
    final cubit = context.read<YandexAccountCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final deepLinks = sl<DeepLinkService>();

    final codeFuture = deepLinks.yandexOAuthCodeStream.first;
    appLog('AccountPage', 'yandex oauth: opening ${AppConstants.yandexOAuthAuthorizeUrl}');
    final opened =
        await openExternalWithFallback(AppConstants.yandexOAuthAuthorizeUrl);
    if (!opened) {
      appLog('AccountPage', 'yandex oauth: failed to open browser');
      messenger.showSnackBar(
        const SnackBar(content: Text('Не удалось открыть браузер')),
      );
      return;
    }

    final code = await codeFuture.timeout(
      const Duration(minutes: 5),
      onTimeout: () => '',
    );
    appLog('AccountPage', 'yandex oauth: code received=${code.isNotEmpty}');
    if (code.isEmpty) {
      if (context.mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Не получили код от Яндекса. Проверьте redirect_uri '
              'kifivpn://oauth-callback в настройках OAuth-приложения.',
            ),
          ),
        );
      }
      return;
    }
    if (!context.mounted) return;

    // This live path and the pending-code recovery in initState race for
    // the same code after a redirect; whichever runs first should claim it
    // so the exchange doesn't fire twice.
    await sl<SecureStorageService>().clearYandexPendingOAuthCode();

    await cubit.yandexAuth(
      (formUrl) => YandexFormSubmitSheet.submit(context, formUrl),
      code,
    );
  }

  Future<void> _startYandexCode(BuildContext context) async {
    final cubit = context.read<YandexAccountCubit>();
    final controller = TextEditingController();
    final key = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Код активации'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 8,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(hintText: '8-значный код'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Войти'),
          ),
        ],
      ),
    );
    if (key == null || key.isEmpty || !context.mounted) return;
    await cubit.activate(
      (formUrl) => YandexFormSubmitSheet.submit(context, formUrl),
      key,
    );
  }

  Future<void> _onStateChanged(
    BuildContext context,
    AccountState state,
  ) async {
    if (state is AccountLoaded && state.account.telegram != null) {
      // `AccountLoaded` alone isn't proof of a real Telegram link — the
      // server can return a loaded (e.g. anonymous) account for a device
      // that was auto-registered but never actually linked. Only a
      // populated `telegram` field means a person actually went through
      // the Telegram bot flow.
      unawaited(sl<SecureStorageService>().writeTelegramConfirmed(true));
    }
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
    final messenger = ScaffoldMessenger.of(context);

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

class _LinkRequiredView extends StatefulWidget {
  final VoidCallback onTelegram;
  final VoidCallback onYandex;
  final VoidCallback onCode;

  /// Non-blocking status line for the Telegram-channel check running in the
  /// background (checking / unreachable) — the Яндекс/код buttons must stay
  /// usable regardless, since `tgapp.k1f1.xyz` is a direct VPS connection
  /// that can be blocked on restricted mobile data the same way
  /// `yandex.k1f1.xyz` was.
  final String? telegramStatus;
  final bool telegramStatusIsError;

  const _LinkRequiredView({
    required this.onTelegram,
    required this.onYandex,
    required this.onCode,
    this.telegramStatus,
    this.telegramStatusIsError = false,
  });

  @override
  State<_LinkRequiredView> createState() => _LinkRequiredViewState();
}

class _LinkRequiredViewState extends State<_LinkRequiredView> {
  // Persisted fallback ("has this device ever received data this way"),
  // loaded once. Combined at build time with the *live* cubit state so a
  // just-completed link lights up immediately in this session instead of
  // waiting for a fresh widget mount to re-read storage — a stale-until-
  // remount read was exactly what made the indicators feel unresponsive.
  bool _yandexConfirmedPersisted = false;
  bool _telegramConfirmedPersisted = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _loadLinkHints();
  }

  Future<void> _loadLinkHints() async {
    final storage = sl<SecureStorageService>();
    final yandexConfirmed = await storage.readYandexConfirmed();
    final telegramConfirmed = await storage.readTelegramConfirmed();
    if (!mounted) return;
    setState(() {
      _yandexConfirmedPersisted = yandexConfirmed;
      _telegramConfirmedPersisted = telegramConfirmed;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final yandexState = context.watch<YandexAccountCubit>().state;
    final accountState = context.watch<AccountCubit>().state;
    final yandexLive = yandexState is YandexAccountLoaded ||
        yandexState is YandexAccountPaymentRequired;
    final telegramLive =
        accountState is AccountLoaded && accountState.account.telegram != null;
    final yandexLinked = _loaded && (_yandexConfirmedPersisted || yandexLive);
    final telegramLinked =
        _loaded && (_telegramConfirmedPersisted || telegramLive);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [AppColors.primary, AppColors.primaryLight],
                ),
              ),
              child: const Icon(Icons.shield_rounded,
                  size: 34, color: Colors.white),
            ),
            const SizedBox(height: 22),
            Text(
              'Вход в аккаунт',
              textAlign: TextAlign.center,
              style: AppTypography.heading('',
                  color: colors.textPrimary, size: 20),
            ),
            const SizedBox(height: 8),
            Text(
              'Выберите способ входа — подписки появятся здесь автоматически',
              textAlign: TextAlign.center,
              style: AppTypography.mono('',
                  color: colors.textSecondary, size: 12),
            ),
            const SizedBox(height: 28),
            _AuthMethodButton(
              icon: Icons.account_circle_rounded,
              label: 'Войти через Яндекс',
              filled: true,
              linked: yandexLinked,
              onTap: widget.onYandex,
            ),
            const SizedBox(height: 12),
            _AuthMethodButton(
              icon: Icons.telegram_rounded,
              label: 'Войти через Telegram',
              filled: false,
              linked: telegramLinked,
              onTap: widget.onTelegram,
            ),
            const SizedBox(height: 12),
            _AuthMethodButton(
              icon: Icons.pin_rounded,
              label: 'Войти по коду',
              filled: false,
              linked: yandexLinked,
              trailingHint: 'необязательно',
              onTap: widget.onCode,
            ),
            if (widget.telegramStatus != null) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.telegramStatusIsError)
                    Icon(Icons.wifi_off_rounded,
                        size: 13, color: colors.textSecondary)
                  else
                    SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.5,
                        color: colors.textSecondary,
                      ),
                    ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      widget.telegramStatus!,
                      textAlign: TextAlign.center,
                      style: AppTypography.mono('',
                          color: colors.textSecondary, size: 10),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A big, tappable auth-method row: filled (primary, gradient) or outlined
/// (secondary), with a small filled dot once this method has been used
/// successfully on this device before.
class _AuthMethodButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool filled;
  final bool linked;
  final VoidCallback onTap;

  /// Small secondary label shown next to the chevron when not yet linked
  /// (e.g. "необязательно") — this method is equally valid, just not
  /// mandatory like the others.
  final String? trailingHint;

  const _AuthMethodButton({
    required this.icon,
    required this.label,
    required this.filled,
    required this.linked,
    required this.onTap,
    this.trailingHint,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fg = filled ? Colors.white : colors.textPrimary;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        child: Ink(
          height: 56,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            gradient: filled
                ? const LinearGradient(
                    colors: [AppColors.primary, AppColors.primaryLight],
                  )
                : null,
            color: filled ? null : colors.card,
            border: filled ? null : Border.all(color: colors.border),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              children: [
                Icon(icon, size: 22, color: fg),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: AppTypography.heading('', color: fg, size: 15),
                  ),
                ),
                if (trailingHint != null && !linked) ...[
                  Text(
                    trailingHint!,
                    style: AppTypography.label(
                      '',
                      color: fg.withValues(alpha: 0.5),
                      size: 8,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Icon(
                  linked
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 22,
                  color: linked
                      ? (filled ? Colors.white : AppColors.connected)
                      : fg.withValues(alpha: 0.4),
                ),
              ],
            ),
          ),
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
  final VoidCallback onYandex;
  final VoidCallback onCode;
  final VoidCallback onTelegram;

  const _AccountView({
    required this.account,
    required this.onYandex,
    required this.onCode,
    required this.onTelegram,
  });

  @override
  Widget build(BuildContext context) {
    final subs = account.subscriptions;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _LinkedMethodsStrip(
          onYandex: onYandex,
          onCode: onCode,
          // Always wired, even for the identity already behind this exact
          // view — re-verifying/re-linking must stay possible (a stale
          // local "already linked" state shouldn't be a dead end).
          onTelegram: onTelegram,
        ),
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

/// Subscriptions view for a device authenticated via the anonymous Yandex
/// channel (OAuth or activation code) — no Telegram identity to display.
class _YandexAccountView extends StatelessWidget {
  final YandexChannelResult result;
  final VoidCallback onYandex;
  final VoidCallback onCode;
  final VoidCallback onTelegram;

  const _YandexAccountView({
    required this.result,
    required this.onYandex,
    required this.onCode,
    required this.onTelegram,
  });

  @override
  Widget build(BuildContext context) {
    final subs = result.subscriptions;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _LinkedMethodsStrip(
          // Always wired, even for the identity already behind this exact
          // view — re-verifying/re-linking must stay possible (a stale
          // local "already linked" state shouldn't be a dead end).
          onYandex: onYandex,
          onCode: onCode,
          onTelegram: onTelegram,
        ),
        const SizedBox(height: 16),
        if (result.accountKey != null) _AccountKeyCard(key0: result.accountKey!),
        if (result.accountKey != null) const SizedBox(height: 16),
        if (subs.isEmpty)
          _NoSubscriptions(
            onBuy: () => context.push(RouteConstants.accountStore),
          )
        else ...[
          Text(
            'Подписки',
            style: AppTypography.heading('',
                color: context.colors.textPrimary, size: 15),
          ),
          const SizedBox(height: 8),
          for (final sub in subs)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _SubscriptionCard(
                sub: AccountSubscription(
                  id: '${sub.productType}:${sub.importUrl ?? sub.tariffName}',
                  serviceName: sub.tariffName,
                  status: AccountSubscriptionStatus.active,
                  expiresAt: sub.expiresAt,
                  importUrl: sub.importUrl,
                  subscriptionContentBase64: sub.subscriptionContentBase64,
                  tariffName: sub.tariffName,
                  productType: sub.productType,
                ),
              ),
            ),
        ],
      ],
    );
  }
}

/// `status=payment_required` — same account/key, just nothing active yet.
class _YandexPaymentRequiredView extends StatelessWidget {
  final YandexAccountPaymentRequired state;
  final VoidCallback onYandex;
  final VoidCallback onCode;
  final VoidCallback onTelegram;

  const _YandexPaymentRequiredView({
    required this.state,
    required this.onYandex,
    required this.onCode,
    required this.onTelegram,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _LinkedMethodsStrip(
          onYandex: onYandex,
          onCode: onCode,
          onTelegram: onTelegram,
        ),
        const SizedBox(height: 16),
        if (state.accountKey != null) _AccountKeyCard(key0: state.accountKey!),
        if (state.accountKey != null) const SizedBox(height: 16),
        _NoSubscriptions(
          onBuy: () => context.push(RouteConstants.accountStore),
        ),
      ],
    );
  }
}

class _AccountKeyCard extends StatelessWidget {
  final String key0;

  const _AccountKeyCard({required this.key0});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Код для входа на других устройствах',
                  style: AppTypography.mono('',
                      color: colors.textSecondary, size: 11),
                ),
                const SizedBox(height: 6),
                Text(
                  key0,
                  style: AppTypography.heading('',
                      color: colors.textPrimary, size: 20),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Скопировать',
            icon: Icon(Icons.copy_rounded, color: AppColors.primary),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: key0));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Код скопирован')),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Small strip confirming the sign-in methods are all tied to this device:
/// Yandex and Код share one identity (either logs into the same anonymous
/// Yandex-channel account), Telegram is the separate tgapp identity.
/// Full menu for tying all sign-in methods to this device: each row shows
/// whether that method is already linked, and a "Привязать" button when
/// it isn't. Passing null for a method's callback hides its button (used
/// for whichever identity the current screen is already showing).
///
/// Note: Yandex and Telegram are two independent backends (the anonymous
/// yandex.k1f1.xyz channel vs. the tgapp.k1f1.xyz device-link system) —
/// there is no server-side merge between them yet. Binding both just means
/// both channels' subscriptions get imported into this device's server
/// list; it does not combine them into one server-side account.
class _LinkedMethodsStrip extends StatefulWidget {
  final VoidCallback? onYandex;
  final VoidCallback? onCode;
  final VoidCallback? onTelegram;

  const _LinkedMethodsStrip({
    required this.onYandex,
    required this.onCode,
    required this.onTelegram,
  });

  @override
  State<_LinkedMethodsStrip> createState() => _LinkedMethodsStripState();
}

class _LinkedMethodsStripState extends State<_LinkedMethodsStrip> {
  // See _LinkRequiredViewState for why this is combined with live cubit
  // state at build time rather than being the sole source of truth: this
  // widget's State survives sibling rebuilds of its parent (e.g. binding
  // Telegram from inside the Yandex cabinet view), so a one-time storage
  // read taken before that happened would otherwise never light up.
  bool _yandexConfirmedPersisted = false;
  bool _telegramConfirmedPersisted = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final storage = sl<SecureStorageService>();
    final yandexConfirmed = await storage.readYandexConfirmed();
    final telegramConfirmed = await storage.readTelegramConfirmed();
    if (!mounted) return;
    setState(() {
      _yandexConfirmedPersisted = yandexConfirmed;
      _telegramConfirmedPersisted = telegramConfirmed;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final yandexState = context.watch<YandexAccountCubit>().state;
    final accountState = context.watch<AccountCubit>().state;
    final yandexLive = yandexState is YandexAccountLoaded ||
        yandexState is YandexAccountPaymentRequired;
    final telegramLive =
        accountState is AccountLoaded && accountState.account.telegram != null;
    final yandexLinked = _loaded && (_yandexConfirmedPersisted || yandexLive);
    final telegramLinked =
        _loaded && (_telegramConfirmedPersisted || telegramLive);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 8),
          child: Row(
            children: [
              Icon(Icons.link_rounded, size: 13, color: colors.textSecondary),
              const SizedBox(width: 6),
              Text(
                'Способы входа',
                style: AppTypography.mono('',
                    color: colors.textSecondary, size: 11),
              ),
            ],
          ),
        ),
        _AuthMethodButton(
          icon: Icons.account_circle_rounded,
          label: 'Яндекс',
          filled: false,
          linked: yandexLinked,
          onTap: widget.onYandex ?? () {},
        ),
        const SizedBox(height: 10),
        _AuthMethodButton(
          icon: Icons.telegram_rounded,
          label: 'Telegram',
          filled: false,
          linked: telegramLinked,
          onTap: widget.onTelegram ?? () {},
        ),
        const SizedBox(height: 10),
        _AuthMethodButton(
          icon: Icons.pin_rounded,
          label: 'Код активации',
          filled: false,
          linked: yandexLinked,
          onTap: widget.onCode ?? () {},
        ),
      ],
    );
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
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primary.withValues(alpha: 0.12),
            ),
            child: Icon(Icons.shopping_bag_rounded,
                size: 30, color: AppColors.primary),
          ),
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
    final accent = switch (sub.status) {
      AccountSubscriptionStatus.active => AppColors.connected,
      AccountSubscriptionStatus.limited => AppColors.connecting,
      AccountSubscriptionStatus.expired ||
      AccountSubscriptionStatus.disabled =>
        AppColors.disconnected,
      AccountSubscriptionStatus.unknown => colors.border,
    };
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        decoration: BoxDecoration(
          color: colors.card,
          border: Border.all(color: colors.border),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 4, color: accent),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              sub.serviceName.isEmpty
                                  ? 'Подписка'
                                  : sub.serviceName,
                              style: AppTypography.heading('',
                                  color: colors.textPrimary, size: 15),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          _StatusChip(status: sub.status),
                        ],
                      ),
                      if (sub.tariffName != null &&
                          sub.tariffName!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          sub.tariffName!,
                          style: AppTypography.mono('',
                              color: colors.textSecondary, size: 11),
                        ),
                      ],
                      const SizedBox(height: 12),
                      _InfoRow(
                        icon: Icons.schedule_rounded,
                        label: 'Действует до',
                        value: sub.isUnlimitedTime
                            ? '∞'
                            : _formatDate(sub.expiresAt!),
                      ),
                      const SizedBox(height: 6),
                      _TrafficRow(sub: sub),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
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
