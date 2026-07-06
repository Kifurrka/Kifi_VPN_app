import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/core/localization/app_strings.dart';
import 'package:vless_vpn_app/core/services/vk_turn_calibration_service.dart';
import 'package:vless_vpn_app/domain/entities/vk_turn_calibration_result.dart';
import 'package:vless_vpn_app/presentation/blocs/vk_turn_calibration/vk_turn_calibration_state.dart';
import 'package:vless_vpn_app/services/tunnel_config_storage.dart';

class VkTurnCalibrationCubit extends Cubit<VkTurnCalibrationState> {
  final VkTurnCalibrationService _service;
  final AppStrings _strings;

  VkTurnCalibrationCubit({
    required VkTurnCalibrationService service,
    required AppStrings strings,
  })  : _service = service,
        _strings = strings,
        super(const VkTurnCalibrationState());

  Future<void> refreshSessionReady() async {
    if (state.isRunning) return;
    final ready = await _service.isSessionReady();
    emit(state.copyWith(sessionReady: ready, clearError: true));
  }

  Future<void> runCalibration() async {
    if (state.isRunning) return;

    if (!TunnelConfigStorage.instance.hasProfile) {
      emit(state.copyWith(errorMessage: _strings.vkTurnCalibrationNoProfile));
      return;
    }

    if (!await _service.isSessionReady()) {
      emit(state.copyWith(errorMessage: _strings.vkTurnCalibrationRequiresConnect));
      return;
    }

    emit(
      state.copyWith(
        phase: VkTurnCalibrationPhase.mtu,
        logs: [],
        clearReport: true,
        clearError: true,
        clearStep: true,
        applied: false,
        sessionReady: true,
      ),
    );

    final baseConfig = TunnelConfigStorage.instance.config.forConnect();
    final displayLogs = <String>[];
    displayLogs.add('[INFO] ${_strings.vkTurnCalibrationDisclaimer}');
    var completed = false;

    await for (final event in _service.run(baseConfig: baseConfig)) {
      if (isClosed) {
        _service.cancel();
        break;
      }

      switch (event) {
        case VkTurnCalibrationLogEvent(:final line):
          displayLogs.add(line);
          emit(
            state.copyWith(
              logs: List.unmodifiable(displayLogs),
            ),
          );
        case VkTurnCalibrationPhaseChanged(:final phase):
          emit(
            state.copyWith(
              phase: phase,
              logs: List.unmodifiable(displayLogs),
            ),
          );
        case VkTurnCalibrationStepEvent(:final step):
          emit(
            state.copyWith(
              currentStep: step,
              logs: List.unmodifiable(displayLogs),
            ),
          );
        case VkTurnCalibrationCompleted(:final report):
          completed = true;
          emit(
            state.copyWith(
              phase: VkTurnCalibrationPhase.completed,
              report: report,
              logs: List.unmodifiable(displayLogs),
              clearStep: true,
            ),
          );
      }
    }

    if (!isClosed) {
      if (!completed) {
        emit(
          state.copyWith(
            phase: VkTurnCalibrationPhase.idle,
            clearStep: true,
            clearReport: true,
          ),
        );
      }
      await refreshSessionReady();
    }
  }

  void cancelCalibration() {
    if (!state.isRunning) return;
    _service.cancel();
  }

  Future<void> applyRecommendations() async {
    final report = state.report;
    if (report == null || state.applied) return;

    await TunnelConfigStorage.instance.saveMtu(report.recommendedMtu);
    _service.markApplied();

    emit(state.copyWith(applied: true));
  }

  String buildCopyReport() {
    final report = state.report;
    if (report == null) return state.logs.join('\n');

    final b = StringBuffer()
      ..writeln(_strings.vkTurnCalibrationReportTitle)
      ..writeln('---')
      ..writeln(
        '${_strings.vkTurnCalibrationOriginal}: MTU ${report.original.mtu}',
      )
      ..writeln(
        '${_strings.vkTurnCalibrationRecommended}: MTU ${report.recommendedMtu}',
      )
      ..writeln('---')
      ..writeln(_strings.vkTurnCalibrationReportLogs);

    for (final line in state.logs) {
      b.writeln(line);
    }
    return b.toString();
  }
}
