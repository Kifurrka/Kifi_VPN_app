import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/models/olcrtc_config.dart';

/// Parses `olcrtc://` links issued by the Telegram bot.
///
/// Format:
///   olcrtc://<carrier>?<transport>@<room-uuid>#<64hex>$<mimo>
///
/// The layout is intentionally non-URL-standard (transport sits in the query
/// slot, the room after `@`, and the key/mimo in the fragment), so we parse it
/// by hand rather than through [Uri].
class OlcrtcLinkParser {
  const OlcrtcLinkParser();

  static const _schemePrefix = '${AppConstants.olcrtcScheme}://';

  static bool isOlcrtcLink(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return false;
    return trimmed.toLowerCase().startsWith(_schemePrefix);
  }

  OlcrtcConfig parse(String rawLink) {
    final trimmed = rawLink.trim();
    if (!isOlcrtcLink(trimmed)) {
      throw const InvalidLinkException('Link must start with $_schemePrefix');
    }

    // Strip the scheme (case-insensitive prefix, exact-length body).
    final body = trimmed.substring(_schemePrefix.length);
    if (body.isEmpty) {
      throw const InvalidLinkException('Empty olcrtc link body');
    }

    // Split the fragment (key + optional mimo) from the authority.
    final hashIndex = body.indexOf('#');
    if (hashIndex < 0) {
      throw const InvalidLinkException('Missing "#<keyHex>" fragment');
    }
    final authority = body.substring(0, hashIndex);
    final fragment = body.substring(hashIndex + 1);

    // authority: <carrier>?<transport>@<room-uuid>
    final atIndex = authority.indexOf('@');
    if (atIndex < 0) {
      throw const InvalidLinkException('Missing "@<room>" in olcrtc link');
    }
    final carrierTransport = authority.substring(0, atIndex);
    final roomId = authority.substring(atIndex + 1).trim();
    if (roomId.isEmpty) {
      throw const InvalidLinkException('Empty room id');
    }

    // carrier?transport (transport optional)
    String carrier;
    String transport;
    final qIndex = carrierTransport.indexOf('?');
    if (qIndex < 0) {
      carrier = carrierTransport.trim();
      transport = AppConstants.olcrtcDefaultTransport;
    } else {
      carrier = carrierTransport.substring(0, qIndex).trim();
      transport = carrierTransport.substring(qIndex + 1).trim();
    }
    if (carrier.isEmpty) {
      carrier = AppConstants.olcrtcDefaultCarrier;
    }

    // Transport may carry inline params: `vp8channel<vp8-fps=30&vp8-batch=64>`.
    var vp8Fps = 0;
    var vp8Batch = 0;
    final ltIndex = transport.indexOf('<');
    if (ltIndex >= 0) {
      final params = transport
          .substring(ltIndex + 1)
          .replaceAll('>', '')
          .trim();
      transport = transport.substring(0, ltIndex).trim();
      for (final pair in params.split('&')) {
        final kv = pair.split('=');
        if (kv.length != 2) continue;
        final key = kv[0].trim().toLowerCase();
        final value = int.tryParse(kv[1].trim());
        if (value == null) continue;
        if (key == 'vp8-fps' || key == 'fps') vp8Fps = value;
        if (key == 'vp8-batch' || key == 'batch') vp8Batch = value;
      }
    }
    transport = _normalizeTransport(transport);

    // fragment: <64hex>[$<comment>]. Per docs/uri.md the `$` tail (historically
    // called MIMO) is a free-form UI comment and is NOT passed to the engine —
    // we surface it as the profile name.
    var keyHex = fragment;
    String? name;
    final dollarIndex = fragment.indexOf(r'$');
    if (dollarIndex >= 0) {
      keyHex = fragment.substring(0, dollarIndex).trim();
      final tail = fragment.substring(dollarIndex + 1).trim();
      if (tail.isNotEmpty) name = tail;
    }
    keyHex = keyHex.trim();
    if (!_isValidKeyHex(keyHex)) {
      throw const InvalidLinkException(
        'keyHex must be exactly 64 hexadecimal characters',
      );
    }

    return OlcrtcConfig(
      carrier: carrier,
      transport: transport,
      roomId: roomId,
      keyHex: keyHex.toLowerCase(),
      vp8Fps: vp8Fps,
      vp8Batch: vp8Batch,
      profileName: name ?? _profileNameFor(carrier, transport),
    );
  }

  static String _normalizeTransport(String value) {
    switch (value.toLowerCase().trim()) {
      case 'datachannel':
      case 'data':
      case 'dc':
        return 'datachannel';
      case 'vp8channel':
      case 'vp8':
        return 'vp8channel';
      case '':
        return AppConstants.olcrtcDefaultTransport;
      default:
        throw InvalidLinkException('Unknown transport "$value"');
    }
  }

  static bool _isValidKeyHex(String value) {
    if (value.length != 64) return false;
    return RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(value);
  }

  static String _profileNameFor(String carrier, String transport) {
    final t = transport == 'datachannel' ? 'DC' : 'VP8';
    return 'olcRTC ($carrier · $t)';
  }
}
