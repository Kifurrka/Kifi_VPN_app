import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:vless_vpn_app/core/di/injection.dart';
import 'package:vless_vpn_app/core/localization/app_strings.dart';
import 'package:vless_vpn_app/core/router/app_router.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/theme/theme_customization_cubit.dart';

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<LocaleCubit>(create: (_) => sl<LocaleCubit>()),
        BlocProvider<ThemeCustomizationCubit>(
          create: (_) => sl<ThemeCustomizationCubit>(),
        ),
      ],
      child: BlocBuilder<LocaleCubit, AppLanguage>(
        builder: (context, language) {
          return BlocBuilder<ThemeCustomizationCubit, CustomThemeColors>(
            builder: (context, custom) {
              return MaterialApp.router(
                // Re-key on language change so the whole subtree rebuilds and
                // picks up the new localized strings.
                key: ValueKey(language),
                title: 'KIFI VPN',
                debugShowCheckedModeBanner: false,
                locale: language.locale,
                supportedLocales: const [Locale('en'), Locale('ru')],
                localizationsDelegates: const [
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                theme: AppTheme.light(
                  primary: custom.primary,
                  accent: custom.accent,
                  connected: custom.connected,
                  connecting: custom.connecting,
                  disconnected: custom.disconnected,
                ),
                darkTheme: AppTheme.dark(
                  primary: custom.primary,
                  accent: custom.accent,
                  connected: custom.connected,
                  connecting: custom.connecting,
                  disconnected: custom.disconnected,
                ),
                themeMode: ThemeMode.system,
                routerConfig: appRouter,
              );
            },
          );
        },
      ),
    );
  }
}
