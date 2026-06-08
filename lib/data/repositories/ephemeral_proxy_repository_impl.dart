import 'package:vless_vpn_app/data/datasources/singbox_platform_datasource.dart';
import 'package:vless_vpn_app/domain/repositories/ephemeral_proxy_repository.dart';

class EphemeralProxyRepositoryImpl implements EphemeralProxyRepository {
  final SingBoxPlatformDatasource _datasource;

  const EphemeralProxyRepositoryImpl(this._datasource);

  @override
  Future<bool> get isVpnActive => _datasource.isVpnActiveForProbe();

  @override
  Future<void> applyConfig({required String configJson}) =>
      _datasource.applyEphemeralProxy(configJson: configJson);

  @override
  Future<void> stop() => _datasource.stopEphemeralProxy();

  @override
  Future<Map<String, int?>> measureAllUrlTestDelays({
    required String groupTag,
    required List<String> outboundTags,
    Duration timeout = const Duration(seconds: 30),
  }) =>
      _datasource.urlTestAllDelays(
        groupTag: groupTag,
        outboundTags: outboundTags,
        timeout: timeout,
      );
}
