import 'dart:io';

import 'package:get_it/get_it.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/hiddify/hiddify_core_service.dart';
import 'package:vless_vpn_app/core/platform/platform_utils.dart';
import 'package:vless_vpn_app/core/utils/deep_link_service.dart';
import 'package:vless_vpn_app/core/utils/server_pinger.dart';
import 'package:vless_vpn_app/core/utils/singbox_config_builder.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';
import 'package:vless_vpn_app/core/utils/vless_parser.dart';
import 'package:vless_vpn_app/data/datasources/installed_apps_datasource.dart';
import 'package:vless_vpn_app/data/datasources/server_local_datasource.dart';
import 'package:vless_vpn_app/data/datasources/singbox_platform_datasource.dart';
import 'package:vless_vpn_app/data/datasources/singbox_platform_datasource_desktop.dart';
import 'package:vless_vpn_app/data/models/server_model.dart';
import 'package:vless_vpn_app/data/repositories/server_repository_impl.dart';
import 'package:vless_vpn_app/data/repositories/vpn_repository_impl.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';
import 'package:vless_vpn_app/domain/repositories/vpn_repository.dart';
import 'package:vless_vpn_app/domain/usecases/add_server_from_link.dart';
import 'package:vless_vpn_app/domain/usecases/add_servers_from_subscription.dart';
import 'package:vless_vpn_app/domain/usecases/connect_vpn.dart';
import 'package:vless_vpn_app/domain/usecases/delete_server.dart';
import 'package:vless_vpn_app/domain/usecases/disconnect_vpn.dart';
import 'package:vless_vpn_app/domain/usecases/get_connection_settings.dart';
import 'package:vless_vpn_app/domain/usecases/set_connection_settings.dart';
import 'package:vless_vpn_app/domain/usecases/get_servers.dart';
import 'package:vless_vpn_app/domain/usecases/get_split_tunnel_config.dart';
import 'package:vless_vpn_app/domain/usecases/get_vpn_status_stream.dart';
import 'package:vless_vpn_app/domain/usecases/set_split_tunnel_config.dart';
import 'package:vless_vpn_app/domain/usecases/update_subscription.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/split_tunnel/split_tunnel_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';

final GetIt sl = GetIt.instance;

Future<void> initDependencies() async {
  await Hive.initFlutter();
  Hive.registerAdapter(ServerModelAdapter());
  await Hive.openBox<ServerModel>(AppConstants.serversBoxName);
  await Hive.openBox<dynamic>(AppConstants.settingsBoxName);

  sl.registerLazySingleton<VlessParser>(() => const VlessParser());
  sl.registerLazySingleton<SingBoxConfigBuilder>(() => const SingBoxConfigBuilder());
  sl.registerLazySingleton<ServerPinger>(() => const ServerPinger());
  sl.registerLazySingleton<DeepLinkService>(() => DeepLinkService());
  sl.registerLazySingleton<SubscriptionFetcher>(
    () => SubscriptionFetcher(parser: sl<VlessParser>()),
  );

  if (isDesktopVpn) {
    sl.registerLazySingleton<HiddifyCoreService>(() => HiddifyCoreService());
    sl.registerLazySingleton<SingBoxPlatformDatasource>(
      () => SingBoxPlatformDatasourceDesktop(sl<HiddifyCoreService>()),
    );
    if (Platform.isWindows) {
      sl.registerLazySingleton<InstalledAppsDatasource>(
        () => InstalledAppsDatasourceWindows(),
      );
    } else {
      sl.registerLazySingleton<InstalledAppsDatasource>(
        () => InstalledAppsDatasourceMacOS(),
      );
    }
  } else {
    sl.registerLazySingleton<SingBoxPlatformDatasource>(
      () => SingBoxPlatformDatasourceImpl(),
    );
    sl.registerLazySingleton<InstalledAppsDatasource>(
      () => InstalledAppsDatasourceAndroid(),
    );
  }

  sl.registerLazySingleton<ServerLocalDatasource>(
    () => ServerLocalDatasourceImpl(),
  );

  sl.registerLazySingleton<VpnRepository>(
    () => VpnRepositoryImpl(
      sl<SingBoxPlatformDatasource>(),
      sl<SingBoxConfigBuilder>(),
      sl<GetSplitTunnelConfig>(),
      sl<GetConnectionSettings>(),
    ),
  );
  sl.registerLazySingleton<ServerRepository>(
    () => ServerRepositoryImpl(sl<ServerLocalDatasource>()),
  );

  sl.registerFactory(() => ConnectVpn(sl<VpnRepository>()));
  sl.registerFactory(() => DisconnectVpn(sl<VpnRepository>()));
  sl.registerFactory(() => GetVpnStatusStream(sl<VpnRepository>()));
  sl.registerFactory(() => AddServerFromLink(sl<ServerRepository>(), sl<VlessParser>()));
  sl.registerFactory(
    () => AddServersFromSubscription(sl<ServerRepository>(), sl<SubscriptionFetcher>()),
  );
  sl.registerFactory(() => GetServers(sl<ServerRepository>()));
  sl.registerFactory(() => DeleteServer(sl<ServerRepository>()));
  sl.registerFactory(() => GetSplitTunnelConfig(sl<ServerRepository>()));
  sl.registerFactory(() => SetSplitTunnelConfig(sl<ServerRepository>()));
  sl.registerFactory(() => GetConnectionSettings(sl<ServerRepository>()));
  sl.registerFactory(() => SetConnectionSettings(sl<ServerRepository>()));
  sl.registerFactory(
    () => UpdateSubscription(
      sl<ServerRepository>(),
      sl<VpnRepository>(),
      sl<SubscriptionFetcher>(),
    ),
  );

  sl.registerFactory(
    () => VpnConnectionBloc(
      connectVpn: sl<ConnectVpn>(),
      disconnectVpn: sl<DisconnectVpn>(),
      getVpnStatusStream: sl<GetVpnStatusStream>(),
      serverRepository: sl<ServerRepository>(),
    ),
  );
  sl.registerFactory(
    () => ServerListCubit(
      getServers: sl<GetServers>(),
      addServerFromLink: sl<AddServerFromLink>(),
      addServersFromSubscription: sl<AddServersFromSubscription>(),
      updateSubscription: sl<UpdateSubscription>(),
      deleteServer: sl<DeleteServer>(),
      serverRepository: sl<ServerRepository>(),
      deepLinkService: sl<DeepLinkService>(),
      serverPinger: sl<ServerPinger>(),
    ),
  );
  sl.registerFactory(
    () => SplitTunnelCubit(
      getSplitTunnelConfig: sl<GetSplitTunnelConfig>(),
      setSplitTunnelConfig: sl<SetSplitTunnelConfig>(),
      serverRepository: sl<ServerRepository>(),
    ),
  );

  sl.registerLazySingleton<LocaleCubit>(() => LocaleCubit());
}
