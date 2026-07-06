import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';
import 'package:vless_vpn_app/core/platform/platform_utils.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/data/datasources/singbox_platform_datasource.dart';
import 'package:vless_vpn_app/presentation/widgets/tech_grid_background.dart';

class LogsPage extends StatefulWidget {
  const LogsPage({super.key});

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> {
  final _datasource = sl<SingBoxPlatformDatasource>();
  String _logText = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadLogs());
  }

  Future<void> _loadLogs() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final strings = context.strings;
    try {
      if (isDesktopVpn) {
        _logText = strings.logsUnavailable;
      } else {
        final text = await _datasource.getCoreLog();
        _logText = text.trim().isEmpty ? strings.logsEmpty : text;
      }
    } catch (_) {
      _logText = strings.logsEmpty;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _copyLogs() async {
    if (_logText.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: _logText));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.strings.logsCopy)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final colors = context.colors;

    return TechGridBackground(
      showGlow: false,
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
            strings.logs,
            style: AppTypography.heading('', color: colors.textPrimary, size: 16),
          ),
          actions: [
            IconButton(
              tooltip: strings.logsRefresh,
              icon: Icon(Icons.refresh_rounded, color: colors.textSecondary),
              onPressed: _loading ? null : _loadLogs,
            ),
            IconButton(
              tooltip: strings.logsCopy,
              icon: Icon(Icons.copy_rounded, color: colors.textSecondary),
              onPressed: _logText.isEmpty ? null : _copyLogs,
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
            : Padding(
                padding: const EdgeInsets.all(16),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.card,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: colors.border),
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(12),
                    child: SelectableText(
                      _logText,
                      style: AppTypography.mono(
                        '',
                        color: colors.textPrimary,
                        size: 11,
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
