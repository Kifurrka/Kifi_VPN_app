import 'dart:io';

import 'package:get_it/get_it.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:vless_vpn_app/core/constants/app_constants.dart';
import 'package:vless_vpn_app/core/storage/hive_box_opener.dart';
import 'package:vless_vpn_app/core/hiddify/hiddify_core_service.dart';
import 'package:vless_vpn_app/core/platform/platform_utils.dart';
import 'package:vless_vpn_app/core/utils/deep_link_service.dart';
import 'package:vless_vpn_app/core/utils/server_latency_tester.dart';
import 'package:vless_vpn_app/core/utils/server_pinger.dart';
import 'package:vless_vpn_app/core/utils/singbox_config_builder.dart';
import 'package:vless_vpn_app/core/services/tspu_forensic_service.dart';
import 'package:vless_vpn_app/core/services/tspu_verdict_compiler.dart';
import 'package:vless_vpn_app/core/services/vk_turn_calibration_service.dart';
import 'package:vless_vpn_app/core/services/secure_storage_service.dart';
import 'package:vless_vpn_app/core/services/vpn_command_gateway.dart';
import 'package:vless_vpn_app/core/services/vk_turn_proxy_access_service.dart';
import 'package:vless_vpn_app/core/utils/vk_turn_proxy_subscription_importer.dart';
import 'package:vless_vpn_app/core/utils/hysteria2_parser.dart';
import 'package:vless_vpn_app/core/utils/proxy_link_parser.dart';
import 'package:vless_vpn_app/core/utils/subscription_fetcher.dart';
import 'package:vless_vpn_app/core/utils/trojan_parser.dart';
import 'package:vless_vpn_app/core/utils/tuic_parser.dart';
import 'package:vless_vpn_app/core/utils/vless_parser.dart';
import 'package:vless_vpn_app/core/utils/vmess_parser.dart';
import 'package:vless_vpn_app/data/datasources/account_remote_datasource.dart';
import 'package:vless_vpn_app/data/datasources/yandex_channel_datasource.dart';
import 'package:vless_vpn_app/data/datasources/installed_apps_datasource.dart';
import 'package:vless_vpn_app/data/datasources/server_local_datasource.dart';
import 'package:vless_vpn_app/data/datasources/singbox_platform_datasource.dart';
import 'package:vless_vpn_app/data/datasources/singbox_platform_datasource_desktop.dart';
import 'package:vless_vpn_app/data/models/server_model.dart';
import 'package:vless_vpn_app/data/repositories/account_repository_impl.dart';
import 'package:vless_vpn_app/data/repositories/ephemeral_proxy_repository_impl.dart';
import 'package:vless_vpn_app/data/repositories/server_repository_impl.dart';
import 'package:vless_vpn_app/data/repositories/vpn_repository_impl.dart';
import 'package:vless_vpn_app/domain/repositories/account_repository.dart';
import 'package:vless_vpn_app/domain/repositories/ephemeral_proxy_repository.dart';
import 'package:vless_vpn_app/domain/repositories/server_repository.dart';
import 'package:vless_vpn_app/domain/repositories/vpn_repository.dart';
import 'package:vless_vpn_app/domain/usecases/add_server_from_link.dart';
import 'package:vless_vpn_app/domain/usecases/add_servers_from_subscription.dart';
import 'package:vless_vpn_app/domain/usecases/connect_vpn.dart';
import 'package:vless_vpn_app/domain/usecases/delete_server.dart';
import 'package:vless_vpn_app/domain/usecases/disconnect_vpn.dart';
import 'package:vless_vpn_app/domain/usecases/get_dev_settings.dart';
import 'package:vless_vpn_app/domain/usecases/get_tspu_audit_settings.dart';
import 'package:vless_vpn_app/domain/usecases/set_dev_settings.dart';
import 'package:vless_vpn_app/domain/usecases/set_tspu_audit_settings.dart';
import 'package:vless_vpn_app/domain/usecases/get_servers.dart';
import 'package:vless_vpn_app/domain/usecases/get_split_tunnel_config.dart';
import 'package:vless_vpn_app/domain/usecases/get_vpn_status.dart';
import 'package:vless_vpn_app/domain/usecases/get_vpn_status_stream.dart';
import 'package:vless_vpn_app/domain/usecases/get_vpn_traffic_stream.dart';
import 'package:vless_vpn_app/domain/usecases/reload_vpn.dart';
import 'package:vless_vpn_app/domain/usecases/set_split_tunnel_config.dart';
import 'package:vless_vpn_app/domain/usecases/update_server.dart';
import 'package:vless_vpn_app/domain/usecases/update_subscription.dart';
import 'package:vless_vpn_app/presentation/blocs/account/account_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/yandex_account/yandex_account_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/locale/locale_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/theme/theme_customization_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/server_list/server_list_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/split_tunnel/split_tunnel_cubit.dart';
import 'package:vless_vpn_app/presentation/blocs/vpn_connection/vpn_connection_bloc.dart';

final GetIt sl = GetIt.instance;

Future<void> initDependencies() async {
  try {
    await Hive.initFlutter();
  } catch (e, st) {
    throw StateError('Hive.initFlutter failed: $e\n$st');
  }

  Hive.registerAdapter(ServerModelAdapter());
  await openHiveBoxSafely<ServerModel>(AppConstants.serversBoxName);
  await openHiveBoxSafely<dynamic>(AppConstants.settingsBoxName);

  sl.registerLazySingleton<VlessParser>(() => const VlessParser());
  sl.registerLazySingleton<VmessParser>(() => const VmessParser());
  sl.registerLazySingleton<Hysteria2Parser>(() => const Hysteria2Parser());
  sl.registerLazySingleton<TrojanParser>(() => const TrojanParser());
  sl.registerLazySingleton<TuicParser>(() => const TuicParser());
  sl.registerLazySingleton<ProxyLinkParser>(
    () => ProxyLinkParser(
      vlessParser: sl<VlessParser>(),
      vmessParser: sl<VmessParser>(),
      hysteria2Parser: sl<Hysteria2Parser>(),
      trojanParser: sl<TrojanParser>(),
      tuicParser: sl<TuicParser>(),
    ),
  );
  sl.registerLazySingleton<SingBoxConfigBuilder>(() => const SingBoxConfigBuilder());
  sl.registerLazySingleton<ServerPinger>(() => const ServerPinger());
  sl.registerLazySingleton<DeepLinkService>(() => DeepLinkService());
  sl.registerLazySingleton<VkTurnProxyAccessService>(
    () => const VkTurnProxyAccessService(),
  );
  sl.registerLazySingleton<VkTurnProxySubscriptionImporter>(
    () => VkTurnProxySubscriptionImporter(
      access: sl<VkTurnProxyAccessService>(),
    ),
  );
  sl.registerLazySingleton<VpnCommandGateway>(
    () => VpnCommandGateway(sl<GetVpnStatus>()),
  );
  sl.registerLazySingleton<SubscriptionFetcher>(
    () => SubscriptionFetcher(
      linkParser: sl<ProxyLinkParser>(),
    ),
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
  sl.registerLazySingleton<ServerRepository>(
    () => ServerRepositoryImpl(sl<ServerLocalDatasource>()),
  );
  sl.registerLazySingleton<EphemeralProxyRepository>(
    () => EphemeralProxyRepositoryImpl(sl<SingBoxPlatformDatasource>()),
  );

  // Account backend
  sl.registerLazySingleton<SecureStorageService>(() => SecureStorageService());
  sl.registerLazySingleton<AccountRemoteDatasource>(
    () => AccountRemoteDatasource(secureStorage: sl<SecureStorageService>()),
  );
  sl.registerLazySingleton<AccountRepository>(
    () => AccountRepositoryImpl(
      sl<AccountRemoteDatasource>(),
      sl<SecureStorageService>(),
    ),
  );
  sl.registerLazySingleton<ServerLatencyTester>(
    () => ServerLatencyTester(
      sl<ServerPinger>(),
      sl<EphemeralProxyRepository>(),
      sl<SingBoxConfigBuilder>(),
    ),
  );

  sl.registerLazySingleton<TspuForensicService>(() => const TspuForensicService());
  sl.registerLazySingleton<TspuVerdictCompiler>(() => const TspuVerdictCompiler());

  sl.registerFactory(() => GetServers(sl<ServerRepository>()));
  sl.registerFactory(() => GetDevSettings(sl<ServerRepository>()));
  sl.registerFactory(() => SetDevSettings(sl<ServerRepository>()));
  sl.registerFactory(() => GetTspuAuditSettings(sl<ServerRepository>()));
  sl.registerFactory(() => SetTspuAuditSettings(sl<ServerRepository>()));
  sl.registerFactory(() => GetSplitTunnelConfig(sl<ServerRepository>()));
  sl.registerLazySingleton<VpnRepository>(
    () => VpnRepositoryImpl(
      sl<SingBoxPlatformDatasource>(),
      sl<SingBoxConfigBuilder>(),
      sl<GetSplitTunnelConfig>(),
    ),
  );

  sl.registerFactory(() => ConnectVpn(sl<VpnRepository>()));
  sl.registerFactory(() => DisconnectVpn(sl<VpnRepository>()));
  sl.registerFactory(() => ReloadVpn(sl<VpnRepository>()));
  sl.registerFactory(() => GetVpnStatus(sl<VpnRepository>()));
  sl.registerFactory(() => GetVpnStatusStream(sl<VpnRepository>()));
  sl.registerFactory(() => GetVpnTrafficStream(sl<VpnRepository>()));
  sl.registerLazySingleton<VkTurnCalibrationService>(
    () => VkTurnCalibrationService(
      getVpnStatus: sl<GetVpnStatus>(),
      reloadVpn: sl<ReloadVpn>(),
    ),
  );
  sl.registerFactory(
    () => AddServerFromLink(
      sl<ServerRepository>(),
      sl<ProxyLinkParser>(),
    ),
  );
  sl.registerFactory(
    () => AddServersFromSubscription(sl<ServerRepository>(), sl<SubscriptionFetcher>()),
  );
  sl.registerFactory(() => DeleteServer(sl<ServerRepository>()));
  sl.registerFactory(() => UpdateServer(sl<ServerRepository>()));
  sl.registerFactory(() => SetSplitTunnelConfig(sl<ServerRepository>()));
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
      reloadVpn: sl<ReloadVpn>(),
      getVpnStatus: sl<GetVpnStatus>(),
      getVpnStatusStream: sl<GetVpnStatusStream>(),
      getVpnTrafficStream: sl<GetVpnTrafficStream>(),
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
      latencyTester: sl<ServerLatencyTester>(),
      getDevSettings: sl<GetDevSettings>(),
      setDevSettings: sl<SetDevSettings>(),
      vpnCommandGateway: sl<VpnCommandGateway>(),
      getVpnStatus: sl<GetVpnStatus>(),
      getSplitTunnelConfig: sl<GetSplitTunnelConfig>(),
      ephemeralProxy: sl<EphemeralProxyRepository>(),
    ),
  );
  sl.registerFactory(
    () => SplitTunnelCubit(
      getSplitTunnelConfig: sl<GetSplitTunnelConfig>(),
      setSplitTunnelConfig: sl<SetSplitTunnelConfig>(),
      serverRepository: sl<ServerRepository>(),
    ),
  );

  sl.registerFactory(() => AccountCubit(sl<AccountRepository>()));

  sl.registerLazySingleton<YandexChannelDatasource>(
    () => YandexChannelDatasource(secureStorage: sl<SecureStorageService>()),
  );
  sl.registerFactory(
    () => YandexAccountCubit(
      sl<YandexChannelDatasource>(),
      sl<SecureStorageService>(),
    ),
  );

  sl.registerLazySingleton<LocaleCubit>(() => LocaleCubit());
  sl.registerLazySingleton<ThemeCustomizationCubit>(
    () => ThemeCustomizationCubit(),
  );
}
