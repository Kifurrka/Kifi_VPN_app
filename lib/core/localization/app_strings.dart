import 'package:flutter/widgets.dart';

/// Supported UI languages.
enum AppLanguage {
  en,
  ru;

  String get code => switch (this) {
        AppLanguage.en => 'en',
        AppLanguage.ru => 'ru',
      };

  Locale get locale => Locale(code);

  /// Human-readable name shown in the language picker.
  String get displayName => switch (this) {
        AppLanguage.en => 'English',
        AppLanguage.ru => 'Русский',
      };

  static AppLanguage fromCode(String? code) => switch (code) {
        'ru' => AppLanguage.ru,
        _ => AppLanguage.en,
      };
}

/// Centralized UI strings. Edit text here (and in [AppStringsRu]) to change
/// every label, button and message across the Flutter UI in one place.
///
/// Native Android notification texts live in
/// `android/app/src/main/res/values{,-ru}/strings.xml`.
abstract class AppStrings {
  const AppStrings();

  static AppStrings of(AppLanguage language) => switch (language) {
        AppLanguage.en => const AppStringsEn(),
        AppLanguage.ru => const AppStringsRu(),
      };

  // ── Brand ────────────────────────────────────────────────────────────
  String get appName => 'KIFI VPN';
  String get appTagline;

  // ── Navigation ───────────────────────────────────────────────────────
  String get navHome;
  String get navNodes;
  String get navSplit;
  String get navConfig;

  // ── Home / connection status ─────────────────────────────────────────
  String get statusStandby;
  String get statusConnecting;
  String get statusConnected;
  String get statusDisconnecting;
  String get statusError;
  String get uptime;
  String get selectNode;
  String get selectNodeFirst;
  String get addSubscription;
  String errorPrefix(String message);

  // ── Nodes ────────────────────────────────────────────────────────────
  String get nodesTitle;
  String get refreshSubscription;
  String get add;
  String get pingAll;
  String get pingSubscription;
  String get restoringVpn;
  String get pingTargetLabel;
  String get pingTargetTelegram;
  String get pingTargetGoogle;
  String get pingThresholdLabel;
  String pingThresholdSubtitle(int greenMax, int yellowMax);
  String get pingThresholdGreenLegend;
  String get pingThresholdYellowLegend;
  String get pingThresholdRedLegend;
  String get targetPingSkippedVpn;
  String get pinging;
  String get noNodesTitle;
  String get noNodesSubtitle;
  String get addNode;
  String get nodeAdded;
  String nodesImported(int count);
  String subscriptionImportSummary({
    required int imported,
    required int unknownSkipped,
    required int parseFailed,
  });
  String subscriptionSkippedUnknown(int count);
  String nodesUpdated(int count);
  String get subscriptionUpToDate;
  String removed(String name);
  String get undo;
  String get disconnectBeforeSwitching;
  String get collapseGroup;
  String get expandGroup;
  String get switchingNode;
  String get directLinks;
  String get subscriptionGroup;
  String serverCount(int count);
  String get retry;
  String get deleteSubscription;
  String get moveSubscriptionToTop;
  String get deleteSubscriptionConfirm;
  String deleteGroupConfirm(int count);
  String get deleteDirectLinks;
  String get delete;
  String get cancel;
  String get nothingToImport;

  // ── Split tunneling ──────────────────────────────────────────────────
  String get splitTitle;
  String searchHint(bool isDesktop);
  String excludeLabel(bool isDesktop);
  String includeLabel(bool isDesktop);
  String loadingLabel(bool isDesktop);
  String couldNotLoadApps(String error);
  String get autoConfigure;
  String autoConfigureDone(int count);

  // ── Config / settings ────────────────────────────────────────────────
  String get configTitle;
  String get vpnModuleSection;
  String get splitTunneling;
  String routingSubtitle(bool isDesktop);
  String get appearanceSection;
  String get theme;
  String get language;
  String get pingSettingsSection;
  String get autoPingOnStartup;
  String get autoPingOnStartupSubtitle;
  String get serverSortModeLabel;
  String serverSortModeName(String mode);
  String get pingCacheTtlLabel;
  String pingCacheTtlName(int minutes);
  String get pingNodeEnabledLabel;
  String get pingNodeEnabledSubtitle;
  String get recommendedServerLabel;
  String get recommendedServerSubtitle;
  String get pinEnabledApps;
  String get pinEnabledAppsSubtitle;
  String get subscriptionsSection;
  String get subscriptionRefreshInterval;
  String subscriptionRefreshIntervalLabel(int minutes);
  String get systemInfoSection;
  String get version;
  // ── Dev settings ─────────────────────────────────────────────────────
  String get devSettingsTitle;
  String get devSettingsPingSection;
  String get devSettingsCustomUrlSection;
  String get devSettingsCustomUrlLabel;
  String get devSettingsCustomUrlHint;
  String get devSettingsCustomUrlHelp;
  String get devSettingsTimeoutSection;
  String get devSettingsTimeoutLabel;
  String get backToSettings;
  String get devSettingsUnlocked;
  String get devSettingsNavSubtitle;
  String get configEditingTitle;
  String get configEditingSubtitle;
  String get vkTurnProxyLockedTitle;
  String get vkTurnProxyLockedSubtitle;
  String get vkTurnProxyDevSectionTitle;
  String get vkTurnProxySectionVisibleLabel;
  String get vkTurnProxySectionVisibleSubtitle;
  String vkTurnProxyUnlockStatusLabel(bool unlocked);
  String vkTurnProxyUnlockLinkHint(String stubLink);
  String get vkTurnProxyTunnelParamsTitle;
  String get vkTurnProxyTunnelParamsHelp;
  String get vkTurnProxyTunnelParamsRequiresProfile;
  String get vkTurnProxyTurnUdpLabel;
  String get vkTurnProxyTurnUdpSubtitle;
  String get vkTurnProxyMtuLabel;
  String get vkTurnProxyStreamsLabel;
  String get vkTurnCalibrationTitle;
  String get vkTurnCalibrationSubtitle;
  String get vkTurnCalibrationDisclaimer;
  String get vkTurnCalibrationNoProfile;
  String get vkTurnCalibrationRequiresConnect;
  String get vkTurnCalibrationRefreshSession;
  String get vkTurnCalibrationRun;
  String get vkTurnCalibrationRunning;
  String get vkTurnCalibrationDisconnecting;
  String get vkTurnCalibrationCancel;
  String get vkTurnCalibrationCaptchaHint;
  String get vkTurnCalibrationOpenCaptcha;
  String get vkTurnCalibrationResultTitle;
  String get vkTurnCalibrationOriginal;
  String get vkTurnCalibrationRecommended;
  String get vkTurnCalibrationApply;
  String get vkTurnCalibrationApplied;
  String get vkTurnCalibrationCopyReport;
  String get vkTurnCalibrationReportCopied;
  String get vkTurnCalibrationReportTitle;
  String get vkTurnCalibrationReportLogs;
  String get vkTurnCalibrationEntryTitle;
  String get vkTurnCalibrationEntrySubtitle;
  String get vkTurnCalibrationBlocked;
  String get vkTurnProxyUnlocked;
  String get vkTurnSubBadge;
  String get vkTurnSubDescription;
  String get vkTurnUnlockDescription;
  String get vkTurnUnlockHint;
  String get vkTurnConnectOnNodesHint;
  String get unlockVkTurn;
  String get configInspectorTitle;
  String get configInspectorSummary;
  String get configInspectorProtocol;
  String get configInspectorSourceGroup;
  String get configInspectorOutboundJson;
  String get configInspectorEditable;
  String get configInspectorName;
  String get configInspectorHost;
  String get configInspectorPort;
  String get configInspectorUuid;
  String get configInspectorPassword;
  String get configInspectorSni;
  String get configInspectorNetwork;
  String get configInspectorWsPath;
  String get configInspectorWsHost;
  String get configInspectorSecurity;
  String get configInspectorFingerprint;
  String get configInspectorObfsType;
  String get configInspectorObfsPassword;
  String get configInspectorSave;

  // ── TSPU network audit ───────────────────────────────────────────────
  String get testSection;
  String get tspuAuditTitle;
  String get tspuAuditSubtitle;
  String get tspuRunAudit;
  String get tspuCopyReport;
  String get tspuReportCopied;
  String get tspuDiagnosisTitle;
  String get tspuRuvdsIpLabel;
  String get tspuRuvdsIpHint;
  String get tspuRuvdsIpRequired;
  String get tspuForeignIpLabel;
  String get tspuCustomPortLabel;
  String get tspuBalancerIpLabel;
  String get tspuFrontingHostLabel;
  String get tspuTimeoutLabel;
  String get tspuWhitelistUrlsLabel;
  String get tspuWhitelistUrlsHint;
  String get tspuVpnDisconnecting;
  String get tspuAuditRunning;
  String get tspuDesktopDisclaimer;
  String get tspuReportTimestamp;
  String get tspuReportPlatform;
  String get tspuReportSettings;
  String get tspuReportLogs;
  String tspuTestTitle(int id);
  String tspuLogWait(int id, String title);
  String tspuLogPass(int id, String detail);
  String tspuLogFail(int id, String detail);
  String tspuLogSkip(int id, String detail);
  String tspuLogError(int id, String detail);
  String get tspuVerdictSystemDns;
  String get tspuVerdictDnsPort;
  String get tspuVerdictWhitelist;
  String get tspuVerdictHostingAsn;
  String get tspuVerdictIpSni;
  String get tspuVerdictPortFiltering;
  String get tspuVerdictBalancer;
  String get tspuSummaryClean;
  String get tspuSummaryAggressive;
  String get tspuSummaryWhitelist;
  String get tspuSummaryDnsBlocked;
  String get tspuSummaryWhitelistOnly;
  String get tspuSummaryIpSni;
  String get tspuSummaryPortFilter;
  String get tspuSummaryGeneric;

  // ── Add server sheet ─────────────────────────────────────────────────
  String get addNodeTitle;
  String get subBadge;
  String get importAllNodes;
  String get vlessOrSubDescription;
  String get subHint;
  String get vlessHint;
  String get allNodesGrouped;
  String get clipboardEmpty;
  String get pasteVlessOrSub;
  String get noServersFound;
  String get invalidLink;
  String get invalidVkTurnLink;
  String get importSubscription;
  String get paste;

  // ── Logs ─────────────────────────────────────────────────────────────
  String get logs;
  String get logsEmpty;
  String get logsRefresh;
  String get logsCopy;
  String get logsUnavailable;
}

class AppStringsEn extends AppStrings {
  const AppStringsEn();

  @override
  String get appTagline => 'vless / reality';

  @override
  String get navHome => 'HOME';
  @override
  String get navNodes => 'NODES';
  @override
  String get navSplit => 'SPLIT';
  @override
  String get navConfig => 'CONFIG';

  @override
  String get statusStandby => 'STANDBY';
  @override
  String get statusConnecting => 'ESTABLISHING LINK...';
  @override
  String get statusConnected => 'SECURE TUNNEL ACTIVE';
  @override
  String get statusDisconnecting => 'CLOSING TUNNEL...';
  @override
  String get statusError => 'CONNECTION ERROR';
  @override
  String get uptime => 'UPTIME';
  @override
  String get selectNode => 'SELECT NODE →';
  @override
  String get selectNodeFirst => 'Select a node first';
  @override
  String get addSubscription => 'Add subscription';
  @override
  String errorPrefix(String message) => 'ERR: $message';

  @override
  String get nodesTitle => 'NODES';
  @override
  String get refreshSubscription => 'Refresh subscription';
  @override
  String get add => 'ADD';
  @override
  String get pingAll => 'Ping All';
  @override
  String get pingSubscription => 'Ping subscription';
  @override
  String get restoringVpn => 'Restoring VPN';
  @override
  String get pingTargetLabel => 'Target site';
  @override
  String get pingTargetTelegram => 'Telegram';
  @override
  String get pingTargetGoogle => 'Google';
  @override
  String get pingThresholdLabel => 'Latency colors';
  @override
  String pingThresholdSubtitle(int greenMax, int yellowMax) =>
      'Green ≤${greenMax}ms · Yellow ≤${yellowMax}ms · Red >${yellowMax}ms';
  @override
  String get pingThresholdGreenLegend => 'Green';
  @override
  String get pingThresholdYellowLegend => 'Yellow';
  @override
  String get pingThresholdRedLegend => 'Red';
  @override
  String get targetPingSkippedVpn =>
      'Target-site ping skipped while VPN is connected';
  @override
  String get pinging => 'Pinging…';
  @override
  String get noNodesTitle => 'NO NODES';
  @override
  String get noNodesSubtitle => 'Add a vless://, vmess:// link or subscription URL';
  @override
  String get addNode => 'Add Node';
  @override
  String get nodeAdded => 'Node added';
  @override
  String nodesImported(int count) => '$count nodes imported';
  @override
  String subscriptionImportSummary({
    required int imported,
    required int unknownSkipped,
    required int parseFailed,
  }) {
    final lines = <String>[nodesImported(imported)];
    if (unknownSkipped > 0) {
      lines.add(subscriptionSkippedUnknown(unknownSkipped));
    }
    if (parseFailed > 0) {
      lines.add('Skipped $parseFailed: failed to parse');
    }
    return lines.join('\n');
  }
  @override
  String subscriptionSkippedUnknown(int count) =>
      'Skipped $count: unknown protocol';
  @override
  String nodesUpdated(int count) => '$count node(s) updated';
  @override
  String get subscriptionUpToDate => 'Subscription is up to date';
  @override
  String removed(String name) => 'Removed "$name"';
  @override
  String get undo => 'UNDO';
  @override
  String get disconnectBeforeSwitching => 'Disconnect before switching nodes';
  @override
  String get collapseGroup => 'Collapse';
  @override
  String get expandGroup => 'Expand';
  @override
  String get switchingNode => 'Switching node…';
  @override
  String get directLinks => 'DIRECT LINKS';
  @override
  String get subscriptionGroup => 'SUBSCRIPTION';
  @override
  String serverCount(int count) => '$count server${count == 1 ? '' : 's'}';
  @override
  String get retry => 'Retry';
  @override
  String get deleteSubscription => 'Delete subscription';
  @override
  String get moveSubscriptionToTop => 'Move to top';
  @override
  String get deleteSubscriptionConfirm =>
      'Delete this subscription and all of its nodes?';
  @override
  String deleteGroupConfirm(int count) =>
      'Delete this profile and all $count server${count == 1 ? '' : 's'}?';
  @override
  String get deleteDirectLinks => 'Delete all direct links';
  @override
  String get delete => 'Delete';
  @override
  String get cancel => 'Cancel';
  @override
  String get nothingToImport => 'No valid link in clipboard';

  @override
  String get splitTitle => 'SPLIT';
  @override
  String searchHint(bool isDesktop) =>
      isDesktop ? 'Search process...' : 'Search app...';
  @override
  String excludeLabel(bool isDesktop) =>
      isDesktop ? 'Exclude processes' : 'Exclude apps';
  @override
  String includeLabel(bool isDesktop) =>
      isDesktop ? 'Include processes' : 'Include apps';
  @override
  String loadingLabel(bool isDesktop) =>
      isDesktop ? 'Loading processes...' : 'Loading apps...';
  @override
  String couldNotLoadApps(String error) => 'Could not load apps: $error';
  @override
  String get autoConfigure => 'Auto-configure';
  @override
  String autoConfigureDone(int count) => '$count Russian app(s) excluded';

  @override
  String get configTitle => 'CONFIG';
  @override
  String get vpnModuleSection => 'VPN MODULE';
  @override
  String get splitTunneling => 'Split Tunneling';
  @override
  String routingSubtitle(bool isDesktop) =>
      isDesktop ? 'Per-process routing rules' : 'Per-app routing rules';
  @override
  String get appearanceSection => 'APPEARANCE';
  @override
  String get theme => 'Theme';
  @override
  String get language => 'Language';
  @override
  String get pingSettingsSection => 'PING';
  @override
  String get autoPingOnStartup => 'Auto-ping on launch';
  @override
  String get autoPingOnStartupSubtitle =>
      'Test all servers when the app starts';
  @override
  String get serverSortModeLabel => 'Server sort order';
  @override
  String serverSortModeName(String mode) => switch (mode) {
        'nodePing' => 'By node ping',
        'targetPing' => 'By target ping',
        _ => 'Subscription order',
      };
  @override
  String get pingCacheTtlLabel => 'Ping freshness';
  @override
  String pingCacheTtlName(int minutes) => switch (minutes) {
        0 => 'Manual only',
        15 => '15 min',
        30 => '30 min',
        60 => '1 hour',
        180 => '3 hours',
        360 => '6 hours',
        1440 => '24 hours',
        _ => '$minutes min',
      };
  @override
  String get pingNodeEnabledLabel => 'Node ping (TCP)';
  @override
  String get pingNodeEnabledSubtitle =>
      'Off = measure target latency only (faster)';
  @override
  String get recommendedServerLabel => 'Recommended';
  @override
  String get recommendedServerSubtitle => 'Best target latency';
  @override
  String get pinEnabledApps => 'Pin enabled apps on top';
  @override
  String get pinEnabledAppsSubtitle =>
      'Keep selected apps at the top of the list';
  @override
  String get subscriptionsSection => 'SUBSCRIPTIONS';
  @override
  String get subscriptionRefreshInterval => 'Subscription auto-refresh';
  @override
  String subscriptionRefreshIntervalLabel(int minutes) => switch (minutes) {
        0 => 'Off',
        15 => 'Every 15 min',
        30 => 'Every 30 min',
        60 => 'Every 1 hour',
        180 => 'Every 3 hours',
        360 => 'Every 6 hours',
        1440 => 'Every 24 hours',
        _ => 'Every $minutes min',
      };
  @override
  String get systemInfoSection => 'SYSTEM INFO';
  @override
  String get version => 'Version';

  @override
  String get devSettingsTitle => 'Dev Settings';
  @override
  String get devSettingsPingSection => 'Default ping target';
  @override
  String get devSettingsCustomUrlSection => 'Custom test URL';
  @override
  String get devSettingsCustomUrlLabel => 'Override URL';
  @override
  String get devSettingsCustomUrlHint => 'https://example.com/generate_204';
  @override
  String get devSettingsCustomUrlHelp =>
      'Leave empty to use the preset URL for the selected target.';
  @override
  String get devSettingsTimeoutSection => 'Urltest timeout';
  @override
  String get devSettingsTimeoutLabel => 'Timeout';
  @override
  String get backToSettings => 'Back to Settings';
  @override
  String get devSettingsUnlocked => 'Developer settings unlocked';

  @override
  String get devSettingsNavSubtitle =>
      'Custom test URL and config inspector';

  @override
  String get configEditingTitle => 'Config editing';

  @override
  String get configEditingSubtitle =>
      'Hold a server for 5 seconds to open the config inspector';

  @override
  String get vkTurnProxyLockedTitle => 'VK TURN — subscription required';

  @override
  String get vkTurnProxyLockedSubtitle =>
      'Get a separate subscription in our Telegram bot to unlock calls via TURN.';

  @override
  String get vkTurnProxyDevSectionTitle => 'VK TURN';

  @override
  String get vkTurnProxySectionVisibleLabel => 'Show VK TURN on Nodes';

  @override
  String get vkTurnProxySectionVisibleSubtitle =>
      'Off hides the section completely. On shows a locked teaser until unlocked.';

  @override
  String vkTurnProxyUnlockStatusLabel(bool unlocked) =>
      unlocked ? 'Unlocked' : 'Locked — waiting for bot link';

  @override
  String vkTurnProxyUnlockLinkHint(String stubLink) =>
      'Unlock stub link: $stubLink';

  @override
  String get vkTurnProxyTunnelParamsTitle => 'Tunnel parameters';

  @override
  String get vkTurnProxyTunnelParamsHelp =>
      'WireGuard + vk-turn-proxy bridge. UDP, MTU and stream count apply on connect.';

  @override
  String get vkTurnProxyTunnelParamsRequiresProfile =>
      'Import vk-turn:// on Nodes to edit tunnel parameters.';

  @override
  String get vkTurnProxyTurnUdpLabel => 'TURN over UDP';

  @override
  String get vkTurnProxyTurnUdpSubtitle =>
      'Use UDP instead of TCP for TURN streams (UseUDP in #@wgt).';

  @override
  String get vkTurnProxyMtuLabel => 'WireGuard MTU';

  @override
  String get vkTurnProxyStreamsLabel => 'TURN streams';

  @override
  String get vkTurnCalibrationTitle => 'Packet size optimization (MTU)';

  @override
  String get vkTurnCalibrationSubtitle =>
      'Find max stable packet size for the full VK TURN chain (bottom-up, coarse then fine).';

  @override
  String get vkTurnCalibrationDisclaimer =>
      'Connect VK TURN on Nodes first (pass captcha once). Each step sends a payload of '
      'MTU−160 B through the live tunnel (TCP/TLS + WireGuard + DTLS + TURN). '
      'If the path drops or fragments it, the step fails. '
      'Closing captcha stops the test. MTU unchanged until Apply.';

  @override
  String get vkTurnCalibrationNoProfile =>
      'Import a vk-turn:// profile on Nodes first.';

  @override
  String get vkTurnCalibrationRequiresConnect =>
      'Connect VK TURN on Nodes first (complete captcha if prompted), then return here.';

  @override
  String get vkTurnCalibrationRefreshSession => 'Refresh connection status';

  @override
  String get vkTurnCalibrationRun => 'Start optimization';

  @override
  String get vkTurnCalibrationRunning => 'Optimizing packet size…';

  @override
  String get vkTurnCalibrationDisconnecting => 'Disconnecting VPN…';

  @override
  String get vkTurnCalibrationCancel => 'Cancel';

  @override
  String get vkTurnCalibrationCaptchaHint =>
      'Captcha required — complete it in the app, then the test continues.';

  @override
  String get vkTurnCalibrationOpenCaptcha => 'Open captcha';

  @override
  String get vkTurnCalibrationResultTitle => 'Recommendation';

  @override
  String get vkTurnCalibrationOriginal => 'Current';

  @override
  String get vkTurnCalibrationRecommended => 'Recommended';

  @override
  String get vkTurnCalibrationApply => 'Apply MTU';

  @override
  String get vkTurnCalibrationApplied => 'MTU saved.';

  @override
  String get vkTurnCalibrationCopyReport => 'Copy report';

  @override
  String get vkTurnCalibrationReportCopied => 'Report copied';

  @override
  String get vkTurnCalibrationReportTitle => 'Packet size optimization report';

  @override
  String get vkTurnCalibrationReportLogs => 'Log:';

  @override
  String get vkTurnCalibrationEntryTitle => 'Packet size optimization (MTU)';

  @override
  String get vkTurnCalibrationEntrySubtitle =>
      'End-to-end VK TURN path probe (MTU−160 B); find max size without drops.';

  @override
  String get vkTurnCalibrationBlocked =>
      'Packet size optimization is running — wait or cancel in Settings → TEST.';

  @override
  String get vkTurnProxyUnlocked => 'VK TURN unlocked';

  @override
  String get vkTurnSubBadge => 'VK TURN';

  @override
  String get vkTurnSubDescription =>
      'Subscription link from the bot — unlocks VK TURN and applies tunnel settings.';

  @override
  String get vkTurnUnlockDescription =>
      'Unlock link or config payload from the bot.';

  @override
  String get vkTurnUnlockHint =>
      'https://…/vk-turn/… or vpnapp://unlock/vk-turn';

  @override
  String get vkTurnConnectOnNodesHint =>
      'Connect VK TURN on the Nodes tab';

  @override
  String get unlockVkTurn => 'Unlock VK TURN';

  @override
  String get configInspectorTitle => 'Config inspector';

  @override
  String get configInspectorSummary => 'Server profile';

  @override
  String get configInspectorProtocol => 'Protocol';

  @override
  String get configInspectorSourceGroup => 'Source group';

  @override
  String get configInspectorOutboundJson => 'sing-box outbound JSON';

  @override
  String get configInspectorEditable => 'Editable parameters';

  @override
  String get configInspectorName => 'Name';

  @override
  String get configInspectorHost => 'Host';

  @override
  String get configInspectorPort => 'Port';

  @override
  String get configInspectorUuid => 'UUID';

  @override
  String get configInspectorPassword => 'Password';

  @override
  String get configInspectorSni => 'SNI / server name';

  @override
  String get configInspectorNetwork => 'Transport network';

  @override
  String get configInspectorWsPath => 'WebSocket path';

  @override
  String get configInspectorWsHost => 'WebSocket Host header';

  @override
  String get configInspectorSecurity => 'Security';

  @override
  String get configInspectorFingerprint => 'TLS fingerprint';

  @override
  String get configInspectorObfsType => 'Obfs type';

  @override
  String get configInspectorObfsPassword => 'Obfs password';

  @override
  String get configInspectorSave => 'Save';

  @override
  String get testSection => 'TEST';
  @override
  String get tspuAuditTitle => 'Network Audit';
  @override
  String get tspuAuditSubtitle => 'TSPU forensic diagnostics';
  @override
  String get tspuRunAudit => 'Run network audit';
  @override
  String get tspuCopyReport => 'Copy report';
  @override
  String get tspuReportCopied => 'Report copied to clipboard';
  @override
  String get tspuDiagnosisTitle => 'Technical diagnosis';
  @override
  String get tspuRuvdsIpLabel => 'RuVDS test server IP';
  @override
  String get tspuRuvdsIpHint => 'Required — direct IP for hosting block test';
  @override
  String get tspuRuvdsIpRequired => 'Enter RuVDS IP before running audit';
  @override
  String get tspuForeignIpLabel => 'Foreign test IP';
  @override
  String get tspuCustomPortLabel => 'Custom port';
  @override
  String get tspuBalancerIpLabel => 'Gosuslugi balancer IP';
  @override
  String get tspuFrontingHostLabel => 'Domain fronting Host header';
  @override
  String get tspuTimeoutLabel => 'Timeout (seconds)';
  @override
  String get tspuWhitelistUrlsLabel => 'Whitelist URLs (one per line)';
  @override
  String get tspuWhitelistUrlsHint =>
      'Government URLs for intranet-mode detection';
  @override
  String get tspuVpnDisconnecting => 'Disconnecting VPN before audit…';
  @override
  String get tspuAuditRunning => 'Audit in progress…';
  @override
  String get tspuDesktopDisclaimer =>
      'Note: on desktop/Wi-Fi results may not reflect mobile operator TSPU.';
  @override
  String get tspuReportTimestamp => 'Timestamp';
  @override
  String get tspuReportPlatform => 'Platform';
  @override
  String get tspuReportSettings => 'Settings';
  @override
  String get tspuReportLogs => 'Logs';
  @override
  String tspuTestTitle(int id) => switch (id) {
        1 => 'System DNS lookup',
        2 => 'Direct DNS transport (port 53)',
        3 => 'Whitelist perimeter',
        4 => 'Hosting ASN block (RuVDS)',
        5 => 'IP-to-SNI matching',
        6 => 'Port filtering in whitelist',
        7 => 'Balancer / domain fronting',
        _ => 'Test $id',
      };
  @override
  String tspuLogWait(int id, String title) => '[WAIT] Test $id/7: $title…';
  @override
  String tspuLogPass(int id, String detail) =>
      detail.isEmpty ? '[PASS] Test $id/7' : '[PASS] Test $id/7: $detail';
  @override
  String tspuLogFail(int id, String detail) => '[FAIL] Test $id/7: $detail';
  @override
  String tspuLogSkip(int id, String detail) => '[SKIP] Test $id/7: $detail';
  @override
  String tspuLogError(int id, String detail) => '[ERROR] Test $id/7: $detail';
  @override
  String get tspuVerdictSystemDns =>
      'System DNS is poisoned or disabled. The mobile operator TSPU intercepts DNS queries and blocks resolution of foreign or commercial domains.';
  @override
  String get tspuVerdictDnsPort =>
      'Outbound port 53 (DNS) is blocked. TSPU fully blocks direct access to third-party unencrypted DNS servers. Classic DNS tunnels (e.g. iodine) are impossible on this network.';
  @override
  String get tspuVerdictWhitelist =>
      'Network operates in strict Whitelist mode. Access is allowed only to an isolated pool of government IPs. The external internet is isolated.';
  @override
  String get tspuVerdictHostingAsn =>
      'Hosting provider subnets are blocked. TSPU drops packets to popular low-cost hoster IP ranges (RuVDS/Vdsina) even inside Russia. Management server access is closed.';
  @override
  String get tspuVerdictIpSni =>
      'Deep packet inspection (IP-to-SNI matching) is active. TSPU verifies TLS SNI against a list of legal government IPs. Simple SNI spoofing (VLESS-Reality posing as Gosuslugi to a foreign server) will not work.';
  @override
  String get tspuVerdictPortFiltering =>
      'Strict port filtering. In whitelist mode TSPU allows traffic only on standard port 443. VPN protocols on non-standard ports are dropped automatically.';
  @override
  String get tspuVerdictBalancer =>
      'Balancer protection is active. The government gateway reads the spoofed Host header but returns 503, refusing to forward traffic to external CDNs. Domain fronting is impossible.';
  @override
  String get tspuSummaryClean =>
      'No TSPU filtering mechanisms detected in failed tests.';
  @override
  String get tspuSummaryAggressive =>
      'Warning! Your mobile provider runs an aggressive TSPU profile. DNS poisoning and active IP-to-SNI matching detected. Direct bypass via Reality or DNS tunnels is blocked at the carrier level. Switch to Wi-Fi if possible.';
  @override
  String get tspuSummaryWhitelist =>
      'Warning! Strict whitelist mode detected: government sites are reachable but DNS and external access are blocked. The network is isolated to a government IP pool.';
  @override
  String get tspuSummaryDnsBlocked =>
      'DNS is blocked or poisoned and direct DNS transport is unavailable. External name resolution and DNS tunnels will not work.';
  @override
  String get tspuSummaryWhitelistOnly =>
      'Whitelist/intranet mode detected. Only approved government resources appear reachable.';
  @override
  String get tspuSummaryIpSni =>
      'Deep IP-to-SNI inspection detected. TLS SNI spoofing alone cannot bypass filtering.';
  @override
  String get tspuSummaryPortFilter =>
      'Non-standard ports are filtered. Use standard HTTPS port 443 for any tunnel.';
  @override
  String get tspuSummaryGeneric =>
      'One or more TSPU filtering mechanisms were detected. See verdicts above.';

  @override
  String get addNodeTitle => 'ADD NODE';
  @override
  String get subBadge => 'SUB';
  @override
  String get importAllNodes => 'Import all nodes from subscription endpoint';
  @override
  String get vlessOrSubDescription =>
      'vless://, vmess:// link or http(s):// subscription URL';
  @override
  String get subHint => 'http://host:port/sub/<token>';
  @override
  String get vlessHint => 'vless:// or vmess:// link';
  @override
  String get allNodesGrouped =>
      'All proxy nodes will be grouped under subscription';
  @override
  String get clipboardEmpty => 'Clipboard is empty';
  @override
  String get pasteVlessOrSub => 'Paste vless://, vmess:// or subscription URL';
  @override
  String get noServersFound => 'No servers found. Check subscription URL.';
  @override
  String get invalidLink => 'Invalid link. Check vless:// or vmess:// format.';
  @override
  String get invalidVkTurnLink =>
      'Invalid VK TURN key format. Get a new key from the Telegram bot.';
  @override
  String get importSubscription => 'Import Subscription';
  @override
  String get paste => 'Paste';

  @override
  String get logs => 'Logs';
  @override
  String get logsEmpty => 'Log file not found or empty';
  @override
  String get logsRefresh => 'Refresh';
  @override
  String get logsCopy => 'Copy';
  @override
  String get logsUnavailable => 'Logs available on Android';
}

class AppStringsRu extends AppStrings {
  const AppStringsRu();

  @override
  String get appTagline => 'vless / reality';

  @override
  String get navHome => 'ГЛАВНАЯ';
  @override
  String get navNodes => 'СЕРВЕРЫ';
  @override
  String get navSplit => 'СПЛИТ';
  @override
  String get navConfig => 'НАСТРОЙКИ';

  @override
  String get statusStandby => 'ОЖИДАНИЕ';
  @override
  String get statusConnecting => 'УСТАНОВКА СОЕДИНЕНИЯ...';
  @override
  String get statusConnected => 'ТУННЕЛЬ АКТИВЕН';
  @override
  String get statusDisconnecting => 'ЗАКРЫТИЕ ТУННЕЛЯ...';
  @override
  String get statusError => 'ОШИБКА СОЕДИНЕНИЯ';
  @override
  String get uptime => 'ВРЕМЯ';
  @override
  String get selectNode => 'ВЫБРАТЬ СЕРВЕР →';
  @override
  String get selectNodeFirst => 'Сначала выберите сервер';
  @override
  String get addSubscription => 'Добавить подписку';
  @override
  String errorPrefix(String message) => 'ОШИБКА: $message';

  @override
  String get nodesTitle => 'СЕРВЕРЫ';
  @override
  String get refreshSubscription => 'Обновить подписку';
  @override
  String get add => 'ДОБАВИТЬ';
  @override
  String get pingAll => 'Пинг всех';
  @override
  String get pingSubscription => 'Пинг подписки';
  @override
  String get restoringVpn => 'Восстановление VPN';
  @override
  String get pingTargetLabel => 'Целевой сайт';
  @override
  String get pingTargetTelegram => 'Telegram';
  @override
  String get pingTargetGoogle => 'Google';
  @override
  String get pingThresholdLabel => 'Пороги пинга';
  @override
  String pingThresholdSubtitle(int greenMax, int yellowMax) =>
      'Зелёный ≤${greenMax}мс · Жёлтый ≤${yellowMax}мс · Красный >${yellowMax}мс';
  @override
  String get pingThresholdGreenLegend => 'Зелёный';
  @override
  String get pingThresholdYellowLegend => 'Жёлтый';
  @override
  String get pingThresholdRedLegend => 'Красный';
  @override
  String get targetPingSkippedVpn =>
      'Целевой пинг недоступен при активном соединении';
  @override
  String get pinging => 'Проверка…';
  @override
  String get noNodesTitle => 'НЕТ СЕРВЕРОВ';
  @override
  String get noNodesSubtitle => 'Добавьте vless://, vmess:// ссылку или URL подписки';
  @override
  String get addNode => 'Добавить сервер';
  @override
  String get nodeAdded => 'Сервер добавлен';
  @override
  String nodesImported(int count) => 'Импортировано серверов: $count';
  @override
  String subscriptionImportSummary({
    required int imported,
    required int unknownSkipped,
    required int parseFailed,
  }) {
    final lines = <String>[nodesImported(imported)];
    if (unknownSkipped > 0) {
      lines.add(subscriptionSkippedUnknown(unknownSkipped));
    }
    if (parseFailed > 0) {
      lines.add('Пропущено $parseFailed: ошибка разбора ссылки');
    }
    return lines.join('\n');
  }
  @override
  String subscriptionSkippedUnknown(int count) =>
      'Пропущено $count: неизвестный протокол';
  @override
  String nodesUpdated(int count) => 'Обновлено серверов: $count';
  @override
  String get subscriptionUpToDate => 'Подписка актуальна';
  @override
  String removed(String name) => 'Удалён «$name»';
  @override
  String get undo => 'ОТМЕНА';
  @override
  String get disconnectBeforeSwitching =>
      'Отключитесь перед сменой сервера';
  @override
  String get collapseGroup => 'Свернуть';
  @override
  String get expandGroup => 'Развернуть';
  @override
  String get switchingNode => 'Переключение сервера…';
  @override
  String get directLinks => 'ПРЯМЫЕ ССЫЛКИ';
  @override
  String get subscriptionGroup => 'ПОДПИСКА';
  @override
  String serverCount(int count) => '$count сервер(ов)';
  @override
  String get retry => 'Повторить';
  @override
  String get deleteSubscription => 'Удалить подписку';
  @override
  String get moveSubscriptionToTop => 'Переместить наверх';
  @override
  String get deleteSubscriptionConfirm =>
      'Удалить эту подписку и все её серверы?';
  @override
  String deleteGroupConfirm(int count) =>
      'Удалить профиль и все $count сервер(ов)?';
  @override
  String get deleteDirectLinks => 'Удалить все прямые ссылки';
  @override
  String get delete => 'Удалить';
  @override
  String get cancel => 'Отмена';
  @override
  String get nothingToImport => 'В буфере обмена нет ссылки';

  @override
  String get splitTitle => 'СПЛИТ';
  @override
  String searchHint(bool isDesktop) =>
      isDesktop ? 'Поиск процесса...' : 'Поиск приложения...';
  @override
  String excludeLabel(bool isDesktop) =>
      isDesktop ? 'Исключить процессы' : 'Исключить приложения';
  @override
  String includeLabel(bool isDesktop) =>
      isDesktop ? 'Включить процессы' : 'Включить приложения';
  @override
  String loadingLabel(bool isDesktop) =>
      isDesktop ? 'Загрузка процессов...' : 'Загрузка приложений...';
  @override
  String couldNotLoadApps(String error) =>
      'Не удалось загрузить приложения: $error';
  @override
  String get autoConfigure => 'Автонастройка';
  @override
  String autoConfigureDone(int count) =>
      'Исключено российских приложений: $count';

  @override
  String get configTitle => 'НАСТРОЙКИ';
  @override
  String get vpnModuleSection => 'VPN МОДУЛЬ';
  @override
  String get splitTunneling => 'Раздельное туннелирование';
  @override
  String routingSubtitle(bool isDesktop) => isDesktop
      ? 'Правила маршрутизации по процессам'
      : 'Правила маршрутизации по приложениям';
  @override
  String get appearanceSection => 'ОФОРМЛЕНИЕ';
  @override
  String get theme => 'Тема';
  @override
  String get language => 'Язык';
  @override
  String get pingSettingsSection => 'ПИНГ';
  @override
  String get autoPingOnStartup => 'Авто-пинг при запуске';
  @override
  String get autoPingOnStartupSubtitle =>
      'Проверять все серверы при старте приложения';
  @override
  String get serverSortModeLabel => 'Сортировка серверов';
  @override
  String serverSortModeName(String mode) => switch (mode) {
        'nodePing' => 'По базовому пингу',
        'targetPing' => 'По пингу цели',
        _ => 'Как в подписке',
      };
  @override
  String get pingCacheTtlLabel => 'Актуальность пинга';
  @override
  String pingCacheTtlName(int minutes) => switch (minutes) {
        0 => 'Только вручную',
        15 => '15 мин',
        30 => '30 мин',
        60 => '1 час',
        180 => '3 ч',
        360 => '6 ч',
        1440 => '24 ч',
        _ => '$minutes мин',
      };
  @override
  String get pingNodeEnabledLabel => 'Пинг ноды (TCP)';
  @override
  String get pingNodeEnabledSubtitle =>
      'Выкл. = только пинг до цели (быстрее)';
  @override
  String get recommendedServerLabel => 'Рекомендуемый';
  @override
  String get recommendedServerSubtitle => 'Лучший пинг до сервиса';
  @override
  String get pinEnabledApps => 'Закреплять выбранные сверху';
  @override
  String get pinEnabledAppsSubtitle =>
      'Держать выбранные приложения вверху списка';
  @override
  String get subscriptionsSection => 'ПОДПИСКИ';
  @override
  String get subscriptionRefreshInterval => 'Период автообновления подписок';
  @override
  String subscriptionRefreshIntervalLabel(int minutes) => switch (minutes) {
        0 => 'Выкл',
        15 => 'Каждые 15 мин',
        30 => 'Каждые 30 мин',
        60 => 'Каждый час',
        180 => 'Каждые 3 ч',
        360 => 'Каждые 6 ч',
        1440 => 'Каждые 24 ч',
        _ => 'Каждые $minutes мин',
      };
  @override
  String get systemInfoSection => 'О СИСТЕМЕ';
  @override
  String get version => 'Версия';

  @override
  String get devSettingsTitle => 'Dev Settings';
  @override
  String get devSettingsPingSection => 'Цель пинга по умолчанию';
  @override
  String get devSettingsCustomUrlSection => 'Свой URL для теста';
  @override
  String get devSettingsCustomUrlLabel => 'URL';
  @override
  String get devSettingsCustomUrlHint => 'https://example.com/generate_204';
  @override
  String get devSettingsCustomUrlHelp =>
      'Оставьте пустым, чтобы использовать URL выбранной цели.';
  @override
  String get devSettingsTimeoutSection => 'Таймаут urltest';
  @override
  String get devSettingsTimeoutLabel => 'Таймаут';
  @override
  String get backToSettings => 'Назад в настройки';
  @override
  String get devSettingsUnlocked => 'Dev Settings разблокированы';

  @override
  String get devSettingsNavSubtitle =>
      'Свой URL для теста и инспектор конфигов';

  @override
  String get configEditingTitle => 'Редактирование конфигураций';

  @override
  String get configEditingSubtitle =>
      'Удерживайте сервер 5 секунд, чтобы открыть инспектор';

  @override
  String get vkTurnProxyLockedTitle => 'VK TURN — нужна подписка';

  @override
  String get vkTurnProxyLockedSubtitle =>
      'Купите отдельную подписку в нашем Telegram-боте для разблокировки звонков через TURN.';

  @override
  String get vkTurnProxyDevSectionTitle => 'VK TURN';

  @override
  String get vkTurnProxySectionVisibleLabel => 'Показывать VK TURN на Nodes';

  @override
  String get vkTurnProxySectionVisibleSubtitle =>
      'Выкл. — раздел скрыт. Вкл. — плашка до разблокировки по ссылке из бота.';

  @override
  String vkTurnProxyUnlockStatusLabel(bool unlocked) =>
      unlocked ? 'Разблокировано' : 'Заблокировано — ждём ссылку из бота';

  @override
  String vkTurnProxyUnlockLinkHint(String stubLink) =>
      'Заглушка ссылки разблокировки: $stubLink';

  @override
  String get vkTurnProxyTunnelParamsTitle => 'Параметры туннеля';

  @override
  String get vkTurnProxyTunnelParamsHelp =>
      'WireGuard + vk-turn-proxy. UDP, MTU и число потоков применяются при подключении.';

  @override
  String get vkTurnProxyTunnelParamsRequiresProfile =>
      'Импортируйте vk-turn:// на экране Nodes, чтобы менять параметры.';

  @override
  String get vkTurnProxyTurnUdpLabel => 'TURN по UDP';

  @override
  String get vkTurnProxyTurnUdpSubtitle =>
      'UDP вместо TCP для потоков TURN (UseUDP в #@wgt).';

  @override
  String get vkTurnProxyMtuLabel => 'MTU WireGuard';

  @override
  String get vkTurnProxyStreamsLabel => 'Потоки TURN';

  @override
  String get vkTurnCalibrationTitle => 'Оптимизация размера пакета (MTU)';

  @override
  String get vkTurnCalibrationSubtitle =>
      'Подбор макс. размера пакета для всей цепочки VK TURN (снизу вверх, грубо затем точно).';

  @override
  String get vkTurnCalibrationDisclaimer =>
      'Сначала подключите VK TURN на экране Nodes (один раз пройдите captcha). '
      'На каждом шаге через живой туннель отправляется payload MTU−160 B '
      '(TCP/TLS + WireGuard + DTLS + TURN). Если цепочка режет или теряет пакет — шаг провален. '
      'Закрытие captcha останавливает тест. MTU не меняется, пока не нажмёте «Применить».';

  @override
  String get vkTurnCalibrationNoProfile =>
      'Сначала импортируйте профиль vk-turn:// на экране Nodes.';

  @override
  String get vkTurnCalibrationRequiresConnect =>
      'Сначала подключите VK TURN на экране Nodes (пройдите captcha при запросе), затем вернитесь сюда.';

  @override
  String get vkTurnCalibrationRefreshSession => 'Обновить статус подключения';

  @override
  String get vkTurnCalibrationRun => 'Запустить оптимизацию';

  @override
  String get vkTurnCalibrationRunning => 'Оптимизация размера пакета…';

  @override
  String get vkTurnCalibrationDisconnecting => 'Отключение VPN…';

  @override
  String get vkTurnCalibrationCancel => 'Отмена';

  @override
  String get vkTurnCalibrationCaptchaHint =>
      'Нужна captcha — пройдите её в приложении, тест продолжится.';

  @override
  String get vkTurnCalibrationOpenCaptcha => 'Открыть капчу';

  @override
  String get vkTurnCalibrationResultTitle => 'Рекомендация';

  @override
  String get vkTurnCalibrationOriginal => 'Сейчас';

  @override
  String get vkTurnCalibrationRecommended => 'Рекомендуется';

  @override
  String get vkTurnCalibrationApply => 'Применить MTU';

  @override
  String get vkTurnCalibrationApplied => 'MTU сохранён.';

  @override
  String get vkTurnCalibrationCopyReport => 'Копировать отчёт';

  @override
  String get vkTurnCalibrationReportCopied => 'Отчёт скопирован';

  @override
  String get vkTurnCalibrationReportTitle => 'Отчёт: оптимизация размера пакета';

  @override
  String get vkTurnCalibrationReportLogs => 'Лог:';

  @override
  String get vkTurnCalibrationEntryTitle => 'Оптимизация размера пакета (MTU)';

  @override
  String get vkTurnCalibrationEntrySubtitle =>
      'Сквозная проверка цепочки VK TURN (payload MTU−160 B); подбор без потерь.';

  @override
  String get vkTurnCalibrationBlocked =>
      'Идёт оптимизация размера пакета — дождитесь или отмените в Настройки → TEST.';

  @override
  String get vkTurnProxyUnlocked => 'VK TURN разблокирован';

  @override
  String get vkTurnSubBadge => 'VK TURN';

  @override
  String get vkTurnSubDescription =>
      'Ссылка-подписка из бота — разблокирует VK TURN и применяет параметры туннеля.';

  @override
  String get vkTurnUnlockDescription =>
      'Ссылка разблокировки или конфиг из бота.';

  @override
  String get vkTurnUnlockHint =>
      'https://…/vk-turn/… или vpnapp://unlock/vk-turn';

  @override
  String get vkTurnConnectOnNodesHint =>
      'Подключение VK TURN — вкладка «Узлы»';

  @override
  String get unlockVkTurn => 'Разблокировать VK TURN';

  @override
  String get configInspectorTitle => 'Инспектор конфигурации';

  @override
  String get configInspectorSummary => 'Профиль сервера';

  @override
  String get configInspectorProtocol => 'Протокол';

  @override
  String get configInspectorSourceGroup => 'Группа';

  @override
  String get configInspectorOutboundJson => 'JSON outbound sing-box';

  @override
  String get configInspectorEditable => 'Редактируемые параметры';

  @override
  String get configInspectorName => 'Имя';

  @override
  String get configInspectorHost => 'Хост';

  @override
  String get configInspectorPort => 'Порт';

  @override
  String get configInspectorUuid => 'UUID';

  @override
  String get configInspectorPassword => 'Пароль';

  @override
  String get configInspectorSni => 'SNI / server name';

  @override
  String get configInspectorNetwork => 'Транспорт (network)';

  @override
  String get configInspectorWsPath => 'WebSocket path';

  @override
  String get configInspectorWsHost => 'WebSocket Host';

  @override
  String get configInspectorSecurity => 'Security';

  @override
  String get configInspectorFingerprint => 'TLS fingerprint';

  @override
  String get configInspectorObfsType => 'Obfs type';

  @override
  String get configInspectorObfsPassword => 'Obfs password';

  @override
  String get configInspectorSave => 'Сохранить';

  @override
  String get testSection => 'TEST';
  @override
  String get tspuAuditTitle => 'Сетевой Аудит';
  @override
  String get tspuAuditSubtitle => 'Форензика фильтрации ТСПУ';
  @override
  String get tspuRunAudit => 'Запустить аудит сети';
  @override
  String get tspuCopyReport => 'Скопировать';
  @override
  String get tspuReportCopied => 'Отчёт скопирован в буфер обмена';
  @override
  String get tspuDiagnosisTitle => 'Технический диагноз';
  @override
  String get tspuRuvdsIpLabel => 'IP тестового сервера RuVDS';
  @override
  String get tspuRuvdsIpHint => 'Обязательно — прямой IP для теста ASN-блокировки';
  @override
  String get tspuRuvdsIpRequired => 'Укажите IP RuVDS перед запуском аудита';
  @override
  String get tspuForeignIpLabel => 'Зарубежный тестовый IP';
  @override
  String get tspuCustomPortLabel => 'Кастомный порт';
  @override
  String get tspuBalancerIpLabel => 'IP балансировщика Госуслуг';
  @override
  String get tspuFrontingHostLabel => 'Host для domain fronting';
  @override
  String get tspuTimeoutLabel => 'Таймаут (секунды)';
  @override
  String get tspuWhitelistUrlsLabel => 'URL белого списка (по одному на строку)';
  @override
  String get tspuWhitelistUrlsHint =>
      'Гос. ресурсы для детекции интранет-режима';
  @override
  String get tspuVpnDisconnecting => 'Отключение VPN перед аудитом…';
  @override
  String get tspuAuditRunning => 'Аудит выполняется…';
  @override
  String get tspuDesktopDisclaimer =>
      'На desktop/Wi-Fi результаты могут не отражать ТСПУ мобильного оператора.';
  @override
  String get tspuReportTimestamp => 'Время';
  @override
  String get tspuReportPlatform => 'Платформа';
  @override
  String get tspuReportSettings => 'Настройки';
  @override
  String get tspuReportLogs => 'Логи';
  @override
  String tspuTestTitle(int id) => switch (id) {
        1 => 'Проверка системного DNS',
        2 => 'Прямой транспорт DNS (порт 53)',
        3 => 'Периметр белого списка',
        4 => 'Блокировка хостингов по ASN (RuVDS)',
        5 => 'IP-to-SNI matching',
        6 => 'Фильтрация портов в белом списке',
        7 => 'Балансировщик / domain fronting',
        _ => 'Тест $id',
      };
  @override
  String tspuLogWait(int id, String title) => '[WAIT] Тест $id/7: $title…';
  @override
  String tspuLogPass(int id, String detail) =>
      detail.isEmpty ? '[PASS] Тест $id/7' : '[PASS] Тест $id/7: $detail';
  @override
  String tspuLogFail(int id, String detail) => '[FAIL] Тест $id/7: $detail';
  @override
  String tspuLogSkip(int id, String detail) => '[SKIP] Тест $id/7: $detail';
  @override
  String tspuLogError(int id, String detail) => '[ERROR] Тест $id/7: $detail';
  @override
  String get tspuVerdictSystemDns =>
      'Системный DNS отравлен/отключен. ТСПУ мобильного оператора перехватывает запросы к системным DNS-серверам и запрещает превращать любые зарубежные или коммерческие домены в IP-адреса.';
  @override
  String get tspuVerdictDnsPort =>
      'Порт 53 (DNS) заблокирован наружу. ТСПУ полностью перекрыл прямой доступ к сторонним незашифрованным серверам. Использование классических DNS-туннелей (например, iodine) на этой сети физически невозможно.';
  @override
  String get tspuVerdictWhitelist =>
      'Сеть работает в режиме жёсткого Белого Списка. Доступ на сетевом уровне разрешён исключительно к изолированному пулу государственных IP-адресов Минцифры. Весь внешний интернет изолирован.';
  @override
  String get tspuVerdictHostingAsn =>
      'Блокировка хостинг-провайдеров по подсетям. ТСПУ превентивно уничтожает любые пакеты, идущие на диапазоны IP-адресов популярных лоукостеров (RuVDS/Vdsina), даже если трафик идёт внутри России. Доступ к серверу управления закрыт.';
  @override
  String get tspuVerdictIpSni =>
      'Активна глубокая проверка пакетов (IP-to-SNI Matching). ТСПУ проверяет не только имя сайта в заголовке TLS, но и сверяет его со списком легальных IP-адресов Госуслуг. Обход блокировки простым спуфингом SNI (протокол VLESS-Reality под видом Госуслуг на зарубежный сервер) не сработает.';
  @override
  String get tspuVerdictPortFiltering =>
      'Жёсткая фильтрация по портам. В режиме белого списка ТСПУ пропускает трафик строго через стандартный порт 443. Любые VPN-протоколы на нестандартных портах отсекаются автоматически.';
  @override
  String get tspuVerdictBalancer =>
      'Защита балансировщика активна. Государственный шлюз изолирован внутри госсети, считывает подменённый заголовок Host, но выдаёт ошибку 503, отказываясь пересылать трафик на внешние CDN (Domain Fronting невозможен).';
  @override
  String get tspuSummaryClean =>
      'Механизмы фильтрации ТСПУ в упавших тестах не обнаружены.';
  @override
  String get tspuSummaryAggressive =>
      'Внимание! Ваш мобильный провайдер находится под управлением агрессивного профиля ТСПУ. Обнаружено отравление DNS и активная сверка IP-to-SNI. Прямой обход через Reality или DNS-туннели заблокирован на уровне вышки связи. Рекомендуется переключиться на Wi-Fi.';
  @override
  String get tspuSummaryWhitelist =>
      'Внимание! Обнаружен жёсткий режим белого списка: гос. сайты доступны, но DNS и внешний интернет заблокированы. Сеть изолирована в пул IP Минцифры.';
  @override
  String get tspuSummaryDnsBlocked =>
      'DNS отравлен или отключён, прямой DNS-транспорт недоступен. Резолв имён и DNS-туннели не работают.';
  @override
  String get tspuSummaryWhitelistOnly =>
      'Обнаружен режим белого списка / интранет. Доступны только одобренные гос. ресурсы.';
  @override
  String get tspuSummaryIpSni =>
      'Активна глубокая проверка IP-to-SNI. Спуфинг SNI в TLS не обходит фильтрацию.';
  @override
  String get tspuSummaryPortFilter =>
      'Нестандартные порты фильтруются. Для туннеля используйте порт 443.';
  @override
  String get tspuSummaryGeneric =>
      'Обнаружен один или несколько механизмов фильтрации ТСПУ. См. вердикты выше.';

  @override
  String get addNodeTitle => 'ДОБАВИТЬ СЕРВЕР';
  @override
  String get subBadge => 'ПОДПИСКА';
  @override
  String get importAllNodes => 'Импортировать все серверы из подписки';
  @override
  String get vlessOrSubDescription =>
      'vless://, vmess:// ссылка или http(s):// URL подписки';
  @override
  String get subHint => 'http://host:port/sub/<token>';
  @override
  String get vlessHint => 'vless:// или vmess:// ссылка';
  @override
  String get allNodesGrouped =>
      'Все серверы будут сгруппированы по подписке';
  @override
  String get clipboardEmpty => 'Буфер обмена пуст';
  @override
  String get pasteVlessOrSub => 'Вставьте vless://, vmess:// или URL подписки';
  @override
  String get noServersFound => 'Серверы не найдены. Проверьте URL подписки.';
  @override
  String get invalidLink => 'Неверная ссылка. Проверьте формат vless:// или vmess://.';
  @override
  String get invalidVkTurnLink =>
      'Неверный формат ключа VK TURN. Получите новый ключ в Telegram-боте.';
  @override
  String get importSubscription => 'Импортировать подписку';
  @override
  String get paste => 'Вставить';

  @override
  String get logs => 'Логи';
  @override
  String get logsEmpty => 'Файл логов не найден или пуст';
  @override
  String get logsRefresh => 'Обновить';
  @override
  String get logsCopy => 'Копировать';
  @override
  String get logsUnavailable => 'Логи доступны на Android';
}
