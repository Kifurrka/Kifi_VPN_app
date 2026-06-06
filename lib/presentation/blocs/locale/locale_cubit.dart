import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/localization/app_strings.dart';

/// Holds the active [AppLanguage] and persists it in the settings box.
class LocaleCubit extends Cubit<AppLanguage> {
  LocaleCubit() : super(_initialLanguage());

  static AppLanguage _initialLanguage() {
    try {
      final box = Hive.box<dynamic>(AppConstants.settingsBoxName);
      return AppLanguage.fromCode(box.get(AppConstants.languageKey) as String?);
    } catch (_) {
      return AppLanguage.en;
    }
  }

  AppStrings get strings => AppStrings.of(state);

  Future<void> setLanguage(AppLanguage language) async {
    if (language == state) return;
    try {
      final box = Hive.box<dynamic>(AppConstants.settingsBoxName);
      await box.put(AppConstants.languageKey, language.code);
    } catch (_) {
      // Persistence failures are non-fatal.
    }
    emit(language);
  }
}

extension LocaleContextX on BuildContext {
  /// Localized UI strings for the active language.
  AppStrings get strings =>
      AppStrings.of(read<LocaleCubit>().state);
}
