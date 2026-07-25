import 'package:vless_vpn_app/core/constants/app_constants.dart';

/// A parsed olcRTC connection, produced from an `olcrtc://` link issued by the
/// Telegram bot and consumed by the olcRTC engine wrapper (see OlcrtcService).
///
/// Link format:
///   olcrtc://<carrier>?<transport>@<room-uuid>#<64hex>$<mimo>
/// e.g.
///   olcrtc://wbstream?datachannel@1b4d…-uuid#ab12…64hex$4
class OlcrtcConfig {
  /// Carrier name understood by the engine (e.g. `wbstream`).
  final String carrier;

  /// Transport: `datachannel` or `vp8channel`.
  final String transport;

  /// Carrier-specific room id (UUID for wbstream).
  final String roomId;

  /// 64-char hex encryption key.
  final String keyHex;

  /// Optional MIMO / stream-count hint (0 when absent).
  final int mimo;

  /// vp8channel frames-per-second (0 = engine default).
  final int vp8Fps;

  /// vp8channel batch size (0 = engine default).
  final int vp8Batch;

  /// Human-readable profile name (from the link fragment name, if any).
  final String profileName;

  const OlcrtcConfig({
    required this.carrier,
    required this.transport,
    required this.roomId,
    required this.keyHex,
    this.mimo = 0,
    this.vp8Fps = 0,
    this.vp8Batch = 0,
    this.profileName = 'olcRTC',
  });

  /// True when this transport requires an authenticated (non-guest) WB token.
  bool get requiresWbToken => transport == 'datachannel';

  OlcrtcConfig copyWith({
    String? carrier,
    String? transport,
    String? roomId,
    String? keyHex,
    int? mimo,
    int? vp8Fps,
    int? vp8Batch,
    String? profileName,
  }) {
    return OlcrtcConfig(
      carrier: carrier ?? this.carrier,
      transport: transport ?? this.transport,
      roomId: roomId ?? this.roomId,
      keyHex: keyHex ?? this.keyHex,
      mimo: mimo ?? this.mimo,
      // Preserve vp8 tuning — dropping it forced the engine onto its low
      // default bitrate, which showed up as very slow throughput.
      vp8Fps: vp8Fps ?? this.vp8Fps,
      vp8Batch: vp8Batch ?? this.vp8Batch,
      profileName: profileName ?? this.profileName,
    );
  }

  Map<String, dynamic> toJson() => {
        'carrier': carrier,
        'transport': transport,
        'room_id': roomId,
        'key_hex': keyHex,
        'mimo': mimo,
        'profile_name': profileName,
      };

  factory OlcrtcConfig.fromJson(Map<String, dynamic> json) => OlcrtcConfig(
        carrier: (json['carrier'] as String?) ??
            AppConstants.olcrtcDefaultCarrier,
        transport: (json['transport'] as String?) ??
            AppConstants.olcrtcDefaultTransport,
        roomId: (json['room_id'] as String?) ?? '',
        keyHex: (json['key_hex'] as String?) ?? '',
        mimo: (json['mimo'] as num?)?.toInt() ?? 0,
        profileName: (json['profile_name'] as String?) ?? 'olcRTC',
      );

  @override
  String toString() =>
      'OlcrtcConfig(carrier: $carrier, transport: $transport, '
      'room: $roomId, mimo: $mimo, name: $profileName)';
}
