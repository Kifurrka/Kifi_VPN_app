import 'dart:async';
import 'dart:io';

import 'package:vless_vpn_app/core/services/vk_turn_calibration_sweep.dart';
import 'package:vless_vpn_app/core/services/vk_turn_traffic_probe.dart';
import 'package:vless_vpn_app/domain/entities/vk_turn_calibration_result.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/domain/usecases/get_vpn_status.dart';
import 'package:vless_vpn_app/domain/usecases/reload_vpn.dart';
import 'package:vless_vpn_app/models/tunnel_config.dart';
import 'package:vless_vpn_app/services/tunnel_config_storage.dart';
import 'package:vless_vpn_app/services/vk_turn_calibration_overrides.dart';
import 'package:vless_vpn_app/services/vk_turn_proxy_service.dart';

class VkTurnCalibrationAborted implements Exception {
  final String reason;
  const VkTurnCalibrationAborted(this.reason);
}

/// MTU-only sweep on an already connected VK TURN session (reload, no re-auth).
class VkTurnCalibrationService {
  final GetVpnStatus _getVpnStatus;
  final ReloadVpn _reloadVpn;
  final VkTurnTrafficProbe _trafficProbe;

  bool _running = false;
  bool _cancelled = false;
  bool _applied = false;
  bool _captchaDismissed = false;
  StreamSubscription<void>? _captchaDismissSub;

  VkTurnCalibrationSnapshot? _snapshot;
  TunnelConfig? _baseConfig;
  int? _baselineMedianMs;

  VkTurnCalibrationService({
    required GetVpnStatus getVpnStatus,
    required ReloadVpn reloadVpn,
    VkTurnTrafficProbe? trafficProbe,
  })  : _getVpnStatus = getVpnStatus,
        _reloadVpn = reloadVpn,
        _trafficProbe = trafficProbe ?? const VkTurnTrafficProbe();

  bool get isRunning => _running;

  void cancel() => _cancelled = true;

  void markApplied() => _applied = true;

  Future<bool> isSessionReady() async {
    if (!Platform.isAndroid) return false;
    final vpn = await _getVpnStatus();
    if (vpn.status != VpnConnectionStatus.connected) return false;
    if (!VkTurnProxyService.instance.isBridgeActive) return false;
    final s = await VkTurnProxyService.instance.getStatus();
    if (s.captchaRequired) return false;
    if (s.readyStreams < 1) return false;
    return true;
  }

  Stream<VkTurnCalibrationEvent> run({
    required TunnelConfig baseConfig,
  }) async* {
    if (!Platform.isAndroid) {
      yield VkTurnCalibrationLogEvent('[ERROR] Android only');
      return;
    }
    if (!baseConfig.isWgProfile) {
      yield VkTurnCalibrationLogEvent('[ERROR] VK TURN profile required');
      return;
    }
    if (_running) return;

    if (!await isSessionReady()) {
      yield VkTurnCalibrationLogEvent(
        '[ERROR] Connect VK TURN on Nodes first (pass captcha once), then run test',
      );
      return;
    }

    _running = true;
    _cancelled = false;
    _applied = false;
    _captchaDismissed = false;
    _baselineMedianMs = null;
    _baseConfig = baseConfig;
    VkTurnProxyService.instance.setCaptchaPresentationEnabled(true);
    _captchaDismissSub = VkTurnProxyService.instance.captchaDismissedStream.listen((_) {
      _captchaDismissed = true;
      _cancelled = true;
    });

    final storage = TunnelConfigStorage.instance;
    _snapshot = VkTurnCalibrationSnapshot(
      mtu: storage.mtu,
      streamCount: storage.streamCount,
      turnUdp: storage.turnUdp,
    );

    final iterations = <VkTurnCalibrationIterationResult>[];
    final fixedTurnUdp = _snapshot!.turnUdp;
    final fixedStreams = _snapshot!.streamCount;
    var recommendedMtu = VkTurnCalibrationSweep.minMtu;

    try {
      yield VkTurnCalibrationPhaseChanged(VkTurnCalibrationPhase.mtu);
      yield VkTurnCalibrationLogEvent(
        '[INFO] MTU sweep low→high (max ${VkTurnCalibrationSweep.maxMtu} B): '
        'coarse +${VkTurnCalibrationSweep.mtuCoarseStep} B, '
        'fine +${VkTurnCalibrationSweep.mtuFineStep} B · path payload check per step',
      );

      var mtuBest = VkTurnCalibrationSweep.minMtu;
      int? mtuFailAt;

      yield VkTurnCalibrationLogEvent('[INFO] Coarse sweep…');
      for (final mtu in VkTurnCalibrationSweep.mtuCoarseSequence()) {
        if (_cancelled) break;
        _checkAborted();

        yield VkTurnCalibrationStepEvent('MTU $mtu · coarse…');
        final result = await _runMtuProbe(
          mtu: mtu,
          streams: fixedStreams,
          turnUdp: fixedTurnUdp,
        );
        iterations.add(result);
        yield* _logProbeResult(result);

        if (result.failureReason == 'captcha_dismissed') {
          yield VkTurnCalibrationLogEvent('[ERROR] Captcha closed — test stopped');
          return;
        }

        if (result.passed) {
          mtuBest = mtu;
        } else {
          mtuFailAt = mtu;
          break;
        }
      }

      if (!_cancelled &&
          (mtuFailAt != null || mtuBest < VkTurnCalibrationSweep.maxMtu)) {
        final fineSeq = VkTurnCalibrationSweep.mtuFineSequence(
          lastSuccess: mtuBest,
          firstFail: mtuFailAt,
        );
        if (fineSeq.isNotEmpty) {
          yield VkTurnCalibrationLogEvent(
            '[INFO] Fine sweep from $mtuBest'
            '${mtuFailAt != null ? " (below $mtuFailAt)" : ""}…',
          );
          for (final mtu in fineSeq) {
            if (_cancelled) break;
            _checkAborted();

            yield VkTurnCalibrationStepEvent('MTU $mtu · fine…');
            final result = await _runMtuProbe(
              mtu: mtu,
              streams: fixedStreams,
              turnUdp: fixedTurnUdp,
            );
            iterations.add(result);
            yield* _logProbeResult(result);

            if (result.failureReason == 'captcha_dismissed') {
              yield VkTurnCalibrationLogEvent('[ERROR] Captcha closed — test stopped');
              return;
            }

            if (result.passed) {
              mtuBest = mtu;
            } else {
              break;
            }
          }
        }
      }

      recommendedMtu = mtuBest;
      yield VkTurnCalibrationLogEvent('[INFO] Max stable MTU: $recommendedMtu');

      if (_cancelled) return;

      final report = VkTurnCalibrationReport(
        original: _snapshot!,
        recommendedMtu: recommendedMtu,
        recommendedStreams: _snapshot!.streamCount,
        recommendedTurnUdp: fixedTurnUdp,
        iterations: List.unmodifiable(iterations),
      );

      yield VkTurnCalibrationPhaseChanged(VkTurnCalibrationPhase.completed);
      yield VkTurnCalibrationCompleted(report);
    } on VkTurnCalibrationAborted {
      yield VkTurnCalibrationLogEvent('[ERROR] Captcha closed — test stopped');
    } finally {
      await _teardown();
      _running = false;
    }
  }

  Stream<VkTurnCalibrationLogEvent> _logProbeResult(
    VkTurnCalibrationIterationResult result,
  ) async* {
    final label = 'MTU ${result.mtu}';
    final payload = result.probePayloadBytes;
    final payloadNote = payload != null ? ' · ${payload} B payload' : '';
    final reason = result.failureReason;
    yield VkTurnCalibrationLogEvent(
      result.passed
          ? '[PASS] $label$payloadNote — ${(result.successRate * 100).round()}% OK'
              '${result.medianLatencyMs != null ? ", ${result.medianLatencyMs} ms" : ""}'
          : '[FAIL] $label$payloadNote — ${reason ?? "unstable"}',
    );
  }

  Future<VkTurnCalibrationIterationResult> _runMtuProbe({
    required int mtu,
    required int streams,
    required bool turnUdp,
  }) async {
    if (_cancelled) {
      return _cancelledResult(mtu: mtu, streams: streams, turnUdp: turnUdp);
    }

    await _applyOverridesAndReload(
      mtu: mtu,
      streams: streams,
      turnUdp: turnUdp,
    );

    if (_cancelled) {
      return _cancelledResult(mtu: mtu, streams: streams, turnUdp: turnUdp);
    }
    if (_captchaDismissed) {
      return _failedResult(
        mtu: mtu,
        streams: streams,
        turnUdp: turnUdp,
        reason: 'captcha_dismissed',
      );
    }
    if (!await isSessionReady()) {
      return _failedResult(
        mtu: mtu,
        streams: streams,
        turnUdp: turnUdp,
        reason: 'session_lost',
      );
    }

    return _probeAndBuildResult(
      mtu: mtu,
      streams: streams,
      turnUdp: turnUdp,
      captureBaseline: _baselineMedianMs == null,
    );
  }

  Future<void> _applyOverridesAndReload({
    required int mtu,
    required int streams,
    required bool turnUdp,
  }) async {
    final config = _configFor(mtu: mtu, streams: streams, turnUdp: turnUdp);
    VkTurnCalibrationOverrides.set(
      VkTurnCalibrationParams(
        mtu: config.mtu,
        streamCount: config.streamCount,
        turnUdp: turnUdp,
      ),
    );

    final server = VkTurnProxyService.instance.buildSyntheticServer(config);
    await _reloadVpn(server);
    await Future<void>.delayed(const Duration(milliseconds: 1200));
  }

  TunnelConfig _configFor({
    required int mtu,
    required int streams,
    required bool turnUdp,
  }) {
    return _baseConfig!.copyWith(
      mtu: VkTurnCalibrationOverrides.clampMtu(mtu),
      streamCount: VkTurnCalibrationOverrides.clampStreams(streams),
      turnUdp: turnUdp,
    );
  }

  Future<VkTurnCalibrationIterationResult> _probeAndBuildResult({
    required int mtu,
    required int streams,
    required bool turnUdp,
    bool captureBaseline = false,
  }) async {
    final probe = await _trafficProbe.mtuPathProbe(wgMtu: mtu);
    final statusAfter = await VkTurnProxyService.instance.getStatus();
    final baseline = _baselineMedianMs;
    final passed = VkTurnTrafficProbe.evaluatePass(
      probe,
      readyStreams: statusAfter.readyStreams,
      baselineMedianMs: baseline,
    );
    final reason = passed
        ? null
        : VkTurnTrafficProbe.failureReason(
            probe,
            readyStreams: statusAfter.readyStreams,
            baselineMedianMs: baseline,
          );

    if (captureBaseline && probe.medianLatencyMs != null && probe.passed) {
      _baselineMedianMs = probe.medianLatencyMs;
    }

    return VkTurnCalibrationIterationResult(
      mtu: mtu,
      streams: streams,
      turnUdp: turnUdp,
      passed: passed,
      successRate: probe.successRate,
      medianLatencyMs: probe.medianLatencyMs,
      probePayloadBytes: probe.payloadBytes,
      failureReason: reason,
      phase: 'mtu',
    );
  }

  VkTurnCalibrationIterationResult _cancelledResult({
    required int mtu,
    required int streams,
    required bool turnUdp,
  }) {
    return VkTurnCalibrationIterationResult(
      mtu: mtu,
      streams: streams,
      turnUdp: turnUdp,
      passed: false,
      successRate: 0,
      failureReason: 'cancelled',
      phase: 'mtu',
    );
  }

  VkTurnCalibrationIterationResult _failedResult({
    required int mtu,
    required int streams,
    required bool turnUdp,
    required String reason,
  }) {
    return VkTurnCalibrationIterationResult(
      mtu: mtu,
      streams: streams,
      turnUdp: turnUdp,
      passed: false,
      successRate: 0,
      failureReason: reason,
      phase: 'mtu',
    );
  }

  void _checkAborted() {
    if (_captchaDismissed || _cancelled) {
      throw const VkTurnCalibrationAborted('captcha_dismissed');
    }
  }

  Future<void> _teardown() async {
    await _captchaDismissSub?.cancel();
    _captchaDismissSub = null;
    VkTurnProxyService.instance.setCaptchaPresentationEnabled(false);
    VkTurnCalibrationOverrides.clear();

    if (!_applied && _snapshot != null && _baseConfig != null) {
      final snap = _snapshot!;
      await TunnelConfigStorage.instance.saveMtu(snap.mtu);

      final config = _baseConfig!.copyWith(mtu: snap.mtu);
      final server = VkTurnProxyService.instance.buildSyntheticServer(config);
      try {
        await _reloadVpn(server);
      } catch (_) {}
    }
    _snapshot = null;
    _baseConfig = null;
    _baselineMedianMs = null;
  }
}
