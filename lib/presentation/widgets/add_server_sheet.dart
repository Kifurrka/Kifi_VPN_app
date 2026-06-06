import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/core/localization/app_strings.dart';
import 'package:vless_vpn_app/core/platform/clipboard_utils.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';

typedef OnAddLink = Future<int?> Function(String link);
typedef OnAddSubscription = Future<int?> Function(String url);

/// Smart add flow shared by the Nodes page and the Home empty-state CTA.
///
/// First tries to import a vless:// link or subscription URL directly from the
/// clipboard with no dialog. Only when the clipboard is empty / invalid does it
/// open the manual entry sheet.
Future<void> runSmartAddFlow(BuildContext context) async {
  final cubit = context.read<ServerListCubit>();
  final messenger = ScaffoldMessenger.of(context);
  final strings = context.strings;

  final result = await cubit.tryImportFromClipboard();
  if (!context.mounted) return;

  if (result > 0) {
    messenger.showSnackBar(SnackBar(
      content: Text(
        result == 1 ? strings.nodeAdded : strings.nodesImported(result),
      ),
    ));
    return;
  }

  // Nothing valid in the clipboard (or a recognized link failed) — open the
  // manual entry sheet so the user can paste / edit by hand.
  await _showManualSheet(context, cubit, messenger, strings);
}

Future<void> _showManualSheet(
  BuildContext context,
  ServerListCubit cubit,
  ScaffoldMessengerState messenger,
  AppStrings strings,
) async {
  final result = await showModalBottomSheet<int>(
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
          final count = await cubit.addFromSubscriptionUrl(url);
          return count > 0 ? count : null;
        },
      ),
    ),
  );

  if ((result ?? 0) > 0 && context.mounted) {
    messenger.showSnackBar(SnackBar(
      content: Text(
        result == 1 ? strings.nodeAdded : strings.nodesImported(result!),
      ),
    ));
  }
}

class AddServerSheet extends StatefulWidget {
  final OnAddLink onAddLink;
  final OnAddSubscription onAddSubscription;

  const AddServerSheet({
    super.key,
    required this.onAddLink,
    required this.onAddSubscription,
  });

  @override
  State<AddServerSheet> createState() => _AddServerSheetState();
}

class _AddServerSheetState extends State<AddServerSheet> {
  final _controller = TextEditingController();
  bool _isLoading = false;
  String? _error;

  bool get _isSubscriptionUrl =>
      SubscriptionFetcher.isSubscriptionUrl(_controller.text.trim());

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
      if (_isSubscriptionUrl) {
        final count = await widget.onAddSubscription(input);
        if (!mounted) return;
        if ((count ?? 0) > 0) {
          Navigator.pop(context, count);
        } else {
          setState(() => _error = strings.noServersFound);
        }
      } else {
        final count = await widget.onAddLink(input);
        if (!mounted) return;
        if ((count ?? 0) > 0) {
          Navigator.pop(context, 1);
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
                    strings.subBadge,
                    style: AppTypography.label('', color: AppColors.accent, size: 10),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isSubUrl ? strings.importAllNodes : strings.vlessOrSubDescription,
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
              hintText: isSubUrl ? strings.subHint : strings.vlessHint,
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
                  : Text(isSubUrl ? strings.importSubscription : strings.addNode),
            ),
          ),
        ],
      ),
    );
  }
}
