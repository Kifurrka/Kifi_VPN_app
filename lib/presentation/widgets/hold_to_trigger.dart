import 'dart:async';

import 'package:flutter/material.dart';

/// Fires [onTriggered] only after [holdDuration] of continuous press.
class HoldToTrigger extends StatefulWidget {
  final Duration holdDuration;
  final VoidCallback? onTriggered;
  final VoidCallback? onTap;
  final bool enabled;
  final BorderRadius? borderRadius;
  final Widget child;

  const HoldToTrigger({
    super.key,
    this.holdDuration = const Duration(seconds: 5),
    this.onTriggered,
    this.onTap,
    this.enabled = true,
    this.borderRadius,
    required this.child,
  });

  @override
  State<HoldToTrigger> createState() => _HoldToTriggerState();
}

class _HoldToTriggerState extends State<HoldToTrigger> {
  Timer? _holdTimer;
  bool _holding = false;

  void _cancelHold() {
    _holdTimer?.cancel();
    _holdTimer = null;
    if (_holding) {
      setState(() => _holding = false);
    }
  }

  void _onLongPressStart(LongPressStartDetails details) {
    if (!widget.enabled || widget.onTriggered == null) return;
    _cancelHold();
    setState(() => _holding = true);
    _holdTimer = Timer(widget.holdDuration, () {
      if (!mounted) return;
      _cancelHold();
      widget.onTriggered?.call();
    });
  }

  @override
  void dispose() {
    _cancelHold();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final holdActive = widget.enabled && widget.onTriggered != null;
    if (!holdActive) {
      return InkWell(
        onTap: widget.onTap,
        borderRadius: widget.borderRadius,
        child: widget.child,
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onLongPressStart: _onLongPressStart,
      onLongPressEnd: (_) => _cancelHold(),
      onLongPressCancel: _cancelHold,
      child: Stack(
        children: [
          widget.child,
          if (_holding)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: widget.borderRadius,
                    color: Colors.black.withValues(alpha: 0.08),
                  ),
                  child: const Center(
                    child: SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
