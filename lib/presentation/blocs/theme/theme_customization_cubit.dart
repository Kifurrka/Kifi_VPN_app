import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';

/// User overrides for the app's key theme colors. Null fields fall back to
/// [AppTheme]'s defaults.
///
/// Scope note: this flows through anything that reads colors via
/// `Theme.of(context)` / `context.colors` (buttons, switches, the nav bar,
/// focus borders, status chips built from these fields, etc). It does
/// *not* reach the many places in the app that reference `AppColors.primary`
/// /`AppColors.accent`/etc. directly as compile-time constants (`const
/// Icon(color: AppColors.primary)`) — those can't be reassigned at runtime
/// without dropping `const` at each call site across the codebase, which is
/// a much larger refactor than this feature covers.
class CustomThemeColors extends Equatable {
  final Color? primary;
  final Color? accent;
  final Color? connected;
  final Color? connecting;
  final Color? disconnected;

  const CustomThemeColors({
    this.primary,
    this.accent,
    this.connected,
    this.connecting,
    this.disconnected,
  });

  static const empty = CustomThemeColors();

  bool get isCustomized =>
      primary != null ||
      accent != null ||
      connected != null ||
      connecting != null ||
      disconnected != null;

  CustomThemeColors copyWith({
    Color? primary,
    Color? accent,
    Color? connected,
    Color? connecting,
    Color? disconnected,
  }) {
    return CustomThemeColors(
      primary: primary ?? this.primary,
      accent: accent ?? this.accent,
      connected: connected ?? this.connected,
      connecting: connecting ?? this.connecting,
      disconnected: disconnected ?? this.disconnected,
    );
  }

  @override
  List<Object?> get props =>
      [primary, accent, connected, connecting, disconnected];
}

/// Persists and exposes the user's custom theme colors. Provided once at
/// the app root so `MaterialApp.router`'s `theme`/`darkTheme` can rebuild
/// whenever it changes.
class ThemeCustomizationCubit extends Cubit<CustomThemeColors> {
  ThemeCustomizationCubit() : super(_load());

  static Box get _box => Hive.box<dynamic>(AppConstants.settingsBoxName);

  static Color? _readColor(String key) {
    final value = _box.get(key) as int?;
    return value == null ? null : Color(value);
  }

  static CustomThemeColors _load() {
    return CustomThemeColors(
      primary: _readColor(AppConstants.themeCustomPrimaryKey),
      accent: _readColor(AppConstants.themeCustomAccentKey),
      connected: _readColor(AppConstants.themeCustomConnectedKey),
      connecting: _readColor(AppConstants.themeCustomConnectingKey),
      disconnected: _readColor(AppConstants.themeCustomDisconnectedKey),
    );
  }

  Future<void> setPrimary(Color? color) =>
      _setAndPersist(AppConstants.themeCustomPrimaryKey, color,
          (c) => state.copyWith(primary: c));

  Future<void> setAccent(Color? color) =>
      _setAndPersist(AppConstants.themeCustomAccentKey, color,
          (c) => state.copyWith(accent: c));

  Future<void> setConnected(Color? color) =>
      _setAndPersist(AppConstants.themeCustomConnectedKey, color,
          (c) => state.copyWith(connected: c));

  Future<void> setConnecting(Color? color) =>
      _setAndPersist(AppConstants.themeCustomConnectingKey, color,
          (c) => state.copyWith(connecting: c));

  Future<void> setDisconnected(Color? color) =>
      _setAndPersist(AppConstants.themeCustomDisconnectedKey, color,
          (c) => state.copyWith(disconnected: c));

  Future<void> resetAll() async {
    for (final key in const [
      AppConstants.themeCustomPrimaryKey,
      AppConstants.themeCustomAccentKey,
      AppConstants.themeCustomConnectedKey,
      AppConstants.themeCustomConnectingKey,
      AppConstants.themeCustomDisconnectedKey,
    ]) {
      await _box.delete(key);
    }
    emit(CustomThemeColors.empty);
  }

  Future<void> _setAndPersist(
    String key,
    Color? color,
    CustomThemeColors Function(Color?) apply,
  ) async {
    if (color == null) {
      await _box.delete(key);
    } else {
      await _box.put(key, color.toARGB32());
    }
    emit(apply(color));
  }
}
