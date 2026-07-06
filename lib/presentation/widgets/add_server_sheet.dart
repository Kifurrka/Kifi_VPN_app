import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/core/localization/app_strings.dart';
import 'package:vless_vpn_app/core/platform/clipboard_utils.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';
import 'package:vless_vpn_app/core/utils/vk_turn_proxy_subscription_importer.dart';
import 'package:vless_vpn_app/domain/entities/subscription_import_result.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';

typedef OnAddLink = Future<int?> Function(String link);
typedef OnAddSubscription =
    Future<SubscriptionImportResult?> Function(String url);
typedef OnImportVkTurnUnlock =
    Future<SubscriptionImportResult?> Function(String input);

String _importSnackBarText(AppStrings strings, SubscriptionImportResult result) {
  if (result.errorCode == SubscriptionImportErrorCode.invalidVkTurnLink) {
    return strings.invalidVkTurnLink;
  }
  if (result.vkTurnUnlocked) {
    return strings.vkTurnProxyUnlocked;
  }
  if (result.importedCount == 1 && !result.hasSkips) {
    return strings.nodeAdded;
  }
  return strings.subscriptionImportSummary(
    imported: result.importedCount,
    unknownSkipped: result.unknownSkipped,
    parseFailed: result.parseFailed,
  );
}

/// Smart add flow shared by the Nodes page and the Home empty-state CTA.
Future<void> runSmartAddFlow(BuildContext context) async {
  final cubit = context.read<ServerListCubit>();
  final messenger = ScaffoldMessenger.of(context);
  final strings = context.strings;

  final result = await cubit.tryImportFromClipboard();
  if (!context.mounted) return;

  if (result != null) {
    if (result.errorCode != null) {
      messenger.showSnackBar(
        SnackBar(content: Text(_importSnackBarText(strings, result))),
      );
      return;
    }
    if (result.importedCount > 0) {
      messenger.showSnackBar(
        SnackBar(content: Text(_importSnackBarText(strings, result))),
      );
      return;
    }
  }

  await _showManualSheet(context, cubit, messenger, strings);
}

Future<void> _showManualSheet(
  BuildContext context,
  ServerListCubit cubit,
  ScaffoldMessengerState messenger,
  AppStrings strings,
) async {
  final result = await showModalBottomSheet<SubscriptionImportResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: AddServerSheet(
        onAddLink: (link) async {
          final server = await cubit.addFromLink(link);
          return server != null ? 1 : null;
        },
        onAddSubscription: (url) async {
          final importResult = await cubit.addFromSubscriptionUrl(url);
          return importResult.importedCount > 0 ? importResult : null;
        },
        onImportVkTurnUnlock: (input) async {
          final importResult = await cubit.importVkTurnProxyUnlock(input);
          return importResult.importedCount > 0 ? importResult : null;
        },
      ),
    ),
  );

  if (result != null && context.mounted) {
    if (result.errorCode != null || result.importedCount > 0) {
      messenger.showSnackBar(
        SnackBar(content: Text(_importSnackBarText(strings, result))),
      );
    }
  }
}

class AddServerSheet extends StatefulWidget {
  final OnAddLink onAddLink;
  final OnAddSubscription onAddSubscription;
  final OnImportVkTurnUnlock? onImportVkTurnUnlock;

  const AddServerSheet({
    super.key,
    required this.onAddLink,
    required this.onAddSubscription,
    this.onImportVkTurnUnlock,
  });

  @override
  State<AddServerSheet> createState() => _AddServerSheetState();
}

class _AddServerSheetState extends State<AddServerSheet> {
  final _controller = TextEditingController();
  bool _isLoading = false;
  String? _error;

  bool get _isSubscriptionUrl {
    final input = _controller.text.trim();
    return SubscriptionFetcher.isSubscriptionUrl(input) ||
        VkTurnProxySubscriptionImporter.isVkTurnProxySubscriptionUrl(input);
  }

  bool get _isVkTurnSubUrl {
    final input = _controller.text.trim();
    return VkTurnProxySubscriptionImporter.isVkTurnProxySubscriptionUrl(input);
  }

  bool get _isVkTurnInlineUnlock {
    final input = _controller.text.trim();
    return VkTurnProxySubscriptionImporter.isInlineUnlockPayload(input);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final text = await readClipboardText();
    if (text != null && text.isNotEmpty) {
      _controller.text = text;
      setState(() => _error = null);
    } else {
      setState(() => _error = context.strings.clipboardEmpty);
    }
  }

  Future<void> _submit() async {
    final strings = context.strings;
    final input = _controller.text.trim();
    if (input.isEmpty) {
      setState(() => _error = strings.pasteVlessOrSub);
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      if (_isVkTurnInlineUnlock && widget.onImportVkTurnUnlock != null) {
        final importResult = await widget.onImportVkTurnUnlock!(input);
        if (!mounted) return;
        if (importResult != null && importResult.importedCount > 0) {
          Navigator.pop(context, importResult);
        } else {
          setState(() => _error = strings.invalidLink);
        }
      } else if (_isSubscriptionUrl) {
        final importResult = await widget.onAddSubscription(input);
        if (!mounted) return;
        if (importResult != null && importResult.importedCount > 0) {
          Navigator.pop(context, importResult);
        } else {
          setState(() => _error = strings.noServersFound);
        }
      } else {
        final count = await widget.onAddLink(input);
        if (!mounted) return;
        if ((count ?? 0) > 0) {
          Navigator.pop(
            context,
            const SubscriptionImportResult(importedCount: 1),
          );
        } else {
          setState(() => _error = strings.invalidLink);
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final strings = context.strings;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final isSubUrl = _isSubscriptionUrl;
    final isVkTurnSub = _isVkTurnSubUrl;
    final isVkTurnInline = _isVkTurnInlineUnlock;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottom),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: colors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Text(
                strings.addNodeTitle,
                style: AppTypography.display('', color: colors.textPrimary, size: 20),
              ),
              if (isSubUrl) ...[
                const SizedBox(width: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: AppColors.accent.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    isVkTurnSub ? strings.vkTurnSubBadge : strings.subBadge,
                    style: AppTypography.label('', color: AppColors.accent, size: 10),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isVkTurnInline
                ? strings.vkTurnUnlockDescription
                : isVkTurnSub
                    ? strings.vkTurnSubDescription
                    : isSubUrl
                        ? strings.importAllNodes
                        : strings.vlessOrSubDescription,
            style: AppTypography.mono('', color: colors.textSecondary, size: 12),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            maxLines: 3,
            minLines: 1,
            style: AppTypography.mono('', color: colors.textPrimary, size: 12),
            decoration: InputDecoration(
              hintText: isVkTurnInline
                  ? strings.vkTurnUnlockHint
                  : isSubUrl
                      ? strings.subHint
                      : strings.vlessHint,
              errorText: _error,
              suffixIcon: IconButton(
                onPressed: _paste,
                icon: const Icon(Icons.content_paste_rounded, size: 20),
                color: colors.textSecondary,
                tooltip: strings.paste,
              ),
            ),
            onChanged: (_) => setState(() => _error = null),
          ),
          if (isSubUrl)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 14, color: colors.textSecondary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      strings.allNodesGrouped,
                      style: AppTypography.mono(
                        '',
                        color: colors.textSecondary,
                        size: 10,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _submit,
              child: _isLoading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      isVkTurnInline
                          ? strings.unlockVkTurn
                          : isSubUrl
                              ? strings.importSubscription
                              : strings.addNode,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
