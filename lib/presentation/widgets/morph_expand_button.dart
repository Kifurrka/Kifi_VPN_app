import 'dart:async';

import 'package:flutter/material.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';

/// Builds the panel content once the button is open. [onClose] collapses
/// the panel — wire it to any in-panel "back"/"close" affordance.
typedef MorphContentBuilder = Widget Function(
  BuildContext context,
  VoidCallback onClose,
);

/// Keeps at most one [MorphExpandButton] in a group open at a time — opening
/// one asks the previously-open one to collapse first, like tabs.
class MorphExpandCoordinator {
  VoidCallback? _activeCloser;

  void requestOpen(VoidCallback closer) {
    if (_activeCloser != null && !identical(_activeCloser, closer)) {
      _activeCloser!();
    }
    _activeCloser = closer;
  }

  void notifyClosed(VoidCallback closer) {
    if (identical(_activeCloser, closer)) _activeCloser = null;
  }
}

/// A header icon that morphs in place into a full-width dropdown panel
/// reaching to the bottom of the screen, instead of pushing a route: a
/// single continuously-deforming rounded shape grows from the icon's own
/// footprint down into the panel, then shrinks back the same way on close.
///
/// The triggering icon stays visible the whole time (highlighted in a
/// circle while open) rather than disappearing, so it still reads as "this
/// is what you tapped" even once the panel below it fills the screen.
///
/// [contentBuilder] should give its embedded page's own app bar a close (X)
/// action wired to the `onClose` callback it receives, and hide that page's
/// normal back arrow — see AccountPage/AccountStorePage/SettingsPage's
/// `onClose` parameter for the pattern.
class MorphExpandButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final Color iconColor;
  final double iconSize;
  final MorphContentBuilder contentBuilder;
  final MorphExpandCoordinator? coordinator;

  /// External signal to open this panel programmatically (e.g. resuming a
  /// Yandex OAuth login after returning from the browser) — a no-op if
  /// already open.
  final Stream<void>? openRequests;

  const MorphExpandButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.iconColor,
    required this.contentBuilder,
    this.iconSize = 34,
    this.coordinator,
    this.openRequests,
  });

  @override
  State<MorphExpandButton> createState() => _MorphExpandButtonState();
}

class _MorphExpandButtonState extends State<MorphExpandButton>
    with SingleTickerProviderStateMixin {
  final GlobalKey _anchorKey = GlobalKey();
  late final AnimationController _controller;
  OverlayEntry? _entry;
  bool _open = false;
  StreamSubscription<void>? _openRequestSub;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
      reverseDuration: const Duration(milliseconds: 260),
    );
    _openRequestSub = widget.openRequests?.listen((_) {
      if (!_open) _show();
    });
  }

  @override
  void dispose() {
    _openRequestSub?.cancel();
    _entry?.remove();
    _controller.dispose();
    super.dispose();
  }

  void _toggle() => _open ? _close() : _show();

  void _show() {
    final renderBox =
        _anchorKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null) return;
    widget.coordinator?.requestOpen(_close);

    final topLeft = renderBox.localToGlobal(Offset.zero);
    final closedRect = topLeft & renderBox.size;

    // Nearest Overlay, not the app root one — for VpnPage/SettingsPage this
    // is the shell branch's own Overlay, which already sits inside the
    // MultiBlocProvider supplying ServerListCubit/SplitTunnelCubit/etc., so
    // embedded pages that read those via context.read keep working
    // untouched. It's still sized to the full shell content area, so the
    // "expand to the very bottom" geometry below is unaffected.
    final overlay = Overlay.of(context);
    final media = MediaQuery.of(context);
    final screenSize = media.size;

    // Full width, all the way down to the bottom of the screen. Sits right
    // under the triggering icon — just enough gap to read as "grew from
    // here", not a separate floating sheet.
    final openRect = Rect.fromLTRB(
      0,
      closedRect.bottom + 2,
      screenSize.width,
      screenSize.height - media.padding.bottom,
    );

    final rectTween = RectTween(begin: closedRect, end: openRect);
    const closedRadius = 22.0;
    final topRadiusTween = Tween<double>(begin: closedRadius, end: AppRadius.xl);
    final bottomRadiusTween = Tween<double>(begin: closedRadius, end: 0);

    _entry = OverlayEntry(
      builder: (overlayContext) {
        // Built once per open, not per animation frame — the embedded page
        // (Settings in particular) is expensive enough that reconstructing
        // it ~20 times over the opening animation caused visible
        // micro-freezes. Only the geometry (Positioned/radius) needs to
        // change every frame; AnimatedBuilder's `child` keeps this subtree
        // untouched across ticks.
        //
        // The panel already starts below the status bar (it grows from the
        // header icon, which is itself past it) — removeTop stops the
        // embedded Scaffold/AppBar from reserving that space a second time,
        // which was pushing titles down with a big empty gap above them.
        final content = MediaQuery.removePadding(
          context: overlayContext,
          removeTop: true,
          child: widget.contentBuilder(overlayContext, _close),
        );

        return AnimatedBuilder(
          animation: _controller,
          child: content,
          builder: (context, child) {
            final t = Curves.easeOutCubic.transform(_controller.value);
            final rect = rectTween.lerp(t)!;
            final topRadius = topRadiusTween.transform(t);
            final bottomRadius = bottomRadiusTween.transform(t);
            // Content only fades in once the shape is mostly grown — while
            // it's still small it would just be clipped/garbled anyway.
            final contentOpacity =
                ((_controller.value - 0.55) / 0.45).clamp(0.0, 1.0);
            final borderRadius = BorderRadius.only(
              topLeft: Radius.circular(topRadius),
              topRight: Radius.circular(topRadius),
              bottomLeft: Radius.circular(bottomRadius),
              bottomRight: Radius.circular(bottomRadius),
            );
            return Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _close,
                    child: const SizedBox.shrink(),
                  ),
                ),
                Positioned(
                  left: rect.left,
                  top: rect.top,
                  width: rect.width,
                  height: rect.height,
                  // A plain BoxShadow is much cheaper to repaint every frame
                  // than Material's elevation (a physical layer that
                  // recomputes its shadow path on every size change) —
                  // matters here since size changes on every tick.
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: borderRadius,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.35),
                          blurRadius: 20,
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: borderRadius,
                      child: contentOpacity <= 0
                          ? const SizedBox.shrink()
                          : Opacity(opacity: contentOpacity, child: child),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    overlay.insert(_entry!);
    setState(() => _open = true);
    _controller.forward(from: 0);
  }

  void _close() {
    if (!_open) return;
    setState(() => _open = false);
    widget.coordinator?.notifyClosed(_close);
    _controller.reverse().whenComplete(() {
      _entry?.remove();
      _entry = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: _anchorKey,
      tooltip: widget.tooltip,
      onPressed: _toggle,
      iconSize: widget.iconSize,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      icon: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _open
              ? widget.iconColor.withValues(alpha: 0.16)
              : Colors.transparent,
        ),
        child: Icon(widget.icon, color: widget.iconColor),
      ),
    );
  }
}
