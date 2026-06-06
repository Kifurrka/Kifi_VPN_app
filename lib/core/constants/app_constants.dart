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
  static const String fragmentLengthKey = 'fragment_length';
  static const String fragmentIntervalKey = 'fragment_interval';

  // Anti-DPI defaults
  static const int defaultMtu = 1500;
  static const String defaultFragmentLength = '10-20';
  static const String defaultFragmentInterval = '10-20';

  // Subscription auto-update keys
  static const String subscriptionUrlKey        = 'subscription_url';
  static const String subscriptionLastUpdateKey = 'subscription_last_update';

  // How old a subscription must be before auto-refresh triggers (in minutes)
  static const int subscriptionRefreshIntervalMin = 60;

  // sing-box TUN config
  static const String tunAddress  = '172.19.0.1/30';
  static const String tunAddress6 = 'fdfe:dcba:9876::1/126';
  static const int tunMtu = 1420;
  static const int dnsPort = 6450;
  static const int mixedPort = 6480;
}
