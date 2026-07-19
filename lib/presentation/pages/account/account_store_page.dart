import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/presentation/widgets/ambient/ambient_background.dart';

/// Placeholder store screen. Real tariffs and YooKassa checkout land later;
/// for now it lists stub tariffs so the navigation and layout are in place.
class AccountStorePage extends StatelessWidget {
  const AccountStorePage({super.key});

  static const _stubTariffs = [
    (name: 'Месяц', price: '199 ₽', note: '30 дней, безлимит'),
    (name: '3 месяца', price: '499 ₽', note: '90 дней, безлимит'),
    (name: 'Год', price: '1 590 ₽', note: '365 дней, безлимит'),
  ];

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
            'Купить подписку',
            style: AppTypography.heading('', color: colors.textPrimary, size: 16),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final t in _stubTariffs)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _TariffCard(
                  name: t.name,
                  price: t.price,
                  note: t.note,
                  onTap: () => _showComingSoon(context),
                ),
              ),
            const SizedBox(height: 8),
            Text(
              'Оплата скоро появится.',
              textAlign: TextAlign.center,
              style: AppTypography.mono('', color: colors.textSecondary, size: 11),
            ),
          ],
        ),
      ),
    );
  }

  void _showComingSoon(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Оплата скоро будет доступна')),
    );
  }
}

class _TariffCard extends StatelessWidget {
  final String name;
  final String price;
  final String note;
  final VoidCallback onTap;

  const _TariffCard({
    required this.name,
    required this.price,
    required this.note,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.card,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: AppTypography.heading('',
                          color: colors.textPrimary, size: 15),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      note,
                      style: AppTypography.mono('',
                          color: colors.textSecondary, size: 11),
                    ),
                  ],
                ),
              ),
              Text(
                price,
                style: AppTypography.heading('',
                    color: AppColors.primary, size: 16),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
