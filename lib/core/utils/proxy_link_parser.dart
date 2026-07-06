import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/core/utils/hysteria2_parser.dart';
import 'package:vless_vpn_app/core/utils/trojan_parser.dart';
import 'package:vless_vpn_app/core/utils/tuic_parser.dart';
import 'package:vless_vpn_app/core/utils/vless_parser.dart';
import 'package:vless_vpn_app/core/utils/vmess_parser.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';

enum ParseSkipReason {
  unknownScheme,
}

/// Routes proxy links to protocol-specific parsers.
class ProxyLinkParser {
  final VlessParser _vlessParser;
  final VmessParser _vmessParser;
  final Hysteria2Parser _hysteria2Parser;
  final TrojanParser _trojanParser;
  final TuicParser _tuicParser;

  const ProxyLinkParser({
    VlessParser vlessParser = const VlessParser(),
    VmessParser vmessParser = const VmessParser(),
    Hysteria2Parser hysteria2Parser = const Hysteria2Parser(),
    TrojanParser trojanParser = const TrojanParser(),
    TuicParser tuicParser = const TuicParser(),
  })  : _vlessParser = vlessParser,
        _vmessParser = vmessParser,
        _hysteria2Parser = hysteria2Parser,
        _trojanParser = trojanParser,
        _tuicParser = tuicParser;

  bool isSupportedScheme(String line) {
    final trimmed = line.trim().toLowerCase();
    return trimmed.startsWith('vless://') ||
        trimmed.startsWith('vmess://') ||
        trimmed.startsWith('hy2://') ||
        trimmed.startsWith('hysteria2://') ||
        trimmed.startsWith('trojan://') ||
        trimmed.startsWith('tuic://');
  }

  ParseSkipReason? skipReason(String line) => null;

  Server parseLink(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) {
      throw const InvalidLinkException('Empty proxy link');
    }

    final lower = trimmed.toLowerCase();
    if (lower.startsWith('vless://')) {
      return _vlessParser.parse(trimmed);
    }
    if (lower.startsWith('vmess://')) {
      return _vmessParser.parse(trimmed);
    }
    if (lower.startsWith('hy2://') || lower.startsWith('hysteria2://')) {
      return _hysteria2Parser.parse(trimmed);
    }
    if (lower.startsWith('trojan://')) {
      return _trojanParser.parse(trimmed);
    }
    if (lower.startsWith('tuic://')) {
      return _tuicParser.parse(trimmed);
    }

    throw InvalidLinkException('Unsupported proxy scheme: $trimmed');
  }
}
