import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/olcrtc/wb_auth_response_parser.dart';
import 'package:vless_vpn_app/core/olcrtc/wb_token.dart';

/// Builds an unsigned JWT with the given payload (signature is ignored).
String jwt(Map<String, dynamic> payload) {
  String seg(Map<String, dynamic> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  return '${seg({'alg': 'HS256', 'typ': 'JWT'})}.${seg(payload)}.sig';
}

void main() {
  final future = DateTime.now().add(const Duration(hours: 1));
  final past = DateTime.now().subtract(const Duration(hours: 1));
  int exp(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;

  group('WbToken.tryDecode', () {
    test('account token (guest:false) is valid', () {
      final t = WbToken.tryDecode(jwt({'guest': false, 'exp': exp(future)}))!;
      expect(t.isGuest, isFalse);
      expect(t.isExpired, isFalse);
      expect(t.isValidAccount, isTrue);
    });

    test('guest token is rejected as account', () {
      final t = WbToken.tryDecode(jwt({'guest': true, 'exp': exp(future)}))!;
      expect(t.isGuest, isTrue);
      expect(t.isValidAccount, isFalse);
    });

    test('reads guest from metadata JSON string', () {
      final t = WbToken.tryDecode(jwt({
        'metadata': jsonEncode({'guest': false}),
        'exp': exp(future),
      }))!;
      expect(t.isGuest, isFalse);
    });

    test('reads guest from nested video grant', () {
      final t = WbToken.tryDecode(jwt({
        'video': {'guest': false},
      }))!;
      expect(t.isGuest, isFalse);
    });

    test('fails closed when no guest signal and no identity', () {
      final t = WbToken.tryDecode(jwt({'sub': 'user-1'}))!;
      expect(t.isGuest, isTrue);
      expect(t.isValidAccount, isFalse);
    });

    test('real WB auth slice (user identity, no guest/exp) is an account', () {
      // Shape observed in localStorage['wb_auth_auth_slice'].
      final t = WbToken.tryDecode(jwt({
        'iat': 1700000000,
        'user': {'id': 42},
        'client_id': 'c-1',
        'session_id': 's-1',
        'validation_key': 'vk',
        'user_registration_dt': '2020-01-01',
        'version': 1,
      }))!;
      expect(t.isGuest, isFalse);
      expect(t.isExpired, isFalse);
      expect(t.isValidAccount, isTrue);
    });

    test('expired account token is not valid', () {
      final t = WbToken.tryDecode(jwt({'guest': false, 'exp': exp(past)}))!;
      expect(t.isExpired, isTrue);
      expect(t.isValidAccount, isFalse);
    });

    test('malformed input returns null', () {
      expect(WbToken.tryDecode(''), isNull);
      expect(WbToken.tryDecode('not-a-jwt'), isNull);
    });

    test('extracts bare JWT from JSON-quoted localStorage value', () {
      final bare = jwt({'user': '42', 'client_id': 'stream'});
      final t = WbToken.tryDecode('"$bare"')!;
      expect(t.raw, bare); // no quotes leak into the Bearer header
      expect(t.isValidAccount, isTrue);
    });

    test('extracts bare JWT from a JSON-object wrapper', () {
      final bare = jwt({'user': '42', 'client_id': 'stream'});
      final wrapped = '{"token":"$bare","refreshToken":"x.y.z"}';
      final t = WbToken.tryDecode(wrapped)!;
      expect(t.raw, bare); // only the access JWT, no wrapper bytes
      expect(t.isValidAccount, isTrue);
    });
  });

  group('WbAuthResponseParser', () {
    String envelope(String url, Object body) =>
        jsonEncode({'url': url, 'body': body is String ? body : jsonEncode(body)});

    final token = jwt({'guest': false, 'exp': exp(future)});

    test('extracts accessToken from string body', () {
      final msg = envelope('https://auth-stream.wb.ru/v2/auth', {
        'accessToken': token,
      });
      expect(WbAuthResponseParser.extractFromEnvelope(msg), token);
    });

    test('extracts nested token', () {
      final msg = envelope('https://auth-stream.wb.ru/v2/auth', {
        'data': {'access_token': token},
      });
      expect(WbAuthResponseParser.extractFromEnvelope(msg), token);
    });

    test('returns null when no token key present', () {
      final msg = envelope('https://auth-stream.wb.ru/v2/auth', {'status': 'ok'});
      expect(WbAuthResponseParser.extractFromEnvelope(msg), isNull);
    });

    test('returns null on non-json body', () {
      final msg = jsonEncode({'url': 'x', 'body': 'plain text'});
      expect(WbAuthResponseParser.extractFromEnvelope(msg), isNull);
    });
  });
}
