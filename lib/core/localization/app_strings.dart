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
