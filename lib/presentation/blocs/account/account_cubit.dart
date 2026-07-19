import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/utils/app_log.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/domain/entities/account.dart';
import 'package:vless_vpn_app/domain/entities/device_link.dart';
import 'package:vless_vpn_app/domain/repositories/account_repository.dart';

part 'account_state.dart';

/// Drives device registration, Telegram account linking and account loading.
class AccountCubit extends Cubit<AccountState> {
  static const _tag = 'AccountCubit';

  final AccountRepository _repository;

  Timer? _pollTimer;
  DateTime? _pollDeadline;

  AccountCubit(this._repository) : super(const AccountInitial());

  /// Loads the account, registering the device first if needed. Emits
  /// [AccountLinkRequired] when the device is not yet tied to an account.
  Future<void> load() async {
    emit(const AccountLoading());
    try {
      await _repository.ensureDeviceInitialized();
      final account = await _repository.getAccount();
      emit(AccountLoaded(account));
    } on DeviceNotLinkedException {
      emit(const AccountLinkRequired());
    } on DeviceUnauthorizedException {
      // Stored secret was rejected; a fresh init happens on the next attempt.
      emit(const AccountLinkRequired());
    } on AccountApiException catch (e) {
      emit(AccountError(e.message));
    } catch (e) {
      _log('load failed: $e');
      emit(AccountError(e.toString()));
    }
  }

  /// Requests a temporary bootstrap subscription and emits
  /// [AccountBootstrapping] while the caller brings up the hidden VPN.
  /// Returns null (and emits an error state) on failure.
  Future<DeviceBootstrap?> requestBootstrap() async {
    emit(const AccountBootstrapping());
    try {
      await _repository.ensureDeviceInitialized();
      return await _repository.bootstrap();
    } on BootstrapLimitException {
      emit(const AccountError(
        'Лимит бесплатного доступа исчерпан. Привяжите аккаунт или купите '
        'подписку.',
      ));
      return null;
    } on BootstrapUnavailableException {
      emit(const AccountError(
        'Сервер временно недоступен. Попробуйте ещё раз.',
      ));
      return null;
    } on DeviceUnauthorizedException {
      emit(const AccountLinkRequired());
      return null;
    } on AccountApiException catch (e) {
      emit(AccountError(e.message));
      return null;
    } catch (e) {
      _log('requestBootstrap failed: $e');
      emit(AccountError(e.toString()));
      return null;
    }
  }

  /// Surfaces a user-facing failure (e.g. bootstrap connect failed).
  void reportError(String message) => emit(AccountError(message));

  /// Starts a one-time Telegram link and begins polling for completion.
  /// Returns the [DeviceLinkStart] so the caller can open the deep link.
  Future<DeviceLinkStart?> startLinking() async {
    try {
      final link = await _repository.startLink();
      emit(AccountLinking(link));
      _startPolling();
      return link;
    } on DeviceUnauthorizedException {
      emit(const AccountLinkRequired());
      return null;
    } on AccountApiException catch (e) {
      emit(AccountError(e.message));
      return null;
    } catch (e) {
      _log('startLinking failed: $e');
      emit(AccountError(e.toString()));
      return null;
    }
  }

  /// Cancels an in-progress link and returns to the link-required screen.
  void cancelLinking() {
    _stopPolling();
    if (state is AccountLinking) emit(const AccountLinkRequired());
  }

  /// Logs the device out, wiping its stored secret.
  Future<void> logout() async {
    _stopPolling();
    try {
      await _repository.revoke();
    } catch (e) {
      _log('logout error (ignored): $e');
    }
    emit(const AccountInitial());
  }

  void _startPolling() {
    _stopPolling();
    _pollDeadline = DateTime.now().add(AppConstants.deviceLinkPollTimeout);
    _pollTimer = Timer.periodic(
      AppConstants.deviceLinkPollInterval,
      (_) => _poll(),
    );
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _pollDeadline = null;
  }

  Future<void> _poll() async {
    if (state is! AccountLinking) {
      _stopPolling();
      return;
    }
    final deadline = _pollDeadline;
    if (deadline != null && DateTime.now().isAfter(deadline)) {
      _stopPolling();
      emit(const AccountLinkRequired());
      return;
    }
    try {
      final status = await _repository.getStatus();
      if (!status.linked) return;
      _stopPolling();
      emit(const AccountLoading());
      final account = await _repository.getAccount();
      emit(AccountLoaded(account));
    } on DeviceUnauthorizedException {
      _stopPolling();
      emit(const AccountLinkRequired());
    } catch (e) {
      // Transient poll errors are ignored; polling continues until deadline.
      _log('poll error (ignored): $e');
    }
  }

  /// Marks the loaded account's subscriptions as imported into the server list.
  void markSubscriptionsImported() {
    final current = state;
    if (current is AccountLoaded) {
      emit(current.copyWith(subscriptionsImported: true));
    }
  }

  void _log(String message) => appLog(_tag, message);

  @override
  Future<void> close() {
    _stopPolling();
    return super.close();
  }
}
