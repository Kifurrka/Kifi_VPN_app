import 'dart:developer' as dev;

import 'package:url_launcher/url_launcher.dart';

/// Opens an external URL, preferring [primary] (e.g. a `tg://` deep link) and
/// falling back to [fallback] (e.g. an `https://t.me/...` web link) when the
/// primary scheme has no handler.
///
/// Returns true if either link opened.
Future<bool> openExternalWithFallback(
  String primary, {
  String? fallback,
}) async {
  if (await _tryOpen(primary)) return true;
  if (fallback != null && fallback.isNotEmpty) {
    return _tryOpen(fallback);
  }
  return false;
}

Future<bool> _tryOpen(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return false;
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (e) {
    dev.log('launchUrl failed for $url: $e', name: 'ExternalLink');
    return false;
  }
}
