import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/core/utils/proxy_link_parser.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

/// Result of parsing a subscription body.
class SubscriptionParseResult {
  final List<Server> servers;
  final int unknownSkipped;
  final int parseFailed;

  const SubscriptionParseResult({
    required this.servers,
    this.unknownSkipped = 0,
    this.parseFailed = 0,
  });

  int get totalSkipped => unknownSkipped + parseFailed;
}

/// Fetches a Marzban/V2ray subscription URL and returns parsed [Server]s.
class SubscriptionFetcher {
  static const int maxBodyBytes = 10 * 1024 * 1024;

  final Dio _dio;
  final ProxyLinkParser _linkParser;

  SubscriptionFetcher({
    Dio? dio,
    ProxyLinkParser? linkParser,
  })  : _dio = dio ?? Dio(),
        _linkParser = linkParser ?? const ProxyLinkParser();

  /// Fetches the subscription URL and returns all parseable [Server]s.
  Future<List<Server>> fetch(String url) async {
    final result = await fetchWithStats(url);
    if (result.servers.isEmpty) {
      throw SubscriptionException(
        'Subscription contained no supported proxy links',
      );
    }
    return result.servers;
  }

  /// Fetches with skip statistics for UI reporting.
  Future<SubscriptionParseResult> fetchWithStats(String url) async {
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
      if (utf8.encode(body).length > maxBodyBytes) {
        throw SubscriptionException('Subscription response too large');
      }

      final lines = _decodeSubscription(body);
      if (lines.isEmpty) {
        throw SubscriptionException('No server links found in subscription');
      }

      return _parseLines(lines);
    } on SubscriptionException {
      rethrow;
    } on DioException catch (e) {
      throw SubscriptionException(_dioMessage(e));
    } catch (e) {
      throw SubscriptionException('Failed to fetch subscription: $e');
    }
  }

  /// Parses raw subscription [content] (base64 or plain, one proxy link per
  /// line) into servers — no network. Used for inline `subscription_content_
  /// base64` payloads from the account / bootstrap endpoints.
  SubscriptionParseResult parseContent(String content) {
    final lines = _decodeSubscription(content.trim());
    return _parseLines(lines);
  }

  SubscriptionParseResult _parseLines(List<String> lines) {
    final servers = <Server>[];
    var unknownSkipped = 0;
    var parseFailed = 0;

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || !trimmed.contains('://')) continue;

      if (!_linkParser.isSupportedScheme(trimmed)) {
        unknownSkipped++;
        continue;
      }

      try {
        servers.add(_linkParser.parseLink(trimmed));
      } catch (e) {
        parseFailed++;
        print('Failed to parse link: $e');
      }
    }

    return SubscriptionParseResult(
      servers: servers,
      unknownSkipped: unknownSkipped,
      parseFailed: parseFailed,
    );
  }

  static bool isSubscriptionUrl(String url) {
    final trimmed = url.trim();
    final lower = trimmed.toLowerCase();
    return lower.startsWith('http://') || lower.startsWith('https://');
  }

  List<String> _decodeSubscription(String body) {
    final trimmed = body.trim();

    for (final decoder in [_decodeStandardBase64, _decodeUrlSafeBase64]) {
      try {
        final lines = decoder(trimmed);
        if (lines.any((l) => l.contains('://'))) return lines;
      } catch (_) {}
    }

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
