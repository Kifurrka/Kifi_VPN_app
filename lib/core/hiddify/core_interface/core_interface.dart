import 'package:vless_vpn_app/core/hiddify/generated/v2/hcore/hcore_service.pbgrpc.dart';

class CoreInterface {
  late CoreClient fgClient;
  late CoreClient bgClient;

  Future<String> setup(
    String baseDir,
    String workingDir,
    String tempDir,
    bool debug,
  ) async {
    return '';
  }

  Future<bool> stop() async => false;

  bool isSingleChannel() => fgClient == bgClient;

  bool isInitialized() {
    try {
      bgClient;
      return true;
    } catch (_) {
      return false;
    }
  }
}
