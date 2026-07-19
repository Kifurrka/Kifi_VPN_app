import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/core/services/secure_storage_service.dart';
import 'package:vless_vpn_app/data/datasources/account_remote_datasource.dart';
import 'package:vless_vpn_app/domain/entities/account.dart';

class _MockSecureStorage extends Mock implements SecureStorageService {}

/// Canned-response adapter that records the last request for assertions.
class _FakeAdapter implements HttpClientAdapter {
  int status;
  Object? body;
  RequestOptions? lastRequest;

  _FakeAdapter({this.status = 200, this.body});

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastRequest = options;
    final text = body == null ? '' : jsonEncode(body);
    return ResponseBody.fromString(
      text,
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _MockSecureStorage storage;
  late _FakeAdapter adapter;
  late Dio dio;
  late AccountRemoteDatasource ds;

  setUp(() {
    storage = _MockSecureStorage();
    adapter = _FakeAdapter();
    dio = Dio(BaseOptions(
      baseUrl: 'https://example.test/api',
      validateStatus: (c) => c != null && c < 500,
    ));
    dio.httpClientAdapter = adapter;
    ds = AccountRemoteDatasource(dio: dio, secureStorage: storage);

    when(() => storage.readDeviceSecret())
        .thenAnswer((_) async => 'sk_test_123');
    when(() => storage.readDeviceUuid()).thenAnswer((_) async => 'uuid-1');
    when(() => storage.writeDeviceSecret(any())).thenAnswer((_) async {});
    when(() => storage.writeDeviceUuid(any())).thenAnswer((_) async {});
    when(() => storage.clear()).thenAnswer((_) async {});
  });

  test('initDevice persists the returned secret and uuid', () async {
    when(() => storage.readDeviceSecret()).thenAnswer((_) async => null);
    when(() => storage.readDeviceUuid()).thenAnswer((_) async => null);
    adapter
      ..status = 200
      ..body = {'device_uuid': 'new-uuid', 'device_secret': 'sk_new'};

    final init = await ds.initDevice();

    expect(init.deviceUuid, 'new-uuid');
    expect(init.deviceSecret, 'sk_new');
    verify(() => storage.writeDeviceSecret('sk_new')).called(1);
    verify(() => storage.writeDeviceUuid('new-uuid')).called(1);
    // init must NOT send a Bearer header.
    expect(
      adapter.lastRequest!.headers.containsKey('Authorization'),
      isFalse,
    );
  });

  test('authed requests send the Bearer secret', () async {
    adapter
      ..status = 200
      ..body = {
        'device_uuid': 'uuid-1',
        'linked': true,
        'account_id': 'acc-1',
      };

    await ds.getStatus();

    expect(
      adapter.lastRequest!.headers['Authorization'],
      'Bearer sk_test_123',
    );
  });

  test('401 clears the stored secret and throws Unauthorized', () async {
    adapter
      ..status = 401
      ..body = {'error': 'bad secret'};

    await expectLater(
      ds.getStatus(),
      throwsA(isA<DeviceUnauthorizedException>()),
    );
    verify(() => storage.clear()).called(1);
  });

  test('409 on /account throws DeviceNotLinked', () async {
    adapter
      ..status = 409
      ..body = {'error': 'not linked'};

    await expectLater(
      ds.getAccount(),
      throwsA(isA<DeviceNotLinkedException>()),
    );
  });

  test('getAccount parses subscriptions', () async {
    adapter
      ..status = 200
      ..body = {
        'account_id': 'acc-1',
        'is_anonymous': false,
        'telegram': {'id': 5, 'username': 'bob', 'full_name': 'Bob B'},
        'subscriptions': [
          {
            'id': 'sub-1',
            'service_name': 'KIFI',
            'status': 'active',
            'expires_at': null,
            'data_limit_bytes': null,
            'used_traffic_bytes': 1024,
            'import_url': 'https://sub.example/abc',
            'tariff_name': 'Год',
          },
        ],
      };

    final account = await ds.getAccount();

    expect(account.accountId, 'acc-1');
    expect(account.telegram?.displayName, 'Bob B');
    expect(account.subscriptions, hasLength(1));
    final sub = account.subscriptions.first;
    expect(sub.status, AccountSubscriptionStatus.active);
    expect(sub.isUnlimitedData, isTrue);
    expect(sub.usedTrafficBytes, 1024);
    expect(sub.importUrl, 'https://sub.example/abc');
  });

  test('startLink parses the deep link payload', () async {
    adapter
      ..status = 200
      ..body = {
        'link_code': 'abc123',
        'deeplink': 'tg://resolve?domain=kifivpnbot&start=abc123',
        'web_fallback': 'https://t.me/kifivpnbot?start=abc123',
        'expires_at': '2030-01-01T00:00:00Z',
      };

    final link = await ds.startLink();

    expect(link.linkCode, 'abc123');
    expect(link.deeplink, contains('tg://resolve'));
    expect(link.webFallback, contains('t.me'));
    expect(link.isExpired, isFalse);
  });
}
