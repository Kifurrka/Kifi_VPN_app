class AppConstants {
  AppConstants._();

  static const String appName = 'KIFI VPN';
  static const String deepLinkScheme = 'vpnapp';
  static const String deepLinkHost = 'add';

  // Platform channel identifiers
  static const String methodChannelName = 'com.vpnapp/singbox';
  static const String eventChannelName = 'com.vpnapp/singbox/status';
  static const String trafficChannelName = 'com.vpnapp/singbox/traffic';

  // Hive box names
  static const String serversBoxName = 'servers_box';
  static const String settingsBoxName = 'settings_box';
  static const String splitTunnelBoxName = 'split_tunnel_box';

  // Settings keys
  static const String selectedServerIdKey = 'selected_server_id';
  static const String splitTunnelModeKey = 'split_tunnel_mode';
  static const String splitTunnelPackagesKey = 'split_tunnel_packages';
  static const String themeKey = 'theme_mode';

  // Localization
  static const String languageKey = 'app_language';

  // First-launch flag (notification permission prompt)
  static const String firstLaunchKey = 'first_launch_done';

  // Split tunnel UI preference: pin enabled apps to the top of the list
  static const String pinEnabledAppsKey = 'pin_enabled_apps';

  // Anti-DPI / connection settings keys
  static const String antiDpiMtuKey = 'anti_dpi_mtu';
  static const String fragmentEnabledKey = 'fragment_enabled';

  // Anti-DPI defaults
  static const int defaultMtu = 1500;

  // Subscription auto-update keys
  static const String subscriptionUrlKey        = 'subscription_url';
  static const String subscriptionLastUpdateKey = 'subscription_last_update';
  static const String subscriptionRefreshIntervalKey = 'subscription_refresh_interval_min';
  static const String subscriptionGroupOrderKey = 'subscription_group_order';

  // How old a subscription must be before auto-refresh triggers (in minutes)
  static const int subscriptionRefreshIntervalMin = 60;

  /// User-selectable subscription auto-refresh intervals (minutes). 0 = off.
  static const List<int> subscriptionRefreshIntervalOptions = [
    0, 15, 30, 60, 180, 360, 1440,
  ];

  // sing-box TUN config
  static const String tunAddress  = '172.19.0.1/30';
  static const String tunAddress6 = 'fdfe:dcba:9876::1/126';
  static const int tunMtu = 1420;
  static const int dnsPort = 6450;
  static const int mixedPort = 6480;

  // Dev settings (urltest probes)
  static const String devSettingsPingTargetKey = 'dev_ping_target';
  static const String devSettingsCustomPingUrlKey = 'dev_custom_ping_url';
  static const String devSettingsUrlTestTimeoutKey = 'dev_urltest_timeout_sec';
  static const String devSettingsAutoPingOnStartupKey = 'auto_ping_on_startup';
  static const String devSettingsPingGreenMaxKey = 'ping_green_max_ms';
  static const String devSettingsPingYellowMaxKey = 'ping_yellow_max_ms';
  static const String devSettingsUnlockedKey = 'dev_settings_unlocked';

  /// sing-box urltest group tag for batch latency probes.
  static const String urlTestGroupTag = 'latency-test';
}
