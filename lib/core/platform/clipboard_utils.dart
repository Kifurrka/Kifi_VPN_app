import 'dart:io';

import 'package:flutter/services.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';
import 'package:vless_vpn_app/core/utils/vk_turn_link_parser.dart';
import 'package:vless_vpn_app/core/utils/vk_turn_proxy_subscription_importer.dart';

/// Result of parsing the clipboard for an importable VPN link.
class ClipboardImportResult {
  final String? link;
  final String? subscription;
  final String? vkTurnUnlock;
  final String? vkTurnLink;

  const ClipboardImportResult({
    this.link,
    this.subscription,
    this.vkTurnUnlock,
    this.vkTurnLink,
  });

  bool get isValid =>
      link != null ||
      subscription != null ||
      vkTurnUnlock != null ||
      vkTurnLink != null;
}

final _proxyLinkPattern = RegExp(
  r'(vless|vmess|trojan|hy2|hysteria2|tuic)://\S+',
  caseSensitive: false,
);

/// Extracts the first supported proxy link from mixed clipboard text.
String? extractProxyLink(String text) {
  final match = _proxyLinkPattern.firstMatch(text.trim());
  return match?.group(0);
}

/// Extracts the first vless:// link from mixed clipboard text.
String? extractVlessLink(String text) {
  final match = RegExp(r'vless://\S+', caseSensitive: false)
      .firstMatch(text.trim());
  return match?.group(0);
}

/// Extracts the first vmess:// link from mixed clipboard text.
String? extractVmessLink(String text) {
  final match = RegExp(r'vmess://\S+', caseSensitive: false)
      .firstMatch(text.trim());
  return match?.group(0);
}

/// Extracts the first http(s) subscription URL from mixed clipboard text.
String? extractSubscriptionUrl(String text) {
  final matches = RegExp(r'https?://\S+', caseSensitive: false).allMatches(text);
  for (final match in matches) {
    final url = match.group(0);
    if (url != null && SubscriptionFetcher.isSubscriptionUrl(url)) {
      return url;
    }
  }
  return null;
}

bool _isDirectProxyLink(String trimmed) {
  final lower = trimmed.toLowerCase();
  return lower.startsWith('vless://') ||
      lower.startsWith('vmess://') ||
      lower.startsWith('trojan://') ||
      lower.startsWith('hy2://') ||
      lower.startsWith('hysteria2://') ||
      lower.startsWith('tuic://');
}

/// Reads the clipboard and returns a recognized import target, if any.
Future<ClipboardImportResult> readImportableFromClipboard() async {
  final text = await readClipboardText();
  if (text == null || text.trim().isEmpty) {
    return const ClipboardImportResult();
  }

  final trimmed = text.trim();
  if (VkTurnLinkParser.isVkTurnLink(trimmed)) {
    return ClipboardImportResult(vkTurnLink: trimmed);
  }
  if (VkTurnProxySubscriptionImporter.isInlineUnlockPayload(trimmed)) {
    return ClipboardImportResult(vkTurnUnlock: trimmed);
  }
  if (SubscriptionFetcher.isSubscriptionUrl(trimmed)) {
    return ClipboardImportResult(subscription: trimmed);
  }
  if (_isDirectProxyLink(trimmed)) {
    return ClipboardImportResult(link: trimmed);
  }

  final sub = extractSubscriptionUrl(trimmed);
  if (sub != null) {
    if (VkTurnProxySubscriptionImporter.isInlineUnlockPayload(sub)) {
      return ClipboardImportResult(vkTurnUnlock: sub);
    }
    return ClipboardImportResult(subscription: sub);
  }

  final proxy = extractProxyLink(trimmed);
  if (proxy != null) return ClipboardImportResult(link: proxy);

  final vless = extractVlessLink(trimmed);
  if (vless != null) return ClipboardImportResult(link: vless);

  final vmess = extractVmessLink(trimmed);
  if (vmess != null) return ClipboardImportResult(link: vmess);

  return const ClipboardImportResult();
}

/// Reads text from the clipboard.
///
/// On macOS the app runs as root (required for TUN). Root processes are in a
/// different bootstrap namespace and cannot reach the user's NSPasteboard via
/// the standard Flutter [Clipboard] API. We try the native API first (works
/// for non-root and for root processes that happen to inherit the session
/// pasteboard), then fall back to Flutter's API.
Future<String?> readClipboardText() async {
  if (Platform.isMacOS) {
    try {
      const channel = MethodChannel('com.vpnapp/clipboard');
      final native = await channel.invokeMethod<String>('readText');
      if (native != null && native.isNotEmpty) return native;
    } catch (_) {}
  }

  try {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text != null && text.isNotEmpty) return text;
  } catch (_) {}

  return null;
}
