import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/core/olcrtc/olcrtc_connector.dart';
import 'package:vless_vpn_app/core/olcrtc/olcrtc_server_mapping.dart';
import 'package:vless_vpn_app/core/services/secure_storage_service.dart';
import 'package:vless_vpn_app/data/datasources/singbox_platform_datasource.dart';
import 'package:vless_vpn_app/models/olcrtc_config.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const _room = '1b4d3c2a-e5f6-7890-abcd-ef1234567890';
const _key =
    'aabbccddeeff00112233445566778899aabbccddeeff00112233445566778899';

String _jwt(Map<String, dynamic> payload) {
  String seg(Map<String, dynamic> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  return '${seg({'alg': 'HS256'})}.${seg(payload)}.sig';
}

/// In-memory secure storage backed by a map (no platform channel).
class _MemStorage extends SecureStorageService {
  _MemStorage(this._data)
      : super(storage: const FlutterSecureStorage());
  final Map<String, String> _data;

  @override
  Future<String?> readWbToken() async => _data['wb'];
  @override
  Future<String?> readDeviceUuid() async => _data['uuid'];
  @override
  Future<void> writeDeviceUuid(String uuid) async => _data['uuid'] = uuid;
}

class _RecordingDatasource implements SingBoxPlatformDatasource {
  bool started = false;
  @override
  Future<void> startVpn({
    required String config,
    List<String> allowedApps = const [],
    List<String> disallowedApps = const [],
    String splitMode = 'none',
    String serverName = '',
  }) async {
    started = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  OlcrtcConfig dcConfig() => const OlcrtcConfig(
        carrier: 'wbstream',
        transport: 'datachannel',
        roomId: _room,
        keyHex: _key,
      );

  test('datachannel without a valid token throws token-required', () async {
    final ds = _RecordingDatasource();
    final connector = OlcrtcConnector(
      datasource: ds,
      storage: _MemStorage({}),
    );

    await expectLater(
      connector.connect(dcConfig().toServer(id: 's1')),
      throwsA(isA<OlcrtcTokenRequiredException>()),
    );
    expect(ds.started, isFalse);
  });

  test('guest token is treated as missing for datachannel', () async {
    final ds = _RecordingDatasource();
    final token = _jwt({'guest': true});
    final connector = OlcrtcConnector(
      datasource: ds,
      storage: _MemStorage({'wb': token}),
    );

    await expectLater(
      connector.connect(dcConfig().toServer(id: 's1')),
      throwsA(isA<OlcrtcTokenRequiredException>()),
    );
  });
}
