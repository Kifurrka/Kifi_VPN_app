import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/utils/app_log.dart';
import 'package:vless_vpn_app/domain/entities/server.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/models/tunnel_config.dart';
import 'package:vless_vpn_app/services/tunnel_config_storage.dart';

/// Thrown when the user cancels an in-flight VK TURN connect flow.
class VkTurnConnectAborted implements Exception {
  const VkTurnConnectAborted();
}

/// Android bridge to vk-turn-proxy Go client (c-shared).
class VkTurnProxyService {
  VkTurnProxyService._();

  static final VkTurnProxyService instance = VkTurnProxyService._();

  static const _methodChannel =
      MethodChannel(AppConstants.vkTurnProxyChannelName);
  static const _eventChannel =
      EventChannel(AppConstants.vkTurnProxyEventChannelName);

  StreamSubscription<dynamic>? _statusSub;
  VkTurnProxyStatus _status = VkTurnProxyStatus.idle;
  final _statusController = StreamController<VkTurnProxyStatus>.broadcast();
  final _captchaDismissedController = StreamController<void>.broadcast();

  Stream<VkTurnProxyStatus> get statusStream => _statusController.stream;
  Stream<void> get captchaDismissedStream => _captchaDismissedController.stream;
  VkTurnProxyStatus get status => _status;
  List<String> get turnBypassIps =>
      _turnBypassOverride ?? _status.turnIps;
  bool _captchaPresentationEnabled = false;
  bool get captchaPresentationEnabled => _captchaPresentationEnabled;

  int _connectSessionCounter = 0;
  int? _activeConnectSession;
  bool _pendingNotificationConnect = false;
  final _notificationConnectController = StreamController<void>.broadcast();
  final _networkRestartController = StreamController<void>.broadcast();
  List<String>? _turnBypassOverride;

  /// True while [TunnelConfigCard] connect flow is in progress.
  bool get isUserConnectInProgress => _activeConnectSession != null;

  Stream<void> get notificationConnectRequests =>
      _notificationConnectController.stream;

  Stream<void> get networkRestartRequests => _networkRestartController.stream;

  /// Notification "Connect" should start VK TURN when that was the last profile.
  static bool shouldConnectVkTurnFromNotification({
    required String? selectedServerId,
    required bool hasVkProfile,
    required bool vkTurnUnlocked,
  }) {
    return selectedServerId == AppConstants.vkTurnProxyServerId &&
        hasVkProfile &&
        vkTurnUnlocked;
  }

  void requestNotificationConnect() {
    _pendingNotificationConnect = true;
    _notificationConnectController.add(null);
  }

  bool takePendingNotificationConnect() {
    final pending = _pendingNotificationConnect;
    _pendingNotificationConnect = false;
    return pending;
  }

  /// Go bridge is running (including pre-VPN phases and captcha wait).
  bool get isBridgeActive {
    if (!Platform.isAndroid) return false;
    final state = _status.state;
    if (state == 'idle' || state == 'error') return false;
    if (state.isEmpty && !_status.captchaRequired) return false;
    return true;
  }

  String get bridgeListenAddr => _status.listenAddr.isNotEmpty
      ? _status.listenAddr
      : AppConstants.vkTurnListenAddrRange;

  /// VPN leg of VK TURN is up (or connecting as VK synthetic server).
  bool isVkTurnVpnLive({
    required VpnConnectionStatus vpnStatus,
    required Server? currentServer,
  }) {
    final connecting = vpnStatus == VpnConnectionStatus.connecting;
    final connected = vpnStatus == VpnConnectionStatus.connected;
    if (!connected && !connecting) return false;

    if (currentServer?.isVkTurnTunnel == true) return true;

    if (!connected || !isBridgeActive) return false;
    final s = _status;
    return s.ready || s.state == 'running' || s.readyStreams >= 1;
  }

  void setCaptchaPresentationEnabled(bool enabled) {
    _captchaPresentationEnabled = enabled;
  }

  /// User closed captcha WebView without submitting a token.
  void notifyCaptchaSheetDismissed() {
    if (!_captchaDismissedController.isClosed) {
      _captchaDismissedController.add(null);
    }
  }

  /// Starts a user-initiated VK TURN connect session (Nodes screen).
  int beginConnectSession() {
    _connectSessionCounter++;
    _activeConnectSession = _connectSessionCounter;
    _captchaPresentationEnabled = true;
    return _connectSessionCounter;
  }

  /// Invalidates in-flight connect; stops captcha UI/notifications.
  void cancelConnectSession() {
    _connectSessionCounter++;
    _activeConnectSession = null;
    _captchaPresentationEnabled = false;
  }

  bool isConnectSessionActive(int session) =>
      _activeConnectSession != null && session == _activeConnectSession;

  void finishConnectSession({required bool keepCaptchaPresentation}) {
    _activeConnectSession = null;
    _captchaPresentationEnabled = keepCaptchaPresentation;
  }

  /// User cancel / external disconnect while connect or bridge is active.
  Future<void> abortConnectFlow() async {
    cancelConnectSession();
    if (isBridgeActive) {
      try {
        await stop();
      } catch (_) {
        appLog('VkTurnProxyService', 'abortConnectFlow stop failed');
      }
    }
  }

  /// Maps raw Go/bridge errors to user-facing Russian messages.
  static String formatUserError(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('сбой маскировки') ||
        lower.contains('timeout waiting for stream 0') ||
        lower.contains('stream 0 did not become ready') ||
        lower.contains('failed to connect to turn') ||
        lower.contains('failed to allocate') ||
        lower.contains('dns resolution failed')) {
      return turnMaskingFailureMessage;
    }
    return raw;
  }

  static const turnMaskingFailureMessage =
      'Сбой маскировки. TURN-сервер недоступен. Проверьте интернет или попробуйте позже.';

  Future<void> init() async {
    await TunnelConfigStorage.instance.ensureLegacyMigration();
    if (!Platform.isAndroid) return;
    await _statusSub?.cancel();
    _statusSub = _eventChannel.receiveBroadcastStream().listen(
      (event) {
        if (event is! String) return;
        try {
          final map = jsonDecode(event) as Map<String, dynamic>;
          if (map['event'] == 'network_restart') {
            _networkRestartController.add(null);
            return;
          }
          _status = VkTurnProxyStatus.fromJson(map);
          _statusController.add(_status);
        } catch (e) {
          appLog('VkTurnProxyService', 'status parse error: $e');
        }
      },
      onError: (Object e) {
        appLog('VkTurnProxyService', 'status stream error: $e');
      },
    );
  }

  Future<void> start(TunnelConfig config) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('VK TURN proxy is Android-only');
    }

    final effective = config.forConnect();
    final streamCount = effective.streamCount.clamp(
      1,
      AppConstants.vkTurnProxyMaxStreams,
    );
    var sessionUuid = effective.sessionUuid.trim();
    if (sessionUuid.isEmpty) {
      sessionUuid = const Uuid().v4();
      await TunnelConfigStorage.instance.saveSessionUuid(sessionUuid);
    }

    await _methodChannel.invokeMethod<void>('stop');
    _status = VkTurnProxyStatus.idle;
    _statusController.add(_status);
    await Future<void>.delayed(const Duration(milliseconds: 900));

    await _methodChannel.invokeMethod<void>('start', {
      'vkLink': effective.vkCallLink,
      'peerAddr': effective.peerAddr,
      'sessionId': sessionUuid.replaceAll('-', ''),
      'listenAddr': AppConstants.vkTurnProxyListenAddr,
      'listenBasePort': AppConstants.vkTurnListenBasePort,
      'parallelTunnels': AppConstants.vkTurnHubListenPorts,
      'turnHost': effective.turnHostOverride,
      'turnPort': effective.turnPortOverride,
      'streamCount': streamCount,
      'useWb': effective.useWb,
      'useUdp': effective.turnUdp,
      'noDtls': effective.bridgeNoDtls,
      'v1': effective.bridgeV1,
      'manualCaptcha': effective.manualCaptcha,
      'debug': effective.debug,
    });
  }

  void setTurnBypassOverride(List<String> ips) {
    _turnBypassOverride = List<String>.from(ips);
  }

  void clearTurnBypassOverride() {
    _turnBypassOverride = null;
  }

  /// Re-binds [VpnService.protect] on the running bridge without stopping TURN.
  Future<void> reattachVpnProtect() async {
    if (!Platform.isAndroid) return;
    await _methodChannel.invokeMethod<void>('reattachVpnProtect');
  }

  /// Restarts the Go bridge after [SingBoxVpnService] registered [VpnService].
  ///
  /// TURN started before the VPN tunnel cannot call `VpnService.protect()` on its
  /// sockets (JNI logs "vpn service not set"). Once the TUN is up, Android routes
  /// unprotected app sockets through the tunnel and the TURN relay to the VPS dies
  /// while WireGuard to 127.0.0.1:9000 may still look "up".
  Future<void> restartAfterVpnUp(TunnelConfig config) => start(config);

  Future<void> stop() async {
    if (!Platform.isAndroid) return;
    if (_activeConnectSession == null) {
      _captchaPresentationEnabled = false;
    }
    try {
      await _methodChannel
          .invokeMethod<void>('stop')
          .timeout(const Duration(seconds: 6));
    } on TimeoutException {
      appLog('VkTurnProxyService', 'stop timed out after 6s');
    }
    _status = VkTurnProxyStatus.idle;
    _statusController.add(_status);
  }

  Future<void> enableNetworkMonitoring() async {
    if (!Platform.isAndroid) return;
    await _methodChannel.invokeMethod<void>('enableNetworkMonitoring');
  }

  Future<bool> submitCaptchaToken(String token) async {
    if (!Platform.isAndroid) return false;
    try {
      await _methodChannel.invokeMethod<void>('submitCaptchaToken', {
        'token': token,
      });
      return true;
    } on PlatformException catch (e) {
      appLog('VkTurnProxyService', 'submitCaptchaToken failed: ${e.message}');
      return false;
    }
  }

  Future<VkTurnProxyStatus> getStatus() async {
    if (!Platform.isAndroid) return VkTurnProxyStatus.idle;
    final jsonStr =
        await _methodChannel.invokeMethod<String>('getStatus') ?? '{}';
    final map = jsonDecode(jsonStr) as Map<String, dynamic>;
    _status = VkTurnProxyStatus.fromJson(map);
    return _status;
  }

  /// Waits until the Go bridge bound its UDP relay.
  Future<void> waitUntilUdpListen({
    Duration timeout = const Duration(seconds: 30),
    void Function(VkTurnProxyStatus status)? onProgress,
    bool Function()? shouldAbort,
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      if (shouldAbort?.call() == true) {
        throw const VkTurnConnectAborted();
      }
      final current = await getStatus();
      onProgress?.call(current);
      appLog(
        'VkTurnProxyService',
        'udp_listen wait: state=${current.state} phase=${current.phase} '
        'listen=${current.listenAddr}',
      );

      if (current.state == 'error') {
        throw StateError(formatUserError(
          current.lastError.isNotEmpty
              ? current.lastError
              : 'VK TURN proxy failed',
        ));
      }

      if (current.listenAddr.isNotEmpty) {
        appLog(
          'VkTurnProxyService',
          'UDP relay ready on ${current.listenAddr}',
        );
        return;
      }

      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    throw TimeoutException(
      'VK TURN UDP relay did not bind (${_status.listenAddr})',
      timeout,
    );
  }

  /// Waits until stream 0 has DTLS+TURN relay ready (handshake path is live).
  /// Additional streams (1..N) continue connecting in the Go hub asynchronously.
  Future<void> waitUntilStream0Ready({
    Duration timeout = const Duration(minutes: 3),
    void Function(VkTurnProxyStatus status)? onProgress,
    bool Function()? shouldAbort,
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      if (shouldAbort?.call() == true) {
        throw const VkTurnConnectAborted();
      }
      final current = await getStatus();
      onProgress?.call(current);
      appLog(
        'VkTurnProxyService',
        'stream0: ready_streams=${current.readyStreams} state=${current.state} '
        'phase=${current.phase} turn_ips=${current.turnIps.length}',
      );

      if (current.state == 'error') {
        throw StateError(formatUserError(
          current.lastError.isNotEmpty
              ? current.lastError
              : 'VK TURN proxy failed',
        ));
      }

      if (current.readyStreams >= 1 || current.ready) {
        return;
      }

      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    throw TimeoutException(
      formatUserError(
        _status.detail.isNotEmpty
            ? _status.detail
            : 'VK TURN stream 0 did not become ready',
      ),
      timeout,
    );
  }

  /// Monotonic phase rank (mirrors Go `phaseRank`).
  static int phaseRank(String phase) {
    switch (phase) {
      case 'bootstrap':
        return 10;
      case 'udp_listen':
        return 20;
      case 'dtls':
      case 'vk_auth':
        return 30;
      case 'vk_captcha':
      case 'vk_lockout':
        return 35;
      case 'turn_creds':
        return 40;
      case 'retry':
        return 42;
      case 'turn_dial':
        return 45;
      case 'turn_relay':
      case 'ready':
        return 50;
      default:
        return 0;
    }
  }

  static bool _phaseAlwaysOverrides(String phase) =>
      phase == 'vk_captcha' || phase == 'vk_lockout';

  /// Phase used for the stage title — never regresses below [peakRank].
  static String effectivePhase(VkTurnProxyStatus status, {int peakRank = 0}) {
    if (_phaseAlwaysOverrides(status.phase)) return status.phase;
    if (status.state == 'captcha_required') return 'vk_captcha';

    final current = phaseRank(status.phase);
    final peak = current > peakRank ? current : peakRank;

    if (peak >= 50) {
      return status.turnIps.isEmpty ? 'turn_relay' : 'ready';
    }
    if (peak >= 45) return 'turn_dial';
    if (peak >= 40) return 'turn_creds';
    if (peak >= 30) {
      return status.phase == 'dtls' ? 'dtls' : 'vk_auth';
    }
    if (peak >= 20) return 'udp_listen';
    if (peak >= 10) return 'bootstrap';
    return status.phase;
  }

  /// Short title for the current bridge phase (Russian).
  static String phaseTitle(VkTurnProxyStatus status, {int peakRank = 0}) {
    if (status.detail.isNotEmpty && status.state == 'error') {
      return 'Ошибка VK TURN';
    }
    switch (effectivePhase(status, peakRank: peakRank)) {
      case 'bootstrap':
        return 'Этап 1/5 · Старт';
      case 'udp_listen':
        return 'Этап 2/5 · Локальный relay';
      case 'dtls':
        return 'Этап 3/5 · DTLS к VPS';
      case 'vk_auth':
        return 'Этап 3/5 · Авторизация VK';
      case 'vk_captcha':
        return 'Этап 3/5 · Капча VK';
      case 'vk_lockout':
        return 'Этап 3/5 · Пауза VK API';
      case 'turn_creds':
        return 'Этап 4/5 · TURN credentials';
      case 'turn_dial':
        return 'Этап 4/5 · Подключение TURN';
      case 'turn_relay':
      case 'ready':
        return 'Этап 5/5 · TURN готов';
      case 'retry':
        return 'Повтор подключения…';
      default:
        break;
    }
    switch (status.state) {
      case 'connecting':
        return 'Этап 1/5 · Подключение';
      case 'udp_listening':
        return 'Этап 2/5 · Локальный relay';
      case 'captcha_required':
        return 'Этап 3/5 · Капча VK';
      case 'running':
        return status.turnIps.isEmpty
            ? 'Этап 5/5 · TURN'
            : 'Этап 5/5 · TURN готов';
      case 'error':
        return 'Ошибка';
      default:
        return 'Подготовка VK TURN…';
    }
  }

  /// Detailed subtitle — from Go `detail` plus TURN IP when known.
  static String phaseDetail(VkTurnProxyStatus status, {int peakRank = 0}) {
    final effectiveRank = phaseRank(effectivePhase(status, peakRank: peakRank));
    final detailRank = phaseRank(status.phase);

    String detail;
    if (status.detail.isNotEmpty) {
      detail = status.detail;
    } else if (status.lastError.isNotEmpty && status.state != 'running') {
      detail = formatUserError(status.lastError);
    } else {
      detail = _fallbackDetail(status);
    }

    final extras = <String>[];
    if (detailRank > 0 &&
        detailRank < effectiveRank &&
        !_phaseAlwaysOverrides(status.phase) &&
        status.detail.isNotEmpty) {
      extras.add('фон: ${_subphaseHint(status.phase)}');
    }
    if (status.turnIps.isNotEmpty && effectiveRank >= 45) {
      final ips = status.turnIps.join(', ');
      if (!detail.contains(ips)) {
        extras.add('TURN IP: $ips');
      }
    }

    if (extras.isEmpty) return detail;
    return '$detail · ${extras.join(' · ')}';
  }

  static String _subphaseHint(String phase) {
    switch (phase) {
      case 'dtls':
        return 'DTLS';
      case 'vk_auth':
        return 'VK auth';
      case 'turn_creds':
        return 'TURN creds';
      default:
        return phase;
    }
  }

  static String _fallbackDetail(VkTurnProxyStatus status) {
    switch (status.state) {
      case 'udp_listening':
        return '127.0.0.1:9000 слушает, ожидание VK auth и TURN…';
      case 'captcha_required':
        return 'Решите капчу в окне ниже (может повториться)';
      case 'running':
        if (status.turnIps.isEmpty) return 'Завершение настройки TURN…';
        return 'TURN IP: ${status.turnIps.join(", ")} → запуск VPN';
      case 'error':
        return status.lastError.isNotEmpty
            ? status.lastError
            : 'Неизвестная ошибка VK TURN proxy';
      default:
        return 'Ожидание…';
    }
  }

  /// Panel labels when VK TURN VPN is already up — never regress to этап 3/5.
  static ({String title, String detail}) connectedPanelLabels(
    VkTurnProxyStatus status, {
    required int streamTarget,
  }) {
    final ready = status.readyStreams;

    if (status.captchaRequired ||
        status.state == 'captcha_required' ||
        status.phase == 'vk_captcha' ||
        status.phase == 'vk_lockout') {
      return (
        title: 'VPN подключён · Капча',
        detail: status.detail.isNotEmpty
            ? status.detail
            : 'Подтвердите, что вы не робот',
      );
    }

    if (status.state == 'error') {
      final detail = status.lastError.isNotEmpty
          ? status.lastError
          : (status.detail.isNotEmpty ? status.detail : 'Ошибка VK TURN bridge');
      return (title: 'VPN подключён · Ошибка bridge', detail: detail);
    }

    if (ready < streamTarget) {
      return (
        title: 'Этап 5/5 · Подключено',
        detail:
            'Потоки: $ready/$streamTarget · остальные поднимаются в фоне',
      );
    }

    final ips = status.turnIps.join(', ');
    return (
      title: 'Этап 5/5 · Подключено',
      detail: ips.isNotEmpty
          ? 'TURN: $ips · все потоки активны'
          : 'Маскировка VK активна',
    );
  }

  /// Combined single-line message (legacy).
  static String phaseMessage(VkTurnProxyStatus status, {int peakRank = 0}) {
    final title = phaseTitle(status, peakRank: peakRank);
    final detail = phaseDetail(status, peakRank: peakRank);
    if (detail.isEmpty || detail == title) return title;
    return '$title — $detail';
  }

  Server buildSyntheticServer(TunnelConfig config) {
    final vpsPort = config.turnPort > 0
        ? config.turnPort
        : AppConstants.vkTurnProxyServerPort;
    return Server(
      id: AppConstants.vkTurnProxyServerId,
      name: config.displayName,
      address: config.serverAddress,
      port: vpsPort,
      uuid: '',
      protocol: Server.protocolVkTurnProxy,
      password: config.wgPrivateKey,
      publicKey: config.wgPeerPublicKey,
      wsHost: config.wgLocalAddress,
    );
  }

  void dispose() {
    _statusSub?.cancel();
    _statusController.close();
  }
}
