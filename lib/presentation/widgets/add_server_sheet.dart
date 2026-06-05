import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';

typedef OnAddLink = Future<int?> Function(String link);
typedef OnAddSubscription = Future<int?> Function(String url);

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
    final data = await Clipboard.getData('text/plain');
    if (data?.text != null) {
      _controller.text = data!.text!.trim();
      setState(() => _error = null);
    }
  }

  Future<void> _submit() async {
    final input = _controller.text.trim();
    if (input.isEmpty) {
      setState(() => _error = 'Paste vless:// or subscription URL');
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
          setState(() =>
              _error = 'No servers found. Check subscription URL.');
        }
      } else {
        final count = await widget.onAddLink(input);
        if (!mounted) return;
        if ((count ?? 0) > 0) {
          Navigator.pop(context, 1);
        } else {
          setState(() => _error = 'Invalid link. Check vless:// format.');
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
                'ADD NODE',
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
                    'SUB',
                    style: AppTypography.label('', color: AppColors.accent, size: 10),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isSubUrl
                ? 'Import all nodes from subscription endpoint'
                : 'vless:// link or http(s):// subscription URL',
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
              hintText: isSubUrl
                  ? 'http://host:port/sub/<token>'
                  : 'vless://uuid@host:port?security=reality&...',
              errorText: _error,
              suffixIcon: IconButton(
                onPressed: _paste,
                icon: const Icon(Icons.content_paste_rounded, size: 20),
                color: colors.textSecondary,
                tooltip: 'Paste',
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
                      'All VLESS nodes will be grouped under subscription',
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
                  : Text(isSubUrl ? 'Import Subscription' : 'Add Node'),
            ),
          ),
        ],
      ),
    );
  }
}
