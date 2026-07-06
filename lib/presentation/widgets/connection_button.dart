import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';

class ConnectionButton extends StatefulWidget {
  final VpnConnectionStatus status;
  final VoidCallback onTap;

  const ConnectionButton({
    super.key,
    required this.status,
    required this.onTap,
  });

  @override
  State<ConnectionButton> createState() => _ConnectionButtonState();
}

class _ConnectionButtonState extends State<ConnectionButton>
    with TickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final AnimationController _orbitController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    );
    _orbitController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    );
    _updateAnimation();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!TickerMode.valuesOf(context).enabled) {
      _pulseController.stop();
      _orbitController.stop();
    } else {
      _updateAnimation();
    }
  }

  @override
  void didUpdateWidget(ConnectionButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isActiveStatus(oldWidget.status) != _isActiveStatus(widget.status)) {
      _updateAnimation();
    }
  }

  bool _isActiveStatus(VpnConnectionStatus status) =>
      status == VpnConnectionStatus.connecting ||
      status == VpnConnectionStatus.disconnecting ||
      status == VpnConnectionStatus.connected;

  void _updateAnimation() {
    final active = _isActiveStatus(widget.status);

    if (active) {
      if (!_pulseController.isAnimating) {
        _pulseController.repeat();
      }
      if (!_orbitController.isAnimating) {
        _orbitController.repeat();
      }
    } else {
      _pulseController.stop();
      _pulseController.reset();
      _orbitController.stop();
      _orbitController.reset();
    }
  }

  double get _pulseScale {
    if (!_isActiveStatus(widget.status)) return 1.0;
    return 1.0 +
        0.07 * (1 + math.sin(_pulseController.value * 2 * math.pi));
  }

  Color get _buttonColor => switch (widget.status) {
        VpnConnectionStatus.connected => AppColors.connected,
        VpnConnectionStatus.connecting ||
        VpnConnectionStatus.disconnecting =>
          AppColors.connecting,
        _ => AppColors.primary,
      };

  Color get _ringColor => switch (widget.status) {
        VpnConnectionStatus.connected => AppColors.accent,
        _ => AppColors.primary,
      };

  bool get _isBusy =>
      widget.status == VpnConnectionStatus.connecting ||
      widget.status == VpnConnectionStatus.disconnecting;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge([_pulseController, _orbitController]),
        builder: (context, child) {
          return Transform.scale(
            scale: _pulseScale,
            child: SizedBox(
              width: 220,
              height: 220,
              child: GestureDetector(
                onTap: _isBusy ? null : widget.onTap,
                child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    if (widget.status == VpnConnectionStatus.connected)
                      Container(
                        width: 200,
                        height: 200,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: _buttonColor.withValues(alpha: 0.35),
                              blurRadius: 48,
                              spreadRadius: 12,
                            ),
                            BoxShadow(
                              color: AppColors.accent.withValues(alpha: 0.2),
                              blurRadius: 64,
                              spreadRadius: 4,
                            ),
                          ],
                        ),
                      ),
                    CustomPaint(
                      size: const Size(190, 190),
                      painter: _OrbitRingPainter(
                        progress: _orbitController.value,
                        color: _ringColor.withValues(
                          alpha: widget.status == VpnConnectionStatus.connected
                              ? 0.7
                              : 0.35,
                        ),
                        active: widget.status !=
                                VpnConnectionStatus.disconnected &&
                            widget.status != VpnConnectionStatus.error,
                      ),
                    ),
                    Container(
                      width: 156,
                      height: 156,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _ringColor.withValues(alpha: 0.25),
                          width: 1.5,
                        ),
                      ),
                    ),
                    Container(
                      width: 124,
                      height: 124,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            _buttonColor,
                            _buttonColor.withValues(alpha: 0.65),
                            _buttonColor.withValues(alpha: 0.45),
                          ],
                          stops: const [0.2, 0.7, 1.0],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: _buttonColor.withValues(alpha: 0.45),
                            blurRadius: 24,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Icon(
                        _isBusy
                            ? Icons.hourglass_top_rounded
                            : Icons.power_settings_new_rounded,
                        color: Colors.white,
                        size: 48,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _orbitController.dispose();
    super.dispose();
  }
}

class _OrbitRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final bool active;

  const _OrbitRingPainter({
    required this.progress,
    required this.color,
    required this.active,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (!active) return;

    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 4;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;

    const segments = 3;
    const sweep = math.pi / 5;
    for (var i = 0; i < segments; i++) {
      final start = (progress * 2 * math.pi) + (i * 2 * math.pi / segments);
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        sweep,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _OrbitRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.active != active;
}
