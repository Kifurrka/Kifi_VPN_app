import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/core/utils/singbox_config_builder.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/usecases/get_vpn_status.dart';
import 'package:vless_vpn_app/domain/usecases/reload_vpn.dart';
import 'package:vless_vpn_app/domain/usecases/update_server.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';

class ServerConfigInspectorPage extends StatefulWidget {
  final Server server;

  const ServerConfigInspectorPage({super.key, required this.server});

  @override
  State<ServerConfigInspectorPage> createState() =>
      _ServerConfigInspectorPageState();
}

class _ServerConfigInspectorPageState extends State<ServerConfigInspectorPage> {
  final _configBuilder = sl<SingBoxConfigBuilder>();
  final _updateServer = sl<UpdateServer>();
  final _getVpnStatus = sl<GetVpnStatus>();
  final _reloadVpn = sl<ReloadVpn>();

  late final TextEditingController _nameCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _portCtrl;
  late final TextEditingController _uuidCtrl;
  late final TextEditingController _passwordCtrl;
  late final TextEditingController _sniCtrl;
  late final TextEditingController _networkCtrl;
  late final TextEditingController _wsPathCtrl;
  late final TextEditingController _wsHostCtrl;
  late final TextEditingController _securityCtrl;
  late final TextEditingController _fingerprintCtrl;
  late final TextEditingController _obfsTypeCtrl;
  late final TextEditingController _obfsPasswordCtrl;

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final s = widget.server;
    _nameCtrl = TextEditingController(text: s.name);
    _addressCtrl = TextEditingController(text: s.address);
    _portCtrl = TextEditingController(text: '${s.port}');
    _uuidCtrl = TextEditingController(text: s.uuid);
    _passwordCtrl = TextEditingController(text: s.password);
    _sniCtrl = TextEditingController(text: s.serverName);
    _networkCtrl = TextEditingController(text: s.network);
    _wsPathCtrl = TextEditingController(text: s.wsPath);
    _wsHostCtrl = TextEditingController(text: s.wsHost);
    _securityCtrl = TextEditingController(text: s.security);
    _fingerprintCtrl = TextEditingController(text: s.fingerprint);
    _obfsTypeCtrl = TextEditingController(text: s.obfsType);
    _obfsPasswordCtrl = TextEditingController(text: s.obfsPassword);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _portCtrl.dispose();
    _uuidCtrl.dispose();
    _passwordCtrl.dispose();
    _sniCtrl.dispose();
    _networkCtrl.dispose();
    _wsPathCtrl.dispose();
    _wsHostCtrl.dispose();
    _securityCtrl.dispose();
    _fingerprintCtrl.dispose();
    _obfsTypeCtrl.dispose();
    _obfsPasswordCtrl.dispose();
    super.dispose();
  }

  Server _buildServerFromFields() {
    final port = int.tryParse(_portCtrl.text.trim()) ?? widget.server.port;
    return widget.server.copyWith(
      name: _nameCtrl.text.trim(),
      address: _addressCtrl.text.trim(),
      port: port,
      uuid: _uuidCtrl.text.trim(),
      password: _passwordCtrl.text.trim(),
      serverName: _sniCtrl.text.trim(),
      network: _networkCtrl.text.trim(),
      wsPath: _wsPathCtrl.text.trim(),
      wsHost: _wsHostCtrl.text.trim(),
      security: _securityCtrl.text.trim(),
      fingerprint: _fingerprintCtrl.text.trim(),
      obfsType: _obfsTypeCtrl.text.trim(),
      obfsPassword: _obfsPasswordCtrl.text.trim(),
      userEdited: true,
    );
  }

  String get _outboundPreview {
    final map = _configBuilder.buildOutboundMap(_buildServerFromFields());
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);

    try {
      final updated = _buildServerFromFields();
      await _updateServer(updated);

      if (!mounted) return;
      final cubit = context.read<ServerListCubit>();
      await cubit.loadServers();

      final selectedId = cubit.state is ServerListLoaded
          ? (cubit.state as ServerListLoaded).selectedServerId
          : null;
      if (selectedId == updated.id) {
        final status = await _getVpnStatus();
        if (status.isConnected) {
          await _reloadVpn(updated);
        }
      }

      if (!mounted) return;
      context.pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final colors = context.colors;
    final s = widget.server;

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.configInspectorTitle),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            strings.configInspectorSummary,
            style: AppTypography.heading('', color: colors.textPrimary, size: 14),
          ),
          const SizedBox(height: 8),
          _InfoRow(label: 'ID', value: s.id),
          _InfoRow(label: strings.configInspectorProtocol, value: s.protocol),
          _InfoRow(label: strings.configInspectorSourceGroup, value: s.sourceGroup),
          const SizedBox(height: 16),
          Text(
            strings.configInspectorOutboundJson,
            style: AppTypography.heading('', color: colors.textPrimary, size: 14),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.card,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: colors.border),
            ),
            child: Text(
              _outboundPreview,
              style: AppTypography.mono('', color: colors.textSecondary, size: 11),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            strings.configInspectorEditable,
            style: AppTypography.heading('', color: colors.textPrimary, size: 14),
          ),
          const SizedBox(height: 8),
          _field(strings.configInspectorName, _nameCtrl),
          _field(strings.configInspectorHost, _addressCtrl),
          _field(strings.configInspectorPort, _portCtrl, keyboard: TextInputType.number),
          if (s.isHysteria2 || s.isTrojan || s.isTuic)
            _field(strings.configInspectorPassword, _passwordCtrl)
          else
            _field(strings.configInspectorUuid, _uuidCtrl),
          _field(strings.configInspectorSni, _sniCtrl),
          _field(strings.configInspectorNetwork, _networkCtrl),
          _field(strings.configInspectorWsPath, _wsPathCtrl),
          _field(strings.configInspectorWsHost, _wsHostCtrl),
          _field(strings.configInspectorSecurity, _securityCtrl),
          _field(strings.configInspectorFingerprint, _fingerprintCtrl),
          if (s.isHysteria2) ...[
            _field(strings.configInspectorObfsType, _obfsTypeCtrl),
            _field(strings.configInspectorObfsPassword, _obfsPasswordCtrl),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(strings.configInspectorSave),
          ),
        ],
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    TextInputType keyboard = TextInputType.text,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        keyboardType: keyboard,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        onChanged: (_) => setState(() {}),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: AppTypography.label('', color: colors.textSecondary, size: 12),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTypography.mono('', color: colors.textPrimary, size: 12),
            ),
          ),
        ],
      ),
    );
  }
}
