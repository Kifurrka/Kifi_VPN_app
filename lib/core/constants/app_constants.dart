class AppConstants {
  AppConstants._();

  /// Build-time flavor switch. Pass `--dart-define=ACCOUNT_ENABLED=false`
  /// to produce a plain VPN client with no account / login / payment UI.
  /// Defaults to true (full build).
  static const bool accountEnabled =
      bool.fromEnvironment('ACCOUNT_ENABLED', defaultValue: true);

  static const String appName = 'KIFI VPN';
  static const String deepLinkScheme = 'kifivpn';
  /// Pre-rename scheme (was `deepLinkScheme` until the Yandex OAuth
  /// integration required `kifivpn`). Bot-issued links using the old scheme
  /// are already out in the wild, so every non-OAuth deep-link check must
  /// keep accepting it — only the new `oauth-callback` host is kifivpn-only.
  static const String legacyDeepLinkScheme = 'vpnapp';
  static const String deepLinkHost = 'add';
  static const String oauthCallbackHost = 'oauth-callback';

  // Platform channel identifiers
  static const String methodChannelName = 'com.vpnapp/singbox';
  static const String eventChannelName = 'com.vpnapp/singbox/status';
  static const String trafficChannelName = 'com.vpnapp/singbox/traffic';
  static const String notificationActionChannelName =
      'com.vpnapp/singbox/notification_action';

  // VK TURN proxy (Go c-shared + JNI)
  static const String vkTurnProxyChannelName = 'com.vpnapp/vk_turn_proxy';
  static const String vkTurnProxyEventChannelName =
      'com.vpnapp/vk_turn_proxy/events';

  // Tunnel / VK TURN proxy settings (stored in settingsBoxName)
  static const String tunnelVpsIpKey = 'tunnel_vps_ip';
  static const String tunnelSessionUuidKey = 'tunnel_session_uuid';
  static const String tunnelVkLinkKey = 'tunnel_vk_link';
  static const String tunnelWgPrivateKeyKey = 'tunnel_wg_private_key';
  static const String tunnelWgPeerPublicKeyKey = 'tunnel_wg_peer_public_key';
  static const String tunnelWgLocalAddressKey = 'tunnel_wg_local_address';

  // Legacy Hive keys (migration only — do not use in new code)
  static const String legacyVkBridgeVpsIPKey = 'vk_bridge_vps_ip';
  static const String legacyVkBridgeUuidKey = 'vk_bridge_uuid';
  static const String legacyVkBridgeJoinHashKey = 'vk_bridge_join_hash';

  // VK TURN proxy advanced settings
  static const String tunnelUseWbKey = 'tunnel_use_wb';
  static const String tunnelStreamCountKey = 'tunnel_stream_count';
  static const String tunnelTurnUdpKey = 'tunnel_turn_udp';
  static const String tunnelTurnHostKey = 'tunnel_turn_host';
  static const String tunnelTurnPortKey = 'tunnel_turn_port';
  static const String tunnelManualCaptchaKey = 'tunnel_manual_captcha';
  static const String tunnelDebugKey = 'tunnel_debug';
  static const String tunnelNoDtlsKey = 'tunnel_no_dtls';
  static const String tunnelTileCollapsedKey = 'tunnel_tile_collapsed';
  static const String tunnelMtuKey = 'tunnel_mtu';

  static const String vkTurnProxyServerId = '__vk_turn_proxy__';

  static const String vkTurnProxyListenAddr = '127.0.0.1:9000';
  static const int vkTurnParallelTunnels = 16;
  static const int vkTurnHubListenPorts = 1;
  static const int vkTurnListenBasePort = 9000;
  static int vkTurnListenPort(int i) => vkTurnListenBasePort + i;
  static String vkTurnWgOutboundTag(int i) => 'wg-out-$i';
  static const String vkTurnListenAddrRange = '127.0.0.1:9000';
  static const int vkTurnProxyMtu = 1360;
  static const int vkTurnProxyMinMtu = 576;
  static const int vkTurnProxyMaxMtu = 1500;
  /// Upper bound for MTU calibration — Ethernet 1500 is cut on most mobile/WG paths.
  static const int vkTurnCalibrationMaxMtu = 1420;
  static const int vkTurnProxyMtuStep = 5;
  static const int vkTurnProxyDefaultStreams = 16;
  static const int vkTurnProxyMaxStreams = 22;

  /// Rounds [value] to the nearest multiple of [vkTurnProxyMtuStep].
  static int snapVkTurnMtu(int value) {
    final clamped = value.clamp(vkTurnProxyMinMtu, vkTurnProxyMaxMtu);
    final stepped =
        (clamped / vkTurnProxyMtuStep).round() * vkTurnProxyMtuStep;
    return stepped.clamp(vkTurnProxyMinMtu, vkTurnProxyMaxMtu);
  }
  static const int vkTurnProxyServerPort = 56000;
  static const String vkTurnScheme = 'vk-turn';
  static const String vkTurnProxyDefaultDns = '1.1.1.1';

  // olcRTC (new WebRTC/SOCKS transport)
  static const String olcrtcScheme = 'olcrtc';
  static const String olcrtcDefaultCarrier = 'wbstream';
  static const String olcrtcDefaultTransport = 'datachannel';
  static const String olcrtcDefaultDns = '8.8.8.8:53';
  static const int olcrtcDefaultSocksPort = 10809;
  /// Subscription group and ephemeral server id for the wake-on-demand olcRTC
  /// entry that appears as an ordinary subscription tile.
  static const String olcrtcGroupId = 'olcRTC';
  static const String olcrtcLiveServerId = 'olcrtc-live';
  /// Connect/send timeout for the /olcrtc/wake call. Kept short so a
  /// whitelist-blocked account host on LTE fails over to the cached uri fast
  /// instead of hanging on the full account-API timeout.
  static const Duration olcrtcWakeConnectTimeout = Duration(seconds: 5);

  // VK TURN profile fields (Hive)
  static const String tunnelProfileTurnPortKey = 'tunnel_profile_turn_port';
  static const String tunnelTurnModeKey = 'tunnel_turn_mode';
  static const String tunnelTurnPeerTypeKey = 'tunnel_turn_peer_type';
  static const String tunnelProfileNameKey = 'tunnel_profile_name';
  static const String tunnelDnsServerKey = 'tunnel_dns_server';

  // Hive box names
  static const String serversBoxName = 'servers_box';
  static const String settingsBoxName = 'settings_box';
  static const String splitTunnelBoxName = 'split_tunnel_box';

  // Settings keys
  static const String selectedServerIdKey = 'selected_server_id';
  static const String splitTunnelModeKey = 'split_tunnel_mode';
  static const String splitTunnelPackagesKey = 'split_tunnel_packages';
  static const String themeKey = 'theme_mode';

  // Custom theme color overrides (ARGB ints); unset = use AppTheme default.
  static const String themeCustomPrimaryKey = 'theme_custom_primary';
  static const String themeCustomAccentKey = 'theme_custom_accent';
  static const String themeCustomConnectedKey = 'theme_custom_connected';
  static const String themeCustomConnectingKey = 'theme_custom_connecting';
  static const String themeCustomDisconnectedKey = 'theme_custom_disconnected';

  // Localization
  static const String languageKey = 'app_language';

  // First-launch flag (notification permission prompt)
  static const String firstLaunchKey = 'first_launch_done';

  /// System notification when VPN health degrades (code kept; toggle off for now).
  static const bool vpnReconnectNotificationsEnabled = false;

  // Split tunnel UI preference: pin enabled apps to the top of the list
  static const String pinEnabledAppsKey = 'pin_enabled_apps';

  // Subscription auto-update keys
  static const String subscriptionUrlKey        = 'subscription_url';
  static const String subscriptionLastUpdateKey = 'subscription_last_update';
  static const String subscriptionRefreshIntervalKey = 'subscription_refresh_interval_min';
  static const String subscriptionGroupOrderKey = 'subscription_group_order';

  // How old a subscription must be before auto-refresh triggers (in
  // minutes). Default is once a day.
  static const int subscriptionRefreshIntervalMin = 1440;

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
  static const String devSettingsServerSortModeKey = 'dev_server_sort_mode';
  static const String devSettingsPingCacheTtlKey = 'dev_ping_cache_ttl_min';
  static const String devSettingsConfigEditingKey = 'dev_config_editing_enabled';

  /// Max servers per batch urltest probe config.
  static const int pingBatchChunkSize = 50;

  /// Max XHTTP HEAD probes between non-XHTTP batch urltest chunks.
  static const int pingXhttpInterleavePerChunk = 2;

  /// Cap for XHTTP HEAD probe — avoids long hangs per dead server.
  static const int pingHeadProbeMaxSec = 5;

  static const String devSettingsPingNodeEnabledKey = 'dev_ping_node_enabled';
  static const String devSettingsVkTurnSectionVisibleKey =
      'dev_vk_turn_section_visible';
  static const String devSettingsVkTurnUnlockedKey = 'dev_vk_turn_unlocked';
  static const String devSettingsXhttpHiddenGroupsKey = 'dev_xhttp_hidden_groups';

  /// Deep link host/path for VK TURN unlock stub (`vpnapp://unlock/vk-turn`).
  static const String vkTurnProxyUnlockDeepLinkHost = 'unlock';
  static const String vkTurnProxyUnlockDeepLinkPath = 'vk-turn';
  static const String vkTurnProxyUnlockDeepLinkStub =
      '$deepLinkScheme://$vkTurnProxyUnlockDeepLinkHost/$vkTurnProxyUnlockDeepLinkPath';

  // Ping cache (persisted measurements)
  static const String pingCacheAtKey = 'ping_cache_at';
  static const String pingCacheNodeKey = 'ping_cache_node';
  static const String pingCacheTargetKey = 'ping_cache_target';
  static const String pingCacheTargetNameKey = 'ping_cache_target_name';
  static const String lastRecommendedServerIdKey = 'last_recommended_server_id';

  /// Subscription group ids owned by the linked account (non-deletable).
  static const String accountOwnedGroupIdsKey = 'account_owned_group_ids';

  // TSPU network audit settings
  static const String tspuAuditRuvdsIpKey = 'tspu_audit_ruvds_ip';
  static const String tspuAuditForeignIpKey = 'tspu_audit_foreign_ip';
  static const String tspuAuditCustomPortKey = 'tspu_audit_custom_port';
  static const String tspuAuditBalancerIpKey = 'tspu_audit_balancer_ip';
  static const String tspuAuditFrontingHostKey = 'tspu_audit_fronting_host';
  static const String tspuAuditTimeoutSecKey = 'tspu_audit_timeout_sec';
  static const String tspuAuditSystemDnsHostsKey = 'tspu_audit_system_dns_hosts';
  static const String tspuAuditDnsServersKey = 'tspu_audit_dns_servers';
  static const String tspuAuditWhitelistUrlsKey = 'tspu_audit_whitelist_urls';

  /// sing-box urltest group tag for batch latency probes.
  static const String urlTestGroupTag = 'latency-test';

  // Account backend
  static const String accountApiBaseUrl = 'https://tgapp.k1f1.xyz/api';
  static const Duration accountApiTimeout = Duration(seconds: 20);

  /// How often to poll `GET /device/status` while waiting for the link.
  static const Duration deviceLinkPollInterval = Duration(seconds: 2);

  /// Give up polling for a device link after this long.
  static const Duration deviceLinkPollTimeout = Duration(minutes: 5);

  // ── Anonymous Yandex-form account channel ─────────────────────────────
  // See server integration doc: RSA-OAEP+AES-GCM encrypted requests routed
  // through a public Yandex Form, responses picked up from a public
  // Yandex.Disk folder.
  static const String yandexChannelBaseUrl =
      'https://yandex.k1f1.xyz/api/webhooks/yandex-form';

  /// Bundled fallback for `GET $yandexChannelBaseUrl/public-key`.
  ///
  /// That endpoint is a direct connection to the operator's own VPS
  /// (`yandex.k1f1.xyz` is just a hostname — it is not actually Yandex
  /// infrastructure), unlike every other call in this flow, which only ever
  /// touches genuine `*.yandex.ru`/`*.yandex.net` hosts. Mobile-carrier
  /// "free/whitelisted" data plans that pass through real Yandex traffic
  /// have been observed timing out on this one direct call. Since the key
  /// only changes when the operator rotates it manually, bundling the last
  /// known value lets the whole login flow work without ever touching the
  /// VPS directly; a live refresh is still attempted opportunistically in
  /// the background to pick up rotations, but never blocks login.
  static const String yandexChannelDefaultPublicKeyPem =
      '-----BEGIN PUBLIC KEY-----\n'
      'MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAm3xEkNbUSDu+IKzxFsMS\n'
      'PsSSCoDS13UcMH9qHMsbr27vyJ1ClrMRYPYSnFghe1wZIcB5OW+adCszuMa5+Jgh\n'
      'FqRwMqfNK4OJUNppvO4W1KT/gq166dlWprte6XFClYt4GNLrVCtNZVliq6w9K/Da\n'
      'Vi8tZf+eUKVw4PNDBfZPFPs3ANKir1Essy1iMCh5L5SuwIqoKj2GOtKW2S67qNY0\n'
      '8Js53ucKOmHFOHBBzFO+JHWzbYbpsukA3vXHMGwHd+617iExPPEPdK6RAwknEnpd\n'
      '6YUtpAWpf9W7a/L1JTkgTOy8Us4zUwqI8Aqou1c+oWXJ4WkZJhrrMLRt02lqCpuK\n'
      'eQIDAQAB\n'
      '-----END PUBLIC KEY-----\n';
  static const String yandexChannelDefaultDiskFolder =
      'https://disk.yandex.ru/d/--GMT81at0vFyQ';

  /// Public Yandex Form the client submits (via prefilled query params) to
  /// reach the webhook. The webhook path secret itself is baked into the
  /// form's own integration and is never exposed to the client.
  static const String yandexChannelFormUrl =
      'https://forms.yandex.ru/u/6a636b414936398315c66b49/';

  /// Maps request fields to the form's `answer_short_text_<id>` field names.
  static const String yandexChannelFieldFileId =
      'answer_short_text_9008984155304220';
  static const String yandexChannelFieldEncryptedSecretKey =
      'answer_short_text_9008984155321272';
  static const String yandexChannelFieldDeviceUuid =
      'answer_short_text_9008984155332448';
  static const String yandexChannelFieldCommand =
      'answer_short_text_9008984155347322';
  static const String yandexChannelFieldActivationKey =
      'answer_short_text_9008984155362680';
  static const String yandexChannelFieldYandexAuthCode =
      'answer_short_text_9008984155379890';
  static const String yandexChannelFieldPromoCode =
      'answer_short_text_9008984191197072';
  static const String yandexChannelFieldOlcrtcRoom =
      'answer_short_text_9008984192461716';
  static const String yandexChannelFieldOlcrtcTransport =
      'answer_short_text_9008984192468944';

  static const Duration yandexChannelHttpTimeout = Duration(seconds: 15);

  /// How long (and how often) to poll Yandex.Disk for the encrypted response
  /// file after submitting the form.
  //
  // Server-side publishing has since sped up considerably (the ~3.5 min lag
  // observed early on is gone), so poll tightly for a snappy feel. The
  // 5-minute ceiling stays as a safety net for an occasional slow webhook,
  // not the expected case.
  static const Duration yandexChannelDiskPollTimeout = Duration(minutes: 5);
  static const Duration yandexChannelDiskPollInterval =
      Duration(milliseconds: 800);

  // Yandex OAuth (yandex_auth command)
  static const String yandexOAuthClientId =
      'd83141e766ec4d8483041b8089fd9686';
  static const String yandexOAuthRedirectUri =
      '$deepLinkScheme://$oauthCallbackHost';
  static const String yandexOAuthAuthorizeUrl =
      'https://oauth.yandex.ru/authorize'
      '?response_type=code'
      '&client_id=$yandexOAuthClientId'
      '&redirect_uri=$yandexOAuthRedirectUri';
}
