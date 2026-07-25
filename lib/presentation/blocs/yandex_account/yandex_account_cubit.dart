import 'dart:async';
import 'dart:convert';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vless_vpn_app/core/errors/exceptions.dart';
import 'package:vless_vpn_app/core/services/secure_storage_service.dart';
import 'package:vless_vpn_app/core/utils/app_log.dart';
import 'package:vless_vpn_app/data/datasources/yandex_channel_datasource.dart';
import 'package:vless_vpn_app/domain/entities/yandex_channel.dart';

part 'yandex_account_state.dart';

/// Submits a prepared form URL (via a headless WebView shown by the caller)
/// and reports whether the Yandex-form webhook accepted it.
typedef YandexFormSubmitter = Future<bool> Function(String formUrl);

/// Drives the anonymous Yandex-form account channel: init / activate /
/// yandex_auth / awake. Unlike [AccountCubit] this never brings up a VPN
/// tunnel — it only talks to the webhook (via a caller-supplied form
/// submitter) and polls Yandex.Disk for the encrypted reply.
class YandexAccountCubit extends Cubit<YandexAccountState> {
  static const _tag = 'YandexAccountCubit';

  final YandexChannelDatasource _datasource;
  final SecureStorageService _secureStorage;

  YandexAccountCubit(this._datasource, this._secureStorage)
      : super(const YandexAccountInitial());

  /// Shows the last successful result instantly from local cache, if any.
  /// Never hits the network — the real channel round trip can take
  /// minutes, so re-checking live on every screen open isn't viable. Call
  /// this once when the account screen opens; the user can still force a
  /// fresh check via the Yandex/code buttons.
  Future<void> restoreCached() async {
    final cachedJson = await _secureStorage.readYandexCachedResult();
    if (cachedJson == null || cachedJson.isEmpty) return;
    try {
      final result = YandexChannelResult.fromCacheJson(
        jsonDecode(cachedJson) as Map<String, dynamic>,
      );
      if (result != null) emit(YandexAccountLoaded(result));
    } catch (e) {
      _log('restoreCached: failed to decode cache: $e');
    }
  }

  Future<void> init(YandexFormSubmitter submitter) =>
      _run(submitter, command: 'init');

  Future<void> activate(YandexFormSubmitter submitter, String activationKey) =>
      _run(submitter, command: 'activate', activationKey: activationKey);

  Future<void> yandexAuth(YandexFormSubmitter submitter, String authCode) =>
      _run(submitter, command: 'yandex_auth', yandexAuthCode: authCode);

  Future<void> awake(
    YandexFormSubmitter submitter, {
    required String room,
    String transport = 'vp8channel',
  }) =>
      _run(
        submitter,
        command: 'awake',
        olcrtcRoom: room,
        olcrtcTransport: transport,
      );

  Future<void> promo(YandexFormSubmitter submitter, String promoCode) =>
      _run(submitter, command: 'promo', promoCode: promoCode);

  Future<void> _run(
    YandexFormSubmitter submitter, {
    required String command,
    String? activationKey,
    String? yandexAuthCode,
    String? promoCode,
    String? olcrtcRoom,
    String? olcrtcTransport,
  }) async {
    emit(const YandexAccountSubmitting());
    try {
      final request = await _datasource.prepareRequest(
        command: command,
        activationKey: activationKey,
        yandexAuthCode: yandexAuthCode,
        promoCode: promoCode,
        olcrtcRoom: olcrtcRoom,
        olcrtcTransport: olcrtcTransport,
      );

      final submitted = await submitter(request.formUrl);
      if (!submitted) {
        emit(const YandexAccountError(
          'Не удалось отправить запрос. Проверьте соединение и попробуйте ещё раз.',
        ));
        return;
      }

      emit(const YandexAccountWaiting());
      final result = await _datasource.fetchResult(
        request.fileId,
        request.aesKey,
      );
      await _emitResult(result, activationKeyEntered: activationKey);
    } on YandexDiskTimeoutException {
      emit(const YandexAccountError(
        'Сервер не ответил вовремя. Попробуйте ещё раз.',
      ));
    } on YandexChannelException catch (e) {
      emit(YandexAccountError(e.message));
    } catch (e, st) {
      _log('$command failed: $e\n$st');
      emit(YandexAccountError(e.toString()));
    }
  }

  /// Resolves the account key for any response that carries one: prefers
  /// what the server sent, falls back to a key the user just typed in
  /// (`activate` never echoes it back), then to whatever was cached from an
  /// earlier response. Persists it locally either way so it survives
  /// restarts and shows the same regardless of which entry point produced
  /// it (OAuth, code, or a later payment_required check).
  Future<String?> _resolveAccountKey(
    String? fromServer,
    String? activationKeyEntered,
  ) async {
    final key =
        fromServer ?? activationKeyEntered ?? await _secureStorage.readYandexAccountKey();
    if (key != null) unawaited(_secureStorage.writeYandexAccountKey(key));
    return key;
  }

  /// Marks the Yandex channel as confirmed for the account screen's
  /// indicator. `init`/`awake` are silent background checks the user
  /// didn't choose, so — like `yandex_auth`/`activate` — they still count
  /// (any successful response proves the channel works for this device),
  /// but only once we actually have a result to show for it.
  void _confirmMethod() => unawaited(_secureStorage.writeYandexConfirmed(true));

  /// Persists/attaches the account key and emits the resolved state.
  Future<void> _emitResult(
    YandexChannelResult result, {
    String? activationKeyEntered,
  }) async {
    switch (result.status) {
      case YandexChannelStatus.ok:
        final resolvedKey =
            await _resolveAccountKey(result.accountKey, activationKeyEntered);
        final resultWithKey = resolvedKey == null
            ? result
            : YandexChannelResult(
                status: result.status,
                message: result.message,
                subscriptions: result.subscriptions,
                accountKey: resolvedKey,
                olcrtc: result.olcrtc,
              );
        _confirmMethod();
        unawaited(_secureStorage.writeYandexCachedResult(
          jsonEncode(resultWithKey.toCacheJson()),
        ));
        emit(YandexAccountLoaded(resultWithKey));
        break;
      case YandexChannelStatus.paymentRequired:
        final resolvedKey =
            await _resolveAccountKey(result.accountKey, activationKeyEntered);
        _confirmMethod();
        emit(YandexAccountPaymentRequired(
          result.message ?? 'Нет активной подписки.',
          accountKey: resolvedKey,
        ));
        break;
      case YandexChannelStatus.activationFailed:
        emit(YandexAccountError(
          result.message ?? 'Неверный код активации.',
        ));
        break;
      case YandexChannelStatus.authFailed:
        emit(YandexAccountError(
          result.message ?? 'Не удалось войти через Яндекс.',
        ));
        break;
      case YandexChannelStatus.promoFailed:
        emit(YandexAccountError(
          result.message ?? 'Промокод не найден или уже использован.',
        ));
        break;
      case YandexChannelStatus.awakeFailed:
        emit(YandexAccountAwakeFailed(
          result.message ?? 'Не удалось распознать комнату olcRTC.',
        ));
        break;
      case YandexChannelStatus.unknown:
        emit(const YandexAccountError('Неожиданный ответ сервера.'));
        break;
    }
  }

  /// Resets to the initial (unauthenticated) view, e.g. after "back".
  void reset() => emit(const YandexAccountInitial());

  void _log(String message) => appLog(_tag, message);
}
