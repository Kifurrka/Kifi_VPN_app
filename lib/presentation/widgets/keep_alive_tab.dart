import 'package:flutter/material.dart';

/// Keeps tab content alive after the first visit in [StatefulShellRoute] branches.
class KeepAliveTab extends StatefulWidget {
  final Widget child;

  const KeepAliveTab({super.key, required this.child});

  @override
  State<KeepAliveTab> createState() => _KeepAliveTabState();
}

class _KeepAliveTabState extends State<KeepAliveTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final isCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    return TickerMode(
      enabled: isCurrent,
      child: widget.child,
    );
  }
}
