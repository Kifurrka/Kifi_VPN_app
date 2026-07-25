import 'dart:convert';

/// A decoded WB (wbstream) account token used by olcRTC's datachannel transport.
///
/// The token is a JWT. datachannel requires an **authenticated** account
/// (`guest == false`), so callers must check [isGuest] before use. Never log the
/// raw token — it is PII (tied to the user's phone number).
class WbToken {
  const WbToken({
    required this.raw,
    required this.isGuest,
    this.expiresAt,
  });

  final String raw;
  final bool isGuest;
  final DateTime? expiresAt;

  bool get isExpired {
    final exp = expiresAt;
    if (exp == null) return false;
    return DateTime.now().isAfter(exp);
  }

  /// True when this token is usable for datachannel right now.
  bool get isValidAccount => !isGuest && !isExpired && raw.isNotEmpty;

  /// Decodes [raw] as a JWT and extracts the guest flag and expiry.
  ///
  /// The guest flag is read from a top-level `guest` claim or from a
  /// `metadata` claim (LiveKit-style; a JSON string or object containing
  /// `guest`). When nothing indicates otherwise the token is treated as guest
  /// (fail-closed), so a malformed token never masquerades as an account.
  static WbToken? tryDecode(String raw) {
    final token = _extractJwt(raw);
    if (token.isEmpty) return null;

    final payload = _decodeJwtPayload(token);
    if (payload == null) return null;

    return WbToken(
      raw: token,
      isGuest: _readGuest(payload),
      expiresAt: _readExpiry(payload),
    );
  }

  /// Regex matching a compact JWT (three base64url segments starting `eyJ`).
  static final _jwtPattern =
      RegExp(r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+');

  /// Extracts the bare JWT from a raw storage value. WB stores it wrapped —
  /// as a JSON-quoted string (`"eyJ…"`) or inside a JSON object
  /// (`{"token":"eyJ…"}`) — and any wrapping bytes must not reach the
  /// `Authorization: Bearer` header or the server returns 401. Pulling the
  /// `eyJ…` token out by pattern handles every wrapping.
  static String _extractJwt(String raw) {
    final t = raw.trim();
    final m = _jwtPattern.firstMatch(t);
    if (m != null) return m.group(0)!;
    // Fallback: strip surrounding quotes if the pattern did not match.
    if (t.length >= 2 && t.startsWith('"') && t.endsWith('"')) {
      return t.substring(1, t.length - 1).trim();
    }
    return t;
  }

  static Map<String, dynamic>? _decodeJwtPayload(String token) {
    final parts = token.split('.');
    if (parts.length < 2) return null;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final decoded = utf8.decode(base64Url.decode(normalized));
      final json = jsonDecode(decoded);
      return json is Map<String, dynamic> ? json : null;
    } catch (_) {
      return null;
    }
  }

  static bool _readGuest(Map<String, dynamic> payload) {
    final explicit = _explicitGuest(payload);
    if (explicit != null) return explicit;

    // Real WB auth tokens (localStorage `wb_auth_auth_slice`) carry no `guest`
    // claim. A signed-in account is distinguished by a user identity
    // (`user` / `user_registration_dt`); anonymous/guest tokens lack it.
    if (_hasAccountIdentity(payload)) return false;

    // No explicit flag and no identity → fail closed (treat as guest).
    return true;
  }

  /// Reads an explicit guest flag if the token carries one, else null.
  static bool? _explicitGuest(Map<String, dynamic> payload) {
    final top = payload['guest'];
    if (top is bool) return top;

    final metaMap = _asMap(payload['metadata']);
    if (metaMap != null && metaMap['guest'] is bool) {
      return metaMap['guest'] as bool;
    }

    // LiveKit video-grant style: some issuers nest under `video`.
    final video = _asMap(payload['video']);
    if (video != null && video['guest'] is bool) {
      return video['guest'] as bool;
    }
    return null;
  }

  static bool _hasAccountIdentity(Map<String, dynamic> payload) {
    bool present(Object? v) =>
        v != null && !(v is String && v.trim().isEmpty);
    if (present(payload['user']) || present(payload['user_registration_dt'])) {
      return true;
    }
    // Fallback: a real session pairs a client id with a session id.
    return present(payload['client_id']) && present(payload['session_id']);
  }

  static DateTime? _readExpiry(Map<String, dynamic> payload) {
    final exp = payload['exp'];
    if (exp is num) {
      return DateTime.fromMillisecondsSinceEpoch(exp.toInt() * 1000);
    }
    return null;
  }

  static Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is String && value.isNotEmpty) {
      try {
        final parsed = jsonDecode(value);
        return parsed is Map<String, dynamic> ? parsed : null;
      } catch (_) {
        return null;
      }
    }
    return null;
  }
}
