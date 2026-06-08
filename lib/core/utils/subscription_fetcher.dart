import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/core/utils/vless_parser.dart';
import 'package:vless_vpn_app/core/utils/vmess_parser.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

/// Fetches a Marzban/V2ray subscription URL and returns a list of [Server]s.
///
/// Subscription URL format: http(s)://host:port/sub/<token>
/// Response: base64-encoded string where each line is a proxy link (vless://, vmess://, etc.)
class SubscriptionFetcher {
  final Dio _dio;
  final VlessParser _vlessParser;
  final VmessParser _vmessParser;

  SubscriptionFetcher({
    Dio? dio,
    VlessParser? vlessParser,
    VmessParser? vmessParser,
  })  : _dio = dio ?? Dio(),
        _vlessParser = vlessParser ?? const VlessParser(),
        _vmessParser = vmessParser ?? const VmessParser();

  /// Fetches the subscription URL and returns all parseable [Server]s.
  /// Throws [SubscriptionException] on network or parse failure.
  Future<List<Server>> fetch(String url) async {
    final normalizedUrl = url.trim();
    if (!isSubscriptionUrl(normalizedUrl)) {
      throw SubscriptionException('URL must start with http:// or https://');
    }

    try {
      final response = await _dio.get<String>(
        normalizedUrl,
        options: Options(
          headers: {
            'User-Agent': 'v2rayN/6.0',
            'Accept': '*/*',
          },
          receiveTimeout: const Duration(seconds: 15),
          sendTimeout: const Duration(seconds: 10),
        ),
      );

      final body = response.data ?? '';
      if (body.isEmpty) {
        throw SubscriptionException('Server returned empty response');
      }

      final lines = _decodeSubscription(body);
      if (lines.isEmpty) {
        throw SubscriptionException('No server links found in subscription');
      }

      final servers = <Server>[];
      for (final line in lines) {
        final trimmed = line.trim();
        try {
          final lower = trimmed.toLowerCase();
          if (lower.startsWith('vless://')) {
            servers.add(_vlessParser.parse(trimmed));
          } else if (lower.startsWith('vmess://')) {
            servers.add(_vmessParser.parse(trimmed));
          }
        } catch (e) {
          print('Failed to parse link: $e');
        }
      }

      if (servers.isEmpty) {
        throw SubscriptionException(
            'Subscription contained no VLESS or VMess proxy links');
      }

      return servers;
    } on SubscriptionException {
      rethrow;
    } on DioException catch (e) {
      throw SubscriptionException(_dioMessage(e));
    } catch (e) {
      throw SubscriptionException('Failed to fetch subscription: $e');
    }
  }

  /// True if [url] looks like a subscription URL (HTTP/HTTPS).
  ///
  /// Accepts standard Marzban/V2ray panel links such as:
  ///   https://vpn.k1f1.xyz/sub/<token>
  static bool isSubscriptionUrl(String url) {
    final trimmed = url.trim();
    final lower = trimmed.toLowerCase();
    return lower.startsWith('http://') || lower.startsWith('https://');
  }

  // ── Internals ───────────────────────────────────────────────────────────

  /// Tries base64 decode first; falls back to treating as plain text.
  List<String> _decodeSubscription(String body) {
    final trimmed = body.trim();

    // Attempt base64 decode (Marzban / V2rayN default)
    for (final decoder in [_decodeStandardBase64, _decodeUrlSafeBase64]) {
      try {
        final lines = decoder(trimmed);
        if (lines.any((l) => l.contains('://'))) return lines;
      } catch (_) {
        // Try the next decoder variant.
      }
    }

    // Plain text (one link per line)
    return trimmed
        .split(RegExp(r'[\r\n]+'))
        .where((l) => l.isNotEmpty)
        .toList();
  }

  List<String> _decodeStandardBase64(String body) {
    String padded = body.replaceAll('\n', '').replaceAll('\r', '');
    while (padded.length % 4 != 0) {
      padded += '=';
    }
    final decoded = utf8.decode(base64.decode(padded));
    return decoded
        .split(RegExp(r'[\r\n]+'))
        .where((l) => l.isNotEmpty)
        .toList();
  }

  List<String> _decodeUrlSafeBase64(String body) {
    String padded = body.replaceAll('\n', '').replaceAll('\r', '');
    while (padded.length % 4 != 0) {
      padded += '=';
    }
    final decoded = utf8.decode(base64Url.decode(padded));
    return decoded
        .split(RegExp(r'[\r\n]+'))
        .where((l) => l.isNotEmpty)
        .toList();
  }

  String _dioMessage(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'Connection timed out. Check server address.';
      case DioExceptionType.badResponse:
        return 'Server returned ${e.response?.statusCode}. Check your link.';
      case DioExceptionType.connectionError:
        return 'Cannot reach server. Check internet connection.';
      default:
        return 'Network error: ${e.message}';
    }
  }
}
