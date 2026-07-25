import 'dart:convert';

/// Extracts a WB access token from an intercepted `auth-stream.wb.ru` response.
///
/// The WebView forwards messages shaped `{"url": ..., "body": <string|json>}`;
/// this parser digs the JWT out of the body regardless of the exact envelope
/// key WB uses (accessToken / access_token / token / roomToken), including one
/// level of nesting (e.g. `{data: {accessToken: ...}}`).
class WbAuthResponseParser {
  const WbAuthResponseParser._();

  static const _tokenKeys = ['accessToken', 'access_token', 'token', 'roomToken'];

  /// Parses the channel message envelope and returns a JWT-looking token, or
  /// null when the body carries none.
  static String? extractFromEnvelope(String rawMessage) {
    dynamic envelope;
    try {
      envelope = jsonDecode(rawMessage);
    } catch (_) {
      return null;
    }
    if (envelope is! Map) return null;

    final body = envelope['body'];
    dynamic json;
    if (body is String && body.isNotEmpty) {
      try {
        json = jsonDecode(body);
      } catch (_) {
        return null;
      }
    } else {
      json = body;
    }
    return findToken(json);
  }

  /// Finds a JWT-looking string under known keys, recursing into nested maps.
  static String? findToken(dynamic json) {
    if (json is! Map) return null;
    for (final key in _tokenKeys) {
      final value = json[key];
      if (value is String && _looksLikeJwt(value)) return value;
    }
    for (final value in json.values) {
      if (value is Map) {
        final nested = findToken(value);
        if (nested != null) return nested;
      }
    }
    return null;
  }

  static bool _looksLikeJwt(String value) => value.split('.').length >= 2;
}
