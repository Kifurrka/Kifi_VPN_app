import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/core/services/vpn_command_gateway.dart';
import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';

/// Attaches [VpnCommandGateway] to the shell [VpnConnectionBloc].
class VpnCommandGatewayBinder extends StatefulWidget {
  final VpnCommandGateway gateway;
  final Widget child;

  const VpnCommandGatewayBinder({
    super.key,
    required this.gateway,
    required this.child,
  });

  @override
  State<VpnCommandGatewayBinder> createState() =>
      _VpnCommandGatewayBinderState();
}

class _VpnCommandGatewayBinderState extends State<VpnCommandGatewayBinder> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _attach());
  }

  void _attach() {
    if (!mounted) return;
    widget.gateway.attach(context.read<VpnConnectionBloc>());
  }

  @override
  void dispose() {
    widget.gateway.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
