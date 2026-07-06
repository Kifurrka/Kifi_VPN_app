import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/utils/incoming_app_link.dart';
import 'package:vless_vpn_app/core/utils/vless_parser.dart';

void main() {
  const parser = VlessParser();

  test('detects VK TURN unlock stub deep link', () {
    final uri = Uri.parse(AppConstants.vkTurnProxyUnlockDeepLinkStub);
    expect(IncomingAppLink.isVkTurnProxyUnlock(uri), isTrue);
  });

  test('extracts vk session uuid deep link', () {
    final uri = Uri.parse('${AppConstants.deepLinkScheme}://uuid/test-uuid');
    expect(IncomingAppLink.extractVkSessionUuid(uri), 'test-uuid');
  });

  test('extracts vless add deep link', () {
    final uri = Uri.parse(
      '${AppConstants.deepLinkScheme}://${AppConstants.deepLinkHost}?link=vless%3A%2F%2Fuuid%40host.com%3A443',
    );
    expect(
      IncomingAppLink.extractProxyLink(uri, parser),
      'vless://uuid@host.com:443',
    );
  });
}
