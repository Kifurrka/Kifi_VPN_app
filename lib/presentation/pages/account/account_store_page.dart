import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/domain/entities/account.dart';
import 'package:vless_vpn_app/domain/entities/yandex_channel.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/yandex_account/yandex_account_cubit.dart';
import 'package:vless_vpn_app/presentation/widgets/ambient/ambient_background.dart';
import 'package:vless_vpn_app/presentation/widgets/yandex_form_submit_sheet.dart';

/// A purchasable tariff. [id] is the stable key a real payment backend
/// would key off of — kept even in stub data so wiring a real checkout
/// later is a matter of swapping [AccountStorePage._tariffs] and
/// [AccountStorePage._checkout], not restructuring the screen.
class _Tariff {
  final String id;
  final String name;
  final String priceLabel;
  final int priceRub;
  final String note;
  final bool popular;

  const _Tariff({
    required this.id,
    required this.name,
    required this.priceLabel,
    required this.priceRub,
    required this.note,
    this.popular = false,
  });
}

/// Store screen: tariff selection + a checkout stub. Real tariffs and a
/// payment gateway (YooKassa or similar) land later — the endpoint that
/// creates/confirms a purchase is isolated in [_checkout] so this UI does
/// not need to change when that's wired up.
class AccountStorePage extends StatefulWidget {
  /// When set (embedded in the header's morph-expand panel), collapses the
  /// panel instead of popping a route, and replaces the back arrow with a
  /// close (X) action in the same app-bar row.
  final VoidCallback? onClose;

  const AccountStorePage({super.key, this.onClose});

  @override
  State<AccountStorePage> createState() => _AccountStorePageState();
}

class _AccountStorePageState extends State<AccountStorePage> {
  static const _tariffs = [
    _Tariff(
      id: 'month_1',
      name: 'Месяц',
      priceLabel: '199 ₽',
      priceRub: 199,
      note: '30 дней · безлимитный трафик',
    ),
    _Tariff(
      id: 'month_3',
      name: '3 месяца',
      priceLabel: '499 ₽',
      priceRub: 499,
      note: '90 дней · безлимитный трафик',
      popular: true,
    ),
    _Tariff(
      id: 'year_1',
      name: 'Год',
      priceLabel: '1 590 ₽',
      priceRub: 1590,
      note: '365 дней · безлимитный трафик',
    ),
  ];

  String _selectedId = 'month_3';

  _Tariff get _selected =>
      _tariffs.firstWhere((t) => t.id == _selectedId, orElse: () => _tariffs.first);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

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
                  onPressed: () => context.pop(),
                )
              : null,
          title: Text(
            'Магазин',
            style: AppTypography.heading('', color: colors.textPrimary, size: 15),
          ),
          actions: [
            if (widget.onClose != null)
              IconButton(
                tooltip: 'Закрыть',
                icon: Icon(Icons.close_rounded, color: colors.textPrimary),
                onPressed: widget.onClose,
              ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                children: [
                  _FeatureStrip(colors: colors),
                  const SizedBox(height: 20),
                  Text(
                    'Выберите тариф',
                    style: AppTypography.heading('',
                        color: colors.textPrimary, size: 15),
                  ),
                  const SizedBox(height: 10),
                  for (final t in _tariffs)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _TariffCard(
                        tariff: t,
                        selected: t.id == _selectedId,
                        onTap: () => setState(() => _selectedId = t.id),
                      ),
                    ),
                  const SizedBox(height: 4),
                  _PromoCodeButton(onRedeem: () => _redeemPromo(context)),
                ],
              ),
            ),
            _CheckoutBar(tariff: _selected, onCheckout: () => _checkout(_selected)),
          ],
        ),
      ),
    );
  }

  /// Stub checkout — replace with a real payment-gateway call (create
  /// order → open checkout URL/SDK → poll or webhook confirmation) once
  /// the server exposes that endpoint.
  Future<void> _checkout(_Tariff tariff) async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Оплата скоро будет доступна')),
    );
  }

  Future<void> _redeemPromo(BuildContext context) async {
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Промокод'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(hintText: 'Введите промокод'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Применить'),
          ),
        ],
      ),
    );
    if (code == null || code.isEmpty || !context.mounted) return;

    final cubit = context.read<YandexAccountCubit>();
    final messenger = ScaffoldMessenger.of(context);

    // The form-submit sheet only covers the "sending the form" step; the
    // disk-poll that follows (up to a few minutes) has nothing showing on
    // this screen otherwise, so bridge it with a simple busy dialog.
    unawaited(showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _PromoWaitingDialog(),
    ));

    await cubit.promo(
      (formUrl) => YandexFormSubmitSheet.submit(context, formUrl),
      code,
    );

    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop();

    final state = cubit.state;
    if (state is YandexAccountLoaded) {
      final serverList = _readServerList(context);
      if (serverList != null) {
        final subs =
            state.result.subscriptions.map(_toAccountSubscription).toList();
        if (subs.isNotEmpty) await serverList.importAccountSubscriptions(subs);
      }
      if (!context.mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Промокод активирован!')),
      );
      widget.onClose?.call();
    } else if (state is YandexAccountPaymentRequired) {
      messenger.showSnackBar(SnackBar(content: Text(state.message)));
    } else if (state is YandexAccountError) {
      messenger.showSnackBar(SnackBar(content: Text(state.message)));
    }
  }

  ServerListCubit? _readServerList(BuildContext context) {
    try {
      return context.read<ServerListCubit>();
    } catch (_) {
      return null;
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
}

class _PromoWaitingDialog extends StatelessWidget {
  const _PromoWaitingDialog();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AlertDialog(
      content: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              'Проверяем промокод…',
              style: AppTypography.mono('', color: colors.textPrimary, size: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _PromoCodeButton extends StatelessWidget {
  final VoidCallback onRedeem;

  const _PromoCodeButton({required this.onRedeem});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return OutlinedButton.icon(
      onPressed: onRedeem,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        side: BorderSide(color: colors.border),
      ),
      icon: Icon(Icons.confirmation_number_outlined, color: AppColors.accent),
      label: Text(
        'У меня есть промокод',
        style: AppTypography.heading('', color: colors.textPrimary, size: 14),
      ),
    );
  }
}

class _FeatureStrip extends StatelessWidget {
  final AppThemeColors colors;

  const _FeatureStrip({required this.colors});

  static const _features = [
    (icon: Icons.bolt_rounded, label: 'Высокая\nскорость'),
    (icon: Icons.shield_rounded, label: 'Без\nлогов'),
    (icon: Icons.devices_rounded, label: 'Все\nустройства'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, AppColors.primaryDark],
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (final f in _features)
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(f.icon, color: Colors.white, size: 22),
                const SizedBox(height: 6),
                Text(
                  f.label,
                  textAlign: TextAlign.center,
                  style: AppTypography.label('', color: Colors.white70, size: 9),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _TariffCard extends StatelessWidget {
  final _Tariff tariff;
  final bool selected;
  final VoidCallback onTap;

  const _TariffCard({
    required this.tariff,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primary.withValues(alpha: 0.08)
                : colors.card,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(
              color: selected ? AppColors.primary : colors.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                color: selected ? AppColors.primary : colors.textSecondary,
                size: 22,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          tariff.name,
                          style: AppTypography.heading('',
                              color: colors.textPrimary, size: 15),
                        ),
                        if (tariff.popular) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.accent.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'ПОПУЛЯРНЫЙ',
                              style: AppTypography.label(
                                  '', color: AppColors.accent, size: 8),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tariff.note,
                      style: AppTypography.mono('',
                          color: colors.textSecondary, size: 11),
                    ),
                  ],
                ),
              ),
              Text(
                tariff.priceLabel,
                style: AppTypography.heading('',
                    color: colors.textPrimary, size: 16),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckoutBar extends StatelessWidget {
  final _Tariff tariff;
  final VoidCallback onCheckout;

  const _CheckoutBar({required this.tariff, required this.onCheckout});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        14,
        16,
        14 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: BoxDecoration(
        color: colors.card,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Итого',
                  style: AppTypography.mono('',
                      color: colors.textSecondary, size: 11),
                ),
                Text(
                  tariff.priceLabel,
                  style: AppTypography.heading('',
                      color: colors.textPrimary, size: 18),
                ),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: onCheckout,
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
            ),
            child: const Text('Оплатить'),
          ),
        ],
      ),
    );
  }
}
