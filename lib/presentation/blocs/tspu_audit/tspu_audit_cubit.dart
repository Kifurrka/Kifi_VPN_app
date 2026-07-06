import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/core/localization/app_strings.dart';
import 'package:vless_vpn_app/core/services/tspu_forensic_service.dart';
import 'package:vless_vpn_app/core/services/tspu_verdict_compiler.dart';
import 'package:vless_vpn_app/domain/entities/tspu_audit_result.dart';
import 'package:vless_vpn_app/domain/entities/tspu_audit_settings.dart';
import 'package:vless_vpn_app/domain/entities/vpn_status.dart';
import 'package:vless_vpn_app/domain/usecases/disconnect_vpn.dart';
import 'package:vless_vpn_app/domain/usecases/get_vpn_status.dart';
import 'package:vless_vpn_app/domain/usecases/set_tspu_audit_settings.dart';
import 'package:vless_vpn_app/presentation/blocs/tspu_audit/tspu_audit_state.dart';

class TspuAuditCubit extends Cubit<TspuAuditState> {
  final TspuForensicService _forensicService;
  final TspuVerdictCompiler _verdictCompiler;
  final DisconnectVpn _disconnectVpn;
  final GetVpnStatus _getVpnStatus;
  final SetTspuAuditSettings _setTspuAuditSettings;
  final AppStrings _strings;

  TspuAuditCubit({
    required TspuAuditSettings initialSettings,
    required TspuForensicService forensicService,
    required TspuVerdictCompiler verdictCompiler,
    required DisconnectVpn disconnectVpn,
    required GetVpnStatus getVpnStatus,
    required SetTspuAuditSettings setTspuAuditSettings,
    required AppStrings strings,
  })  : _forensicService = forensicService,
        _verdictCompiler = verdictCompiler,
        _disconnectVpn = disconnectVpn,
        _getVpnStatus = getVpnStatus,
        _setTspuAuditSettings = setTspuAuditSettings,
        _strings = strings,
        super(TspuAuditState.initial(initialSettings));

  Future<void> updateSettings(TspuAuditSettings settings) async {
    emit(state.copyWith(settings: settings));
    await _setTspuAuditSettings(settings);
  }

  Future<void> runAudit() async {
    if (state.isRunning) return;

    final settings = state.settings;
    if (!settings.canRunAudit) {
      emit(state.copyWith(errorMessage: _strings.tspuRuvdsIpRequired));
      return;
    }

    emit(
      state.copyWith(
        phase: TspuAuditPhase.disconnectingVpn,
        logs: [],
        tests: [],
        clearReport: true,
        clearError: true,
        clearCurrentTest: true,
      ),
    );

    final disconnected = await _ensureVpnDisconnected();
    if (!disconnected) {
      emit(
        state.copyWith(
          phase: TspuAuditPhase.idle,
          errorMessage: 'VPN disconnect timeout',
        ),
      );
      return;
    }

    emit(state.copyWith(phase: TspuAuditPhase.running));

    final displayLogs = <String>[];
    if (_strings.tspuDesktopDisclaimer.isNotEmpty) {
      displayLogs.add('[INFO] ${_strings.tspuDesktopDisclaimer}');
    }

    await for (final event in _forensicService.runAudit(settings)) {
      switch (event) {
        case TspuAuditLogEvent(:final line):
          displayLogs.add(line);
          emit(state.copyWith(logs: List.unmodifiable(displayLogs)));
        case TspuAuditTestStarted(:final testId):
          final title = _strings.tspuTestTitle(testId);
          displayLogs.add(_strings.tspuLogWait(testId, title));
          emit(
            state.copyWith(
              logs: List.unmodifiable(displayLogs),
              currentTestId: testId,
            ),
          );
        case TspuAuditTestFinished(:final result):
          displayLogs.add(_formatResultLog(result));
          emit(
            state.copyWith(
              logs: List.unmodifiable(displayLogs),
              tests: [...state.tests, result],
              clearCurrentTest: true,
            ),
          );
        case TspuAuditCompleted(:final report):
          final enriched = _verdictCompiler.enrichReport(_strings, report);
          final summary = enriched.summaryKey;
          emit(
            state.copyWith(
              phase: TspuAuditPhase.completed,
              logs: List.unmodifiable(displayLogs),
              tests: enriched.tests,
              report: enriched,
              summary: summary,
              clearCurrentTest: true,
            ),
          );
      }
    }
  }

  String _formatResultLog(TspuTestResult result) {
    final id = result.id;
    final detail = result.detail;
    return switch (result.status) {
      TspuTestStatus.pass => _strings.tspuLogPass(id, detail),
      TspuTestStatus.fail => _strings.tspuLogFail(
          id,
          detail.isEmpty ? _strings.tspuTestTitle(id) : detail,
        ),
      TspuTestStatus.skip => _strings.tspuLogSkip(id, detail),
      TspuTestStatus.error => _strings.tspuLogError(id, detail),
      TspuTestStatus.pending || TspuTestStatus.running => detail,
    };
  }

  Future<bool> _ensureVpnDisconnected() async {
    var status = await _getVpnStatus();
    if (status.isDisconnected) return true;

    if (status.isConnected || status.isConnecting) {
      await _disconnectVpn();
    }

    const timeout = Duration(seconds: 10);
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      status = await _getVpnStatus();
      if (status.status == VpnConnectionStatus.disconnected) {
        return true;
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    return false;
  }

  String buildCopyReport() {
    final report = state.report;
    if (report == null) return state.logs.join('\n');
    return _verdictCompiler.buildCopyReport(
      strings: _strings,
      settings: state.settings,
      report: report,
      displayLogs: state.logs,
    );
  }

  List<String> failedVerdicts() {
    final report = state.report;
    if (report == null) return const [];
    return report.failedVerdictKeys
        .map((k) => _verdictCompiler.verdictText(_strings, k))
        .toList();
  }
}
