import 'dart:async';
import 'dart:developer' as dev;
import 'dart:io';

import 'package:grpc/grpc.dart';
import 'package:vless_vpn_app/core/utils/ping_delay_normalizer.dart';
import 'package:vless_vpn_app/core/hiddify/core_directories.dart';
import 'package:vless_vpn_app/core/hiddify/core_interface/core_interface.dart';
import 'package:vless_vpn_app/core/hiddify/core_interface/core_interface_desktop.dart';
import 'package:vless_vpn_app/core/hiddify/core_interface/core_interface_helper.dart';
import 'package:vless_vpn_app/core/hiddify/generated/v2/hcommon/common.pb.dart';
import 'package:vless_vpn_app/core/hiddify/generated/v2/hcore/hcore.pb.dart';
import 'package:vless_vpn_app/core/hiddify/generated/v2/hcore/hcore_service.pbgrpc.dart';

class HiddifyCoreService {
  static const _tag = 'HiddifyCoreService';

  /// Serializes ephemeral proxy sessions — core cannot start/stop in parallel.
  static Future<void> _ephemeralProxyGate = Future.value();

  // On macOS the dylib must run in a separate privileged process (HiddifyCoreHelper)
  // because creating a utun device requires root.  On Windows the dylib is
  // loaded in-process (the OS handles privilege via UAC manifest).
  final CoreInterface _core =
      Platform.isMacOS ? CoreInterfaceHelper() : CoreInterfaceDesktop();
  CoreDirectories? _directories;
  bool _initialized = false;

  /// In-flight initialization, shared by all concurrent callers.
  ///
  /// `_core.setup()` blocks for several seconds on macOS (the admin-password
  /// dialog).  Without this guard every concurrent caller that arrives while
  /// the dialog is open sees `_initialized == false` and launches ITS OWN
  /// helper — which is why the app used to pop several password prompts at
  /// startup (tray controller + status/traffic stream listeners + health
  /// monitor all call [ensureInitialized] at once).  Memoizing the future
  /// collapses them into a single setup() → a single prompt.
  Future<void>? _initFuture;

  CoreClient get client => _core.bgClient;

  Future<void> ensureInitialized({bool debug = false}) {
    if (_initialized) return Future.value();
    return _initFuture ??= _initialize(debug: debug);
  }

  Future<void> _initialize({required bool debug}) async {
    try {
      _directories = await CoreDirectories.create();
      final dirs = _directories!;
      final err = await _core.setup(
        dirs.baseDir.path,
        dirs.workingDir.path,
        dirs.tempDir.path,
        debug,
      );
      if (err.isNotEmpty) {
        throw StateError('Hiddify core setup failed: $err');
      }

      _initialized = true;
      dev.log('Hiddify core initialized', name: _tag);
    } catch (_) {
      // Allow a later call to retry after a transient failure (e.g. the user
      // dismissed the password dialog).
      _initFuture = null;
      rethrow;
    }
  }

  StartRequest _buildStartRequest(String config, {required bool delayStart}) {
    return StartRequest(
      configContent: config,
      enableRawConfig: true,
      configName: 'kifi-vpn',
      disableMemoryLimit: true,
      delayStart: delayStart,
    );
  }

  Future<void> startVpn(String config) async {
    await ensureInitialized();
    final response = await client.start(_buildStartRequest(config, delayStart: false));
    _ensureOk(response, 'start');
  }

  Future<void> reloadVpn(String config) async {
    await ensureInitialized();
    final response = await client.restart(_buildStartRequest(config, delayStart: true));
    _ensureOk(response, 'restart');
  }

  Future<void> stopVpn() async {
    if (!_initialized) return;
    try {
      await client.stop(Empty());
    } on GrpcError catch (e) {
      if (e.code != StatusCode.unknown) rethrow;
    }
    // NOTE: do NOT tear down the core here (`_core.stop()`).  The gRPC `stop`
    // above already stops the sing-box tunnel; the core/helper stays alive and
    // warm so the next connect reuses it.  On macOS killing the privileged
    // helper on every disconnect forced a re-launch (another admin-password
    // prompt) and left the gRPC channel pointing at a dead port on reconnect.
    // The helper is torn down only on app quit (it self-exits when we quit).
  }

  Stream<String> watchStatus() async* {
    await ensureInitialized();
    yield* client.coreInfoListener(Empty()).map(_mapCoreState);
  }

  Stream<({int upload, int download})> watchTraffic() async* {
    await ensureInitialized();

    await for (final info in client.getSystemInfoStream(Empty())) {
      // NOTE: hiddify-core's readStatus() never sets `trafficAvailable`, so it
      // is always false — filtering on it dropped *every* update and left the
      // desktop traffic counter permanently at zero.  `uplink`/`downlink` are
      // already per-second deltas (UplinkTotal - prevTotal over the core's 1 Hz
      // ticker), matching the B/s semantics the Android EventChannel emits.
      yield (
        upload: info.uplink.toInt(),
        download: info.downlink.toInt(),
      );
    }
  }

  Future<String> getStatus() async {
    if (!_initialized) return 'disconnected';

    try {
      final response = await client.coreInfoListener(Empty()).first.timeout(
            const Duration(seconds: 2),
          );
      return _mapCoreState(response);
    } catch (_) {
      return 'disconnected';
    }
  }

  String _mapCoreState(CoreInfoResponse response) {
    return switch (response.coreState) {
      CoreStates.STARTING => 'connecting',
      CoreStates.STARTED => 'connected',
      CoreStates.STOPPING => 'disconnecting',
      CoreStates.STOPPED => 'disconnected',
      _ => 'disconnected',
    };
  }

  void _ensureOk(CoreInfoResponse response, String action) {
    if (response.messageType == MessageType.EMPTY ||
        response.messageType == MessageType.ALREADY_STARTED) {
      return;
    }

    final message = response.message.isNotEmpty
        ? response.message
        : response.messageType.name;
    throw StateError('Failed to $action VPN: $message');
  }

  bool _ephemeralProxyActive = false;

  /// Starts or hot-reloads a proxy-only sing-box config (mixed inbound).
  Future<void> applyEphemeralProxy(String configJson) async {
    final previous = _ephemeralProxyGate;
    final release = Completer<void>();
    _ephemeralProxyGate = release.future;
    await previous;
    try {
      await _applyEphemeralProxyImpl(configJson);
    } finally {
      release.complete();
    }
  }

  Future<void> stopEphemeralProxy() async {
    final previous = _ephemeralProxyGate;
    final release = Completer<void>();
    _ephemeralProxyGate = release.future;
    await previous;
    try {
      await _stopEphemeralProxyImpl();
    } finally {
      release.complete();
    }
  }

  Future<void> _applyEphemeralProxyImpl(String configJson) async {
    await ensureInitialized();

    final status = await getStatus();
    if (status == 'connected' || status == 'connecting') {
      throw StateError('VPN active');
    }

    final request = StartRequest(
      configContent: configJson,
      enableRawConfig: true,
      configName: 'ephemeral-proxy',
      disableMemoryLimit: true,
      delayStart: _ephemeralProxyActive,
    );

    final response = _ephemeralProxyActive
        ? await client.restart(request)
        : await client.start(request);
    _ensureOk(response, 'apply ephemeral proxy');
    _ephemeralProxyActive = true;
  }

  Future<void> _stopEphemeralProxyImpl() async {
    if (!_initialized || !_ephemeralProxyActive) return;
    try {
      await client.stop(Empty());
      await Future<void>.delayed(const Duration(milliseconds: 1000));
    } on GrpcError catch (e) {
      if (e.code != StatusCode.unknown) rethrow;
    } finally {
      _ephemeralProxyActive = false;
    }
  }

  /// Triggers urltest on [groupTag] (ephemeral proxy must be active).
  Future<void> triggerUrlTest(String groupTag) async {
    await ensureInitialized();
    if (!_ephemeralProxyActive) {
      throw StateError('Ephemeral proxy not active');
    }
    await client.urlTest(UrlTestRequest(tag: groupTag));
  }

  /// Snapshot of current urltest delays for [outboundTags].
  Future<Map<String, int?>> pollUrlTestDelays(
    List<String> outboundTags,
  ) async {
    await ensureInitialized();
    if (!_ephemeralProxyActive) {
      return {for (final tag in outboundTags) tag: null};
    }

    try {
      final groups = await client
          .outboundsInfo(Empty())
          .first
          .timeout(const Duration(seconds: 2));
      return {
        for (final tag in outboundTags)
          tag: _findUrlTestDelay(groups, tag),
      };
    } catch (_) {
      return {for (final tag in outboundTags) tag: null};
    }
  }

  /// Triggers urltest on [groupTag] and polls until every [outboundTag] has a delay.
  Future<Map<String, int?>> urlTestAllDelays({
    required String groupTag,
    required List<String> outboundTags,
    Duration timeout = const Duration(seconds: 30),
    void Function(String outboundTag, int? delayMs)? onTagResult,
  }) async {
    final previous = _ephemeralProxyGate;
    final release = Completer<void>();
    _ephemeralProxyGate = release.future;
    await previous;
    try {
      return await _urlTestAllDelaysImpl(
        groupTag: groupTag,
        outboundTags: outboundTags,
        timeout: timeout,
        onTagResult: onTagResult,
      );
    } finally {
      release.complete();
    }
  }

  Future<Map<String, int?>> _urlTestAllDelaysImpl({
    required String groupTag,
    required List<String> outboundTags,
    required Duration timeout,
    void Function(String outboundTag, int? delayMs)? onTagResult,
  }) async {
    await ensureInitialized();
    if (!_ephemeralProxyActive) {
      throw StateError('Ephemeral proxy not active');
    }

    await client.urlTest(UrlTestRequest(tag: groupTag));

    final pending = outboundTags.toSet();
    final results = <String, int?>{for (final tag in outboundTags) tag: null};
    final stopwatch = Stopwatch()..start();

    while (pending.isNotEmpty && stopwatch.elapsed < timeout) {
      final remaining = timeout - stopwatch.elapsed;
      if (remaining <= Duration.zero) break;

      try {
        final pollTimeout = remaining < const Duration(seconds: 2)
            ? remaining
            : const Duration(seconds: 2);
        final groups = await client
            .outboundsInfo(Empty())
            .first
            .timeout(pollTimeout);
        for (final tag in outboundTags) {
          if (!pending.contains(tag)) continue;
          final delay = _findUrlTestDelay(groups, tag);
          if (delay != null && delay > 0) {
            results[tag] = delay;
            pending.remove(tag);
            onTagResult?.call(tag, delay);
          }
        }
      } catch (_) {
        // Keep polling until timeout when a snapshot is not ready yet.
      }

      if (pending.isEmpty || stopwatch.elapsed >= timeout) break;

      final delayBudget = timeout - stopwatch.elapsed;
      if (delayBudget <= Duration.zero) break;

      final pause = const Duration(milliseconds: 300);
      await Future<void>.delayed(
        delayBudget < pause ? delayBudget : pause,
      );
    }

    for (final tag in pending) {
      onTagResult?.call(tag, null);
    }

    return results;
  }

  int? _findUrlTestDelay(OutboundGroupList groups, String outboundTag) {
    for (final group in groups.items) {
      for (final item in group.items) {
        if (item.tag == outboundTag && item.hasUrlTestDelay()) {
          return normalizeUrlTestDelay(item.urlTestDelay);
        }
      }
    }
    return null;
  }
}
