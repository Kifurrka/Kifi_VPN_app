import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';

/// Fluid Ambient palette: breathing light blobs tinted by VPN status.
List<Color> ambientPaletteFor(VpnConnectionStatus status) {
  switch (status) {
    case VpnConnectionStatus.connected:
      return const [
        Color(0xFF14B8A6), // living teal
        Color(0xFF22C55E), // warm green
        Color(0xFF8B5CF6), // violet
      ];
    case VpnConnectionStatus.connecting:
    case VpnConnectionStatus.disconnecting:
      return const [
        Color(0xFFFFB347), // warm amber
        Color(0xFF6366F1),
        Color(0xFF8B5CF6),
      ];
    case VpnConnectionStatus.error:
      return const [
        Color(0xFFFF6B6B),
        Color(0xFF6366F1),
        Color(0xFF1D2A55),
      ];
    default:
      return const [
        Color(0xFF3B82F6), // calm blue
        Color(0xFF6366F1), // indigo
        Color(0xFF8B5CF6), // violet
      ];
  }
}

/// Lets the screen launch a soft light wave from a tap point.
class AmbientRippleController extends ChangeNotifier {
  Offset? _origin;
  Color? _color;
  double _strength = 1.0;

  Offset? get origin => _origin;
  Color? get color => _color;
  double get strength => _strength;

  /// [globalPosition] in global coordinates; [color] tints the wavefront.
  /// [strength] scales the wave intensity (1.0 = full connect wave).
  void ripple(Offset globalPosition, {Color? color, double strength = 1.0}) {
    _origin = globalPosition;
    _color = color;
    _strength = strength;
    notifyListeners();
  }

  /// Nearest ripple controller provided by an [AmbientBackground] above.
  static AmbientRippleController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_AmbientScope>()
      ?.controller;
}

class _AmbientScope extends InheritedWidget {
  final AmbientRippleController controller;

  const _AmbientScope({required this.controller, required super.child});

  @override
  bool updateShouldNotify(_AmbientScope oldWidget) =>
      oldWidget.controller != controller;
}

/// Wrap any button to emit a weak ambient light wave on press.
class AmbientTapWave extends StatelessWidget {
  final Widget child;
  final double strength;

  const AmbientTapWave({
    super.key,
    required this.child,
    this.strength = 0.35,
  });

  @override
  Widget build(BuildContext context) {
    final controller = AmbientRippleController.maybeOf(context);
    if (controller == null) return child;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) =>
          controller.ripple(event.position, strength: strength),
      child: child,
    );
  }
}

/// [AmbientBackground] that follows the live VPN status when a
/// [VpnConnectionBloc] is available above it, and stays calm otherwise.
class AmbientVpnBackground extends StatelessWidget {
  final Widget child;
  final AmbientRippleController? rippleController;

  const AmbientVpnBackground({
    super.key,
    required this.child,
    this.rippleController,
  });

  @override
  Widget build(BuildContext context) {
    VpnConnectionBloc? bloc;
    try {
      bloc = context.read<VpnConnectionBloc>();
    } catch (_) {
      // Pages outside the shell have no VPN bloc — stay on the calm palette.
      bloc = null;
    }
    if (bloc == null) {
      return AmbientBackground(
        status: VpnConnectionStatus.disconnected,
        rippleController: rippleController,
        child: child,
      );
    }
    return BlocSelector<VpnConnectionBloc, VpnConnectionState,
        VpnConnectionStatus>(
      selector: (state) => state.vpnStatus.status,
      builder: (context, status) => AmbientBackground(
        status: status,
        rippleController: rippleController,
        child: child,
      ),
    );
  }
}

/// Deep night-sky background with slowly drifting, breathing light blobs.
/// The palette cross-fades with VPN status; taps can send a light wave
/// across the screen via [rippleController].
class AmbientBackground extends StatefulWidget {
  final Widget child;
  final VpnConnectionStatus status;
  final AmbientRippleController? rippleController;

  const AmbientBackground({
    super.key,
    required this.child,
    required this.status,
    this.rippleController,
  });

  @override
  State<AmbientBackground> createState() => _AmbientBackgroundState();
}

class _Ripple {
  final Offset origin;
  final Color color;
  final Duration startedAt;
  final double strength;

  const _Ripple({
    required this.origin,
    required this.color,
    required this.startedAt,
    required this.strength,
  });
}

class _AmbientBackgroundState extends State<AmbientBackground>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const _rippleDuration = Duration(milliseconds: 2100);
  // The blobs breathe over 14–36 s, so 30 fps is visually identical to the
  // display's 120 Hz while cutting the full-screen repaint cost ~4×.
  static const _frameInterval = Duration(milliseconds: 33);
  static const _breathPeriodMs = 14000;
  static const _driftPeriodMs = 36000;

  final Stopwatch _clock = Stopwatch();
  Timer? _frameTimer;
  final ValueNotifier<int> _frameTick = ValueNotifier<int>(0);
  late final AnimationController _shift;
  AmbientRippleController? _ownController;
  late List<Color> _fromPalette;
  late List<Color> _toPalette;
  final List<_Ripple> _ripples = [];
  final GlobalKey _paintKey = GlobalKey();

  AmbientRippleController get _effectiveController =>
      widget.rippleController ?? (_ownController ??= AmbientRippleController());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _clock.start();
    _frameTimer = Timer.periodic(_frameInterval, (_) => _frameTick.value++);
    _shift = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
      value: 1,
    );
    _fromPalette = ambientPaletteFor(widget.status);
    _toPalette = _fromPalette;
    _effectiveController.addListener(_onRipple);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Stop repainting entirely while backgrounded — no wasted CPU.
    if (state == AppLifecycleState.resumed) {
      if (!_clock.isRunning) _clock.start();
      _frameTimer ??= Timer.periodic(_frameInterval, (_) => _frameTick.value++);
    } else {
      _frameTimer?.cancel();
      _frameTimer = null;
      _clock.stop();
    }
  }

  @override
  void didUpdateWidget(covariant AmbientBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rippleController != widget.rippleController) {
      (oldWidget.rippleController ?? _ownController)
          ?.removeListener(_onRipple);
      _effectiveController.addListener(_onRipple);
    }
    if (oldWidget.status != widget.status) {
      _fromPalette = _currentPalette();
      _toPalette = ambientPaletteFor(widget.status);
      _shift.forward(from: 0);
    }
  }

  List<Color> _currentPalette() {
    final t = Curves.easeInOut.transform(_shift.value);
    return [
      for (var i = 0; i < _toPalette.length; i++)
        Color.lerp(_fromPalette[i], _toPalette[i], t)!,
    ];
  }

  void _onRipple() {
    final controller = _effectiveController;
    final origin = controller.origin;
    if (origin == null) return;

    final box = _paintKey.currentContext?.findRenderObject() as RenderBox?;
    final local = box?.globalToLocal(origin) ?? origin;
    setState(() {
      _ripples.add(_Ripple(
        origin: local,
        color: controller.color ?? _currentPalette().first,
        startedAt: _clock.elapsed,
        strength: controller.strength,
      ));
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _frameTimer?.cancel();
    _frameTick.dispose();
    (widget.rippleController ?? _ownController)?.removeListener(_onRipple);
    _ownController?.dispose();
    _shift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return _AmbientScope(
      controller: _effectiveController,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: AnimatedBuilder(
              animation: Listenable.merge([_frameTick, _shift]),
              builder: (context, _) {
                final now = _clock.elapsed;
                final elapsedMs = now.inMilliseconds;
                final breathValue = (elapsedMs % _breathPeriodMs) /
                    _breathPeriodMs;
                final driftValue = (elapsedMs % _driftPeriodMs) /
                    _driftPeriodMs;
                _ripples.removeWhere(
                  (r) => now - r.startedAt > _rippleDuration,
                );
                return CustomPaint(
                  key: _paintKey,
                  painter: _AmbientPainter(
                    breath: breathValue,
                    drift: driftValue,
                    palette: _currentPalette(),
                    isDark: isDark,
                    ripples: [
                      for (final r in _ripples)
                        (
                          origin: r.origin,
                          color: r.color,
                          strength: r.strength,
                          progress: ((now - r.startedAt).inMilliseconds /
                                  _rippleDuration.inMilliseconds)
                              .clamp(0.0, 1.0),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

class _AmbientPainter extends CustomPainter {
  final double breath;
  final double drift;
  final List<Color> palette;
  final bool isDark;
  final List<({Offset origin, Color color, double strength, double progress})>
      ripples;

  const _AmbientPainter({
    required this.breath,
    required this.drift,
    required this.palette,
    required this.isDark,
    required this.ripples,
  });

  static const _nightSky = Color(0xFF0A0E1C);
  static const _daySky = Color(0xFFF2F4FB);

  /// Slow ambient hue drift so the sky shimmers on its own.
  Color _drifted(Color color, int index, {double extraHue = 0}) {
    final angle =
        math.sin(2 * math.pi * (drift + index * 0.29)) * 38 + extraHue;
    final hsv = HSVColor.fromColor(color);
    return hsv.withHue((hsv.hue + angle) % 360).toColor();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = isDark ? _nightSky : _daySky,
    );

    final t = breath * 2 * math.pi;
    final blobAlpha = isDark ? 0.18 : 0.11;
    final pulse = 0.9 + 0.1 * math.sin(t * 2);

    // Three drifting light blobs.
    _blob(
      canvas,
      size,
      center: Offset(
        size.width * (0.28 + 0.06 * math.sin(t)),
        size.height * (0.20 + 0.05 * math.cos(t * 0.7)),
      ),
      radius: size.width * 0.75 * pulse,
      color: _drifted(palette[0], 0).withValues(alpha: blobAlpha),
    );
    _blob(
      canvas,
      size,
      center: Offset(
        size.width * (0.85 - 0.07 * math.cos(t * 0.8)),
        size.height * (0.45 + 0.06 * math.sin(t * 0.6)),
      ),
      radius: size.width * 0.65 * (2 - pulse),
      color: _drifted(palette[1], 1).withValues(alpha: blobAlpha * 0.8),
    );
    _blob(
      canvas,
      size,
      center: Offset(
        size.width * (0.45 + 0.08 * math.sin(t * 0.5)),
        size.height * (0.92 - 0.04 * math.cos(t)),
      ),
      radius: size.width * 0.7 * pulse,
      color: _drifted(palette[2], 2).withValues(alpha: blobAlpha * 0.7),
    );
    // A fourth, complementary accent wandering across the middle —
    // extra colour so the sky never looks monochrome.
    _blob(
      canvas,
      size,
      center: Offset(
        size.width * (0.15 + 0.55 * (0.5 + 0.5 * math.sin(t * 0.4))),
        size.height * (0.62 + 0.08 * math.sin(t * 0.9)),
      ),
      radius: size.width * 0.5 * (2 - pulse),
      color: _drifted(palette[1], 3, extraHue: 70)
          .withValues(alpha: blobAlpha * 0.55),
    );

    for (final ripple in ripples) {
      _paintRipple(canvas, size, ripple);
    }
  }

  void _blob(
    Canvas canvas,
    Size size, {
    required Offset center,
    required double radius,
    required Color color,
  }) {
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [color, color.withValues(alpha: 0)],
      ).createShader(rect);
    canvas.drawCircle(center, radius, paint);
  }

  void _paintRipple(
    Canvas canvas,
    Size size,
    ({Offset origin, Color color, double strength, double progress}) ripple,
  ) {
    final p = Curves.easeOutCubic.transform(ripple.progress);
    final maxRadius = (size.longestSide) * 1.2;
    final radius = maxRadius * p;
    if (radius <= 0) return;
    final fade = (1 - ripple.progress);
    final alpha = (isDark ? 0.22 : 0.14) * fade * ripple.strength;
    final rect = Rect.fromCircle(center: ripple.origin, radius: radius);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          ripple.color.withValues(alpha: 0),
          ripple.color.withValues(alpha: alpha * 0.35),
          ripple.color.withValues(alpha: alpha),
          ripple.color.withValues(alpha: 0),
        ],
        stops: const [0.0, 0.72, 0.9, 1.0],
      ).createShader(rect);
    canvas.drawCircle(ripple.origin, radius, paint);
  }

  @override
  bool shouldRepaint(covariant _AmbientPainter oldDelegate) => true;
}
