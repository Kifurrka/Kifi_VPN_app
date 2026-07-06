import 'package:flutter/material.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';

class SplashOverlay extends StatefulWidget {
  final Widget child;
  final Duration duration;

  const SplashOverlay({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 1800),
  });

  @override
  State<SplashOverlay> createState() => _SplashOverlayState();
}

class _SplashOverlayState extends State<SplashOverlay>
    with SingleTickerProviderStateMixin {
  bool _visible = true;
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _scale = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
    );

    Future<void>.delayed(widget.duration, () async {
      if (!mounted) return;
      await _controller.forward();
      if (mounted) setState(() => _visible = false);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (_visible)
          FadeTransition(
            opacity: ReverseAnimation(_fade),
            child: Material(
              color: context.colors.background,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          AppColors.primary.withValues(alpha: 0.12),
                          context.colors.background,
                          AppColors.accent.withValues(alpha: 0.08),
                        ],
                      ),
                    ),
                  ),
                  Center(
                    child: ScaleTransition(
                      scale: _scale,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 108,
                            height: 108,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(28),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.primary.withValues(alpha: 0.35),
                                  blurRadius: 32,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(28),
                              child: Image.asset(
                                'assets/images/app_icon.png',
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            'KIFI VPN',
                            style: AppTypography.display(
                              '',
                              color: context.textPrimaryColor,
                              size: 30,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'VLESS · REALITY · SING-BOX',
                            style: AppTypography.label(
                              '',
                              color: AppColors.accent,
                              size: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
