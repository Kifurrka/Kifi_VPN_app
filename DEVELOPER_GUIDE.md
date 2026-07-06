# KIFI VPN — Developer Guide

> **Карта сокровищ** для разработчиков. Обзор продукта, экосистема сервиса (бот, сервер, VK TURN) и пошаговая локальная сборка — в [README.md](README.md). Этот документ описывает **устройство кода**: структура каталогов, парсеры, хардкод, platform channels, тесты.

---

## Быстрый старт

| Шаг | Файл | Что происходит |
|-----|------|----------------|
| 1 | [`lib/main.dart`](lib/main.dart) | `Hive.initFlutter()` → `initDependencies()` → permissions, deep links |
| 2 | [`lib/core/di/injection.dart`](lib/core/di/injection.dart) | GetIt: repos, use cases, BLoCs/Cubits |
| 3 | [`lib/core/router/app_router.dart`](lib/core/router/app_router.dart) | `go_router` → shell с `VpnConnectionBloc`, `ServerListCubit`, `SplitTunnelCubit` |

---

## Оглавление

0. [🧰 Стек технологий](#-стек-технологий)
1. [📂 Интерактивная карта каталогов](#-интерактивная-карта-каталогов-project-tree)
2. [📝 Локализация, тексты и строки](#-локализация-тексты-и-строки-ui-strings--localization)
3. [🎨 Ресурсы, иконки и брендинг](#-ресурсы-иконки-и-брендинг-assets--icons)
4. [⚙️ Управление настройками и кэшем](#️-управление-настройками-и-кэшем-app-settings--storage)
5. [🔌 Сетевое ядро: протоколы, парсеры и хардкод](#-сетевое-ядро-протоколы-парсеры-и-хардкод-protocols--routing-core)
6. [🔀 VK TURN (Android)](#-vk-turn-android)
7. [🛡️ TSPU Network Audit](#️-tspu-network-audit)
8. [🤖 Нативная обвязка и Unix-сокет](#-нативная-обвязка-и-unix-сокет-platform-channels)
9. [🖥️ Desktop (Windows / macOS)](#️-desktop-windows--macos)
10. [🔗 Deep links и импорт](#-deep-links-и-импорт)
11. [🧩 Use cases, сервисы и global listeners](#-use-cases-сервисы-и-global-listeners)
12. [🧪 Тестирование и CI](#-тестирование-и-ci)

---

## 🧰 Стек технологий

### Платформы и нативные ядра

| Платформа | VPN-ядро | Способ интеграции | Доп. native |
|-----------|----------|-------------------|-------------|
| **Android** | Hiddify **libbox** (`libcore.aar`) | `VpnService` + gomobile AAR | Go **libvkturnproxy.so** (VK TURN, JNI) |
| **Windows** | Hiddify **libcore** (`.dll`) | Dart **FFI** + **gRPC** `:17078` | `wintun.dll`, local plugins |
| **macOS** | Hiddify **libcore** (`.dylib`) | FFI + gRPC + **HiddifyCoreHelper** | `macos_desktop` plugin |

> **iOS не поддерживается.** Репозиторий: [github.com/Kifurrka/Kifi_VPN_app](https://github.com/Kifurrka/Kifi_VPN_app).

### Flutter / Dart (`pubspec.yaml`)

| Категория | Пакет | Назначение |
|-----------|-------|------------|
| Framework | `flutter` SDK `>=3.19`, Dart `>=3.3` | UI, Material 3 |
| State | `flutter_bloc` ^8.1, `equatable` | `VpnConnectionBloc`, Cubits |
| DI | `get_it` ^7.6 | [`injection.dart`](lib/core/di/injection.dart) |
| Storage | `hive_flutter` ^1.1 | Серверы + настройки (type adapter: `ServerModel`) |
| Routing | `go_router` ^13.2 | Shell + push routes |
| HTTP | `dio` ^5.4 | Subscription fetch |
| Deep links | `app_links` ^4.0 | `vpnapp://` cold/warm start |
| Permissions | `permission_handler` ^11.3 | Notification (Android) |
| Foreground | `flutter_foreground_task` ^6.1 | Android VPN foreground |
| UI fonts | `google_fonts` ^6.2 | Inter / theme typography |
| WebView | `webview_flutter` ^4.10 | VK captcha sheet (Android) |
| Utils | `uuid`, `intl` | IDs, Material localizations |
| Desktop FFI | `ffi`, `path`, `path_provider` | Core binary paths |
| Desktop gRPC | `grpc`, `protobuf`, `fixnum` | Hiddify core control |
| Desktop shell | `window_manager`, `tray_manager` | Tray, hide-on-close |

### Локальные Flutter-плагины (`packages/`)

| Пакет | Платформа | Роль |
|-------|-----------|------|
| `installed_apps_windows` | Windows | Список exe для split tunnel |
| `installed_apps_macos` | macOS | Список bundle names |
| `macos_desktop` | macOS | Admin relaunch, desktop hooks |

### Go — VK TURN (`go_plugin/vk_turn_proxy/go.mod`)

| Зависимость | Роль |
|-------------|------|
| `github.com/pion/turn/v5` | TURN client |
| `github.com/bogdanfinn/tls-client`, `utls` | TLS fingerprint / VK HTTP |
| `github.com/gorilla/websocket` | VK signaling |
| `github.com/bschaatsbergen/dnsdialer` | DNS binding |
| WireGuard hub (in-tree) | Multistream relay на `127.0.0.1:9000` |

Сборка: [`go_plugin/vk_turn_proxy/build.sh`](go_plugin/vk_turn_proxy/build.sh) → `android/app/src/main/jniLibs/*/libvkturnproxy.so`.

### Поддерживаемые VPN-протоколы (proxy links)

| Протокол | Схемы | Парсер | sing-box outbound |
|----------|-------|--------|-------------------|
| VLESS | `vless://` | [`vless_parser.dart`](lib/core/utils/vless_parser.dart) | `vless` (+ Reality, WS, gRPC, **xhttp**) |
| VMess | `vmess://` | [`vmess_parser.dart`](lib/core/utils/vmess_parser.dart) | `vmess` |
| Trojan | `trojan://` | [`trojan_parser.dart`](lib/core/utils/trojan_parser.dart) | `trojan` |
| Hysteria2 | `hy2://`, `hysteria2://` | [`hysteria2_parser.dart`](lib/core/utils/hysteria2_parser.dart) | `hysteria2` |
| TUIC | `tuic://` | [`tuic_parser.dart`](lib/core/utils/tuic_parser.dart) | `tuic` |
| VK TURN profile | `vk-turn://` | [`vk_turn_link_parser.dart`](lib/core/utils/vk_turn_link_parser.dart) | HY2 → local hub (Android) |

Единый роутер ссылок: [`proxy_link_parser.dart`](lib/core/utils/proxy_link_parser.dart).

### Архитектурный паттерн

**Clean Architecture** + **BLoC/Cubit** + **GetIt**. Поток данных: `Presentation → Domain (use cases) → Data (repos) → Core (parsers, native)`.

---

## 📂 Интерактивная карта каталогов (Project Tree)

### Слои Clean Architecture

```mermaid
flowchart LR
  subgraph presentation [Presentation]
    pages[pages/]
    blocs[blocs/]
    widgets[widgets/]
  end
  subgraph domain [Domain]
    entities[entities/]
    usecases[usecases/]
    reposAbs[repositories/]
  end
  subgraph data [Data]
    models[models/]
    datasources[datasources/]
    reposImpl[repositories/]
  end
  subgraph core [Core]
    utils[utils/parsers]
    di[di/injection.dart]
    hiddify[hiddify/FFI gRPC]
  end
  presentation --> domain --> data --> core
```

### Entry flow

```
main.dart
  └─ runZonedGuarded + global error handlers
  └─ initDependencies()          # Hive boxes, GetIt
  └─ desktop: window_manager + tray_manager
  └─ app_links / incoming argv   # deep links
  └─ App                         # MaterialApp.router, LocaleCubit, theme
       └─ app_router.dart        # go_router + shell BLoC providers
            └─ Global listeners  # captcha, VK network reload, VPN health, notifications
            └─ AppShell           # bottom/side nav
                 ├─ HomePage      # connect UI, traffic, VK plaque
                 ├─ ServersPage  # server list, subscriptions, VK TURN card
                 ├─ SplitTunnelPage
                 └─ SettingsPage  # → Dev / TSPU / VK calibration (push routes)
```

### Маршруты (`go_router`)

| Path | Constant | Страница |
|------|----------|----------|
| `/` | `RouteConstants.home` | `HomePage` |
| `/servers` | `servers` | `ServersPage` |
| `/split-tunnel` | `splitTunnel` | `SplitTunnelPage` |
| `/settings` | `settings` | `SettingsPage` |
| `/logs` | `logs` | `LogsPage` (push) |
| `/dev-settings` | `devSettings` | `DevSettingsPage` |
| `/tspu-audit` | `tspuAudit` | `TspuAuditPage` |
| `/vk-turn-calibration` | `vkTurnCalibration` | `VkTurnCalibrationPage` |
| `/servers/inspect` | `serverInspector` | `ServerConfigInspectorPage` (extra: `Server`) |

Файл: [`lib/core/constants/route_constants.dart`](lib/core/constants/route_constants.dart), wiring: [`app_router.dart`](lib/core/router/app_router.dart).

> **Note:** Папки `ios/` нет — поддерживаются **Android**, **Windows**, **macOS**.

### Дерево проекта (ключевые файлы)

```
Kifi_VPN_app/
├── lib/                              # Dart-приложение (Clean Architecture)
│   ├── main.dart                     # Entry point
│   ├── app.dart                      # MaterialApp, theme, locale, splash
│   │
│   ├── core/                         # ── CORE LAYER ──
│   │   ├── constants/
│   │   │   ├── app_constants.dart    # Hive keys, TUN/DNS ports, channel names
│   │   │   └── route_constants.dart  # go_router path constants
│   │   ├── di/
│   │   │   └── injection.dart        # GetIt wiring
│   │   ├── errors/
│   │   │   ├── exceptions.dart       # Data-layer exceptions
│   │   │   └── failures.dart         # Domain-layer failures
│   │   ├── localization/
│   │   │   └── app_strings.dart      # EN/RU UI strings (AppStrings)
│   │   ├── router/
│   │   │   └── app_router.dart       # Routes + shell BLoC providers
│   │   ├── theme/
│   │   │   └── app_theme.dart        # Light/dark Material themes
│   │   ├── platform/
│   │   │   ├── platform_utils.dart   # isDesktopVpn, platform detection
│   │   │   ├── desktop_shell.dart    # Window/tray (desktop)
│   │   │   └── clipboard_utils.dart
│   │   ├── utils/                    # ★ VPN parsing & config ★
│   │   │   ├── proxy_link_parser.dart
│   │   │   ├── vless_parser.dart, vmess_parser.dart, hysteria2_parser.dart
│   │   │   ├── trojan_parser.dart, tuic_parser.dart
│   │   │   ├── vk_turn_link_parser.dart
│   │   │   ├── vk_turn_proxy_subscription_importer.dart
│   │   │   ├── xhttp_transport_extra.dart      # XHTTP/SplitHTTP helpers
│   │   │   ├── wireguard_key_generator.dart
│   │   │   ├── subscription_fetcher.dart
│   │   │   ├── singbox_config_builder.dart
│   │   │   ├── server_latency_tester.dart, server_pinger.dart
│   │   │   ├── server_deduplicator.dart, server_sorter.dart, server_grouper.dart
│   │   │   ├── ping_delay_normalizer.dart, vpn_connection_waits.dart
│   │   │   ├── deep_link_service.dart, incoming_app_link.dart
│   │   │   ├── ru_app_filter.dart, app_log.dart
│   │   ├── services/                 # Cross-cutting services (non-domain)
│   │   │   ├── vk_turn_calibration_service.dart
│   │   │   ├── vk_turn_calibration_sweep.dart
│   │   │   ├── vk_turn_traffic_probe.dart
│   │   │   ├── vk_turn_proxy_access_service.dart
│   │   │   ├── tspu_forensic_service.dart
│   │   │   ├── tspu_verdict_compiler.dart
│   │   │   └── vpn_command_gateway.dart
│   │   ├── storage/
│   │   │   └── hive_box_opener.dart  # Safe Hive open + corruption recovery
│   │   └── hiddify/                  # Desktop FFI + gRPC to libcore
│   │
│   ├── models/                       # Non-domain models (VK TURN)
│   │   └── tunnel_config.dart        # TunnelConfig → Go bridge JSON
│   │
│   ├── services/                     # App-level singletons (Android VK TURN)
│   │   ├── vk_turn_proxy_service.dart
│   │   ├── vk_turn_connect_flow.dart
│   │   ├── tunnel_config_storage.dart
│   │   ├── vk_turn_calibration_overrides.dart
│   │   ├── vpn_health_monitor.dart
│   │   ├── vpn_reconnect_notification_service.dart
│   │   └── vk_captcha_notification_service.dart
│   │
│   ├── domain/
│   │   ├── entities/
│   │   │   ├── server.dart           # vless/vmess/trojan/hy2/tuic
│   │   │   ├── vpn_status.dart, subscription_import_result.dart
│   │   │   ├── connection_settings.dart, dev_settings.dart
│   │   │   ├── split_tunnel_rule.dart, ping_target.dart
│   │   │   ├── ping_thresholds.dart, server_sort_mode.dart
│   │   │   ├── tspu_audit_settings.dart, tspu_audit_result.dart
│   │   │   └── vk_turn_calibration_result.dart
│   │   ├── repositories/
│   │   └── usecases/                 # 20 use cases (см. раздел 11)
│   │
│   ├── data/                         # ── DATA LAYER ──
│   │   ├── models/server_model.dart  # @HiveType(typeId: 0)
│   │   ├── datasources/
│   │   │   ├── server_local_datasource.dart
│   │   │   ├── singbox_platform_datasource.dart (+ _desktop)
│   │   │   └── installed_apps_datasource.dart
│   │   └── repositories/           # server, vpn, ephemeral_proxy impls
│   │
│   └── presentation/
│       ├── blocs/
│       │   ├── vpn_connection/
│       │   ├── server_list/
│       │   ├── split_tunnel/
│       │   ├── locale/
│       │   ├── vk_turn_calibration/
│       │   └── tspu_audit/
│       ├── pages/
│       │   ├── home/, servers/, split_tunnel/, settings/, logs/
│       │   ├── settings/dev_settings_page.dart
│       │   ├── settings/tspu_audit_page.dart
│       │   ├── settings/vk_turn_calibration_page.dart
│       │   └── servers/server_config_inspector_page.dart
│       └── widgets/
│           ├── app_shell.dart, connection_button.dart, server_tile.dart
│           ├── tunnel_config_card.dart, vk_turn_* (plaque, captcha, listeners)
│           ├── vpn_health_watcher.dart, vpn_notification_listener.dart
│           └── tech_grid_background.dart, hold_to_trigger.dart
│
├── go_plugin/vk_turn_proxy/          # Go c-shared VK TURN client (JNI → libvkturnproxy.so)
│   ├── engine.go                     # Connect lifecycle, TURN phases
│   ├── wg_hub.go / wg_multistream.go # Local WG hub on 127.0.0.1:9000
│   ├── vk_auth.go, slider_captcha.go # VK auth + captcha
│   └── build.sh                      # Cross-compile .so → android/jniLibs/
│
├── android/                          # ── ANDROID NATIVE ──
│   ├── app/src/main/kotlin/com/vpnapp/
│   │   ├── MainActivity.kt           # Registers SingBoxPlugin + VkTurnProxyPlugin
│   │   ├── SingBoxPlugin.kt          # Flutter ↔ native bridge
│   │   ├── SingBoxVpnService.kt      # VpnService + libbox TUN (+ VK TURN path)
│   │   ├── VkTurnProxyPlugin.kt      # VK TURN Method/Event channels
│   │   ├── VkTurnNetworkWatcher.kt   # Default-network change → TURN reload
│   │   ├── VkCaptchaWebViewActivity.kt / VkCaptchaNotificationHelper.kt
│   │   ├── VpnReconnectNotificationHelper.kt
│   │   ├── SingBoxEphemeralProxy.kt  # Ephemeral proxy (urltest)
│   │   ├── InstalledAppsChannel.kt   # Split-tunnel app list
│   │   └── cpp/vk_turn_proxy_jni.cpp # JNI bridge to libvkturnproxy.so
│   ├── app/src/main/jniLibs/         # libvkturnproxy.so (built from go_plugin)
│   ├── app/src/main/res/             # Launcher icons, notification icons, strings
│   └── libs/                         # libcore.aar (Hiddify, not committed)
│
├── macos/                            # macOS runner + HiddifyCoreHelper (gRPC :17078)
├── windows/                          # Windows runner + app_icon.ico
├── assets/
│   ├── icons/                        # Placeholder (.gitkeep)
│   └── images/                       # app_icon.png, notification_icon.png
├── packages/                         # Local Flutter plugins
│   ├── installed_apps_windows/
│   ├── installed_apps_macos/
│   └── macos_desktop/
├── hiddify-core/                     # Git submodule — Go sing-box source
├── native/                           # Prebuilt desktop binary placeholders
├── scripts/                          # Build/prep scripts (AAR, DLL, icons)
├── .github/workflows/                # macos-build.yml, windows-build.yml
└── test/                             # 37 test files
```

### Таблица зон ответственности

| Папка | Слой CA | Назначение |
|-------|---------|------------|
| [`lib/presentation/`](lib/presentation/) | Presentation | UI: pages, widgets, BLoC/Cubit state |
| [`lib/domain/`](lib/domain/) | Domain | Бизнес-логика: entities, use cases, repo contracts |
| [`lib/data/`](lib/data/) | Data | Hive persistence, platform channels, repo impls |
| [`lib/core/`](lib/core/) | Core/Infra | DI, router, theme, parsers, sing-box config, Hiddify FFI |
| [`go_plugin/vk_turn_proxy/`](go_plugin/vk_turn_proxy/) | Native (Go) | VK TURN client, WG hub, captcha, JNI build |
| [`android/.../kotlin/com/vpnapp/`](android/app/src/main/kotlin/com/vpnapp/) | Native | Android VpnService, libbox, VK TURN plugin |
| [`macos/`](macos/), [`windows/`](windows/) | Native | Desktop TUN via Hiddify libcore |
| [`hiddify-core/`](hiddify-core/) | Native (submodule) | Go sing-box / Hiddify core source |
| [`packages/`](packages/) | Plugins | Installed apps enumeration, macOS desktop utils |
| [`test/`](test/) | Tests | 37 файлов: parsers, config, cubit, widgets, TSPU, VK TURN |
| [`scripts/`](scripts/) | Tooling | Native lib prep, notification icon, URL scheme reg |
| [`.github/workflows/`](.github/workflows/) | CI | Desktop release builds (macOS, Windows) |

---

## 📝 Локализация, тексты и строки (UI Strings & Localization)

> **Note:** Flutter gen-l10n / `.arb` файлы **не используются**. Все UI-строки — кастомная система `AppStrings`.

### Файлы локализации

| Файл | Роль |
|------|------|
| [`lib/core/localization/app_strings.dart`](lib/core/localization/app_strings.dart) | `AppStrings` (abstract) + `AppStringsEn` / `AppStringsRu` |
| [`lib/presentation/blocs/locale/locale_cubit.dart`](lib/presentation/blocs/locale/locale_cubit.dart) | Язык, Hive persistence, extension `context.strings` |
| [`lib/app.dart`](lib/app.dart) | `LocaleCubit`, `supportedLocales`, rebuild по `ValueKey(language)` |
| [`android/app/src/main/res/values/strings.xml`](android/app/src/main/res/values/strings.xml) | Android notification strings (EN) |
| [`android/app/src/main/res/values-ru/strings.xml`](android/app/src/main/res/values-ru/strings.xml) | Android notification strings (RU) |

`flutter_localizations` + `intl` используются только для Material/system виджетов, **не** для app copy.

### Как добавить новую строку

**Шаг 1** — объявить getter в abstract `AppStrings`:

```dart
// lib/core/localization/app_strings.dart
abstract class AppStrings {
  // ...
  String get myNewLabel;

  // Параметризованная строка:
  String itemsCount(int count);
}
```

**Шаг 2** — реализовать в обоих классах:

```dart
// AppStringsEn
@override
String get myNewLabel => 'My label';

@override
String itemsCount(int count) => '$count item${count == 1 ? '' : 's'}';

// AppStringsRu
@override
String get myNewLabel => 'Моя метка';

@override
String itemsCount(int count) {
  final mod10 = count % 10;
  final mod100 = count % 100;
  if (mod10 == 1 && mod100 != 11) return '$count элемент';
  if (mod10 >= 2 && mod10 <= 4 && (mod100 < 10 || mod100 >= 20)) {
    return '$count элемента';
  }
  return '$count элементов';
}
```

**Шаг 3** — использовать в виджете:

```dart
@override
Widget build(BuildContext context) {
  final strings = context.strings;
  return Text(strings.myNewLabel);
}
```

Extension определён в `locale_cubit.dart`:

```dart
extension LocaleContextX on BuildContext {
  AppStrings get strings =>
      AppStrings.of(read<LocaleCubit>().state);
}
```

### Страницы, использующие `context.strings`

| Файл |
|------|
| [`lib/presentation/widgets/app_shell.dart`](lib/presentation/widgets/app_shell.dart) |
| [`lib/presentation/pages/home/home_page.dart`](lib/presentation/pages/home/home_page.dart) |
| [`lib/presentation/pages/servers/servers_page.dart`](lib/presentation/pages/servers/servers_page.dart) |
| [`lib/presentation/pages/split_tunnel/split_tunnel_page.dart`](lib/presentation/pages/split_tunnel/split_tunnel_page.dart) |
| [`lib/presentation/pages/settings/settings_page.dart`](lib/presentation/pages/settings/settings_page.dart) |
| [`lib/presentation/pages/settings/dev_settings_page.dart`](lib/presentation/pages/settings/dev_settings_page.dart) |
| [`lib/presentation/pages/logs/logs_page.dart`](lib/presentation/pages/logs/logs_page.dart) |
| [`lib/presentation/pages/settings/tspu_audit_page.dart`](lib/presentation/pages/settings/tspu_audit_page.dart) |
| [`lib/presentation/pages/settings/vk_turn_calibration_page.dart`](lib/presentation/pages/settings/vk_turn_calibration_page.dart) |
| [`lib/presentation/widgets/tunnel_config_card.dart`](lib/presentation/widgets/tunnel_config_card.dart) |

> **Note:** Тексты Android-уведомлений (VPN foreground service) редактируются отдельно в `values/strings.xml` и `values-ru/strings.xml`.

---

## 🎨 Ресурсы, иконки и брендинг (Assets & Icons)

### Flutter assets

| Путь | Содержимое |
|------|------------|
| [`assets/icons/`](assets/icons/) | Placeholder (`.gitkeep`) — сюда класть новые иконки |
| [`assets/images/app_icon.png`](assets/images/app_icon.png) | Логотип (home header, splash, launcher source) |
| [`assets/images/notification_icon.png`](assets/images/notification_icon.png) | Исходник для Android status-bar icon |

### Регистрация в pubspec.yaml

```yaml
flutter:
  uses-material-design: true
  assets:
    - assets/icons/
    - assets/images/
```

Оба пути — **директории** (все файлы внутри включаются в bundle автоматически).

### Platform branding (не в pubspec assets)

| Платформа | Путь |
|-----------|------|
| Android launcher | `android/app/src/main/res/mipmap-*/ic_launcher.png` |
| Android adaptive icon | `android/app/src/main/res/drawable*/ic_launcher_foreground.png` |
| Android notification | `android/app/src/main/res/drawable*/ic_notification.png` |
| macOS | `macos/Runner/Assets.xcassets/AppIcon.appiconset/` |
| Windows | `windows/runner/resources/app_icon.ico` |

### Launcher icons config

[`flutter_launcher_icons.yaml`](flutter_launcher_icons.yaml):

```yaml
flutter_launcher_icons:
  android: true
  ios: false
  image_path: "assets/images/app_icon.png"
  adaptive_icon_background: "#FFF8F0"
  adaptive_icon_foreground: "assets/images/app_icon.png"
```

Генерация notification icon: [`scripts/gen_notification_icon.sh`](scripts/gen_notification_icon.sh).

### Splash screen

Native splash **не используется**. Splash — Flutter overlay:

- [`lib/presentation/widgets/splash_overlay.dart`](lib/presentation/widgets/splash_overlay.dart) — анимированный overlay с `assets/images/app_icon.png`
- `android/.../values/styles.xml` — чёрный прозрачный launch theme для мгновенного показа Flutter UI

### Иконки в UI

> **Note:** Класса `AppIcons` нет. FontAwesome, Lucide и custom icon fonts **не используются**.

| Подход | Где | Пример |
|--------|-----|--------|
| Material Icons inline | Все widgets | `Icon(Icons.power_settings_new_rounded)` |
| Enum-маппинг | [`ping_target.dart`](lib/domain/entities/ping_target.dart) | `PingTarget.telegram.icon` → `Icons.send_rounded` |
| Raster asset | home, splash, tray | `Image.asset('assets/images/app_icon.png')` |

**Единственный enum-маппинг иконок** — `PingTarget`:

```dart
enum PingTarget {
  telegram(
    testUrl: 'https://api.telegram.org',
    shortLabel: 'TG',
    icon: Icons.send_rounded,
  ),
  google(
    testUrl: 'https://www.gstatic.com/generate_204',
    shortLabel: 'G',
    icon: Icons.language_rounded,
  );
  final IconData icon;
}
```

### Как заменить иконку

**Material icon (текущий паттерн):**

```dart
Icon(Icons.star_rounded, color: Theme.of(context).colorScheme.primary, size: 18)
```

**Новый raster asset:**

1. Положить файл в `assets/icons/my_icon.png`
2. Использовать: `Image.asset('assets/icons/my_icon.png', width: 24, height: 24)`

**Enum-based map (как PingTarget):**

```dart
enum MyFeature {
  foo(icon: Icons.star_rounded),
  bar(icon: Icons.settings_rounded);
  const MyFeature({required this.icon});
  final IconData icon;
}
```

---

## ⚙️ Управление настройками и кэшем (App Settings & Storage)

### Библиотека хранения

| Библиотека | Используется? | Назначение |
|------------|---------------|------------|
| **Hive** (`hive_flutter`) | ✅ Да | Серверы + все пользовательские настройки |
| SharedPreferences | ❌ Нет | — |
| Flutter Secure Storage | ❌ Нет | — |
| path_provider | ✅ Desktop only | Директории Hiddify core (не settings) |

### Инициализация Hive

[`lib/core/di/injection.dart`](lib/core/di/injection.dart) — вызывается из [`lib/main.dart`](lib/main.dart):

```dart
Future<void> initDependencies() async {
  await Hive.initFlutter();
  Hive.registerAdapter(ServerModelAdapter());
  await openHiveBoxSafely<ServerModel>(AppConstants.serversBoxName);
  await openHiveBoxSafely<dynamic>(AppConstants.settingsBoxName);
  // ... GetIt registrations (parsers, repos, use cases, blocs)
}
```

[`hive_box_opener.dart`](lib/core/storage/hive_box_opener.dart) — recovery при повреждении box.

### Hive boxes

| Box | Constant | Тип | Содержимое |
|-----|----------|-----|------------|
| `servers_box` | `AppConstants.serversBoxName` | `Box<ServerModel>` | VPN-серверы (key = server `id`) |
| `settings_box` | `AppConstants.settingsBoxName` | `Box<dynamic>` | Все настройки (untyped key-value) |

> **Note:** `split_tunnel_box` объявлен в constants, но **не открывается** — split-tunnel данные хранятся в `settings_box`.

### Ключи settings_box

Определены в [`lib/core/constants/app_constants.dart`](lib/core/constants/app_constants.dart):

| Constant | Hive key | Тип | Default | Назначение |
|----------|----------|-----|---------|------------|
| `selectedServerIdKey` | `selected_server_id` | String? | — | Последний выбранный сервер |
| `devSettingsPingTargetKey` | `dev_ping_target` | String | `telegram` | Цель urltest (TG / Google) |
| `devSettingsCustomPingUrlKey` | `dev_custom_ping_url` | String? | — | Кастомный URL для ping |
| `devSettingsUrlTestTimeoutKey` | `dev_urltest_timeout_sec` | int | 15 | Таймаут urltest (5–30s) |
| `devSettingsAutoPingOnStartupKey` | `auto_ping_on_startup` | bool | legacy | Мигрировано в `pingCacheTtlMin` |
| `devSettingsPingGreenMaxKey` | `ping_green_max_ms` | int | — | Порог зелёного ping badge |
| `devSettingsPingYellowMaxKey` | `ping_yellow_max_ms` | int | — | Порог жёлтого ping badge |
| `devSettingsServerSortModeKey` | `dev_server_sort_mode` | String | `subscriptionOrder` | Сортировка серверов |
| `devSettingsPingCacheTtlKey` | `dev_ping_cache_ttl_min` | int | `0` | TTL кэша ping (0 = только вручную) |
| `devSettingsConfigEditingKey` | `dev_config_editing_enabled` | bool | `false` | Hold-to-inspect config |
| `devSettingsUnlockedKey` | `dev_settings_unlocked` | bool | `false` | Разблокировка Dev Settings screen |
| `devSettingsPingNodeEnabledKey` | `dev_ping_node_enabled` | bool | `false` | TCP node ping |
| `devSettingsVkTurnSectionVisibleKey` | `dev_vk_turn_section_visible` | bool | `true` | Показ VK TURN на Nodes |
| `devSettingsVkTurnUnlockedKey` | `dev_vk_turn_unlocked` | bool | `false` | Разблокировка VK TURN (deep link) |
| `subscriptionGroupOrderKey` | `subscription_group_order` | JSON | — | Порядок групп подписок |
| `pingCacheAtKey` / `pingCacheNodeKey` / … | `ping_cache_*` | mixed | — | Кэш последнего ping |
| `lastRecommendedServerIdKey` | `last_recommended_server_id` | String? | — | Рекомендация на Home |
| `tunnelVpsIpKey` … `tunnelMtuKey` | `tunnel_*` | mixed | — | VK TURN [`TunnelConfig`](lib/models/tunnel_config.dart) |
| `tspuAudit*Key` | `tspu_audit_*` | mixed | — | TSPU audit targets (см. раздел 7) |
| `splitTunnelModeKey` | `split_tunnel_mode` | String | — | `include` / `exclude` |
| `splitTunnelPackagesKey` | `split_tunnel_packages` | JSON String | — | Список app rules |
| `languageKey` | `app_language` | String | `en` | UI language |
| `firstLaunchKey` | `first_launch_done` | bool | — | Android notification prompt |
| `pinEnabledAppsKey` | `pin_enabled_apps` | bool | — | Pin enabled apps в split tunnel UI |
| `antiDpiMtuKey` | `anti_dpi_mtu` | int | 1500 | MTU |
| `fragmentEnabledKey` | `fragment_enabled` | bool | — | TLS fragment (Anti-DPI) |
| `subscriptionUrlKey` | `subscription_url` | String | — | URL подписки |
| `subscriptionLastUpdateKey` | `subscription_last_update` | int (epoch ms) | — | Время последнего refresh |
| `subscriptionRefreshIntervalKey` | `subscription_refresh_interval_min` | int | 60 | Интервал auto-refresh |
| `themeKey` | `theme_mode` | — | — | **Не используется** (hardcoded `ThemeMode.system`) |

### Модели настроек (Domain)

| Модель | Файл | Поля |
|--------|------|------|
| `DevSettings` | [`lib/domain/entities/dev_settings.dart`](lib/domain/entities/dev_settings.dart) | `pingTarget`, thresholds, `serverSortMode`, `pingCacheTtlMin`, VK TURN flags |
| `PingThresholds` | [`ping_thresholds.dart`](lib/domain/entities/ping_thresholds.dart) | Цветовые пороги latency badge |
| `ServerSortMode` | [`server_sort_mode.dart`](lib/domain/entities/server_sort_mode.dart) | subscription / ping / name |
| `TspuAuditSettings` | [`tspu_audit_settings.dart`](lib/domain/entities/tspu_audit_settings.dart) | IP/host для forensic probes |
| `VkTurnCalibrationResult` | [`vk_turn_calibration_result.dart`](lib/domain/entities/vk_turn_calibration_result.dart) | MTU sweep outcome |
| `TunnelConfig` | [`lib/models/tunnel_config.dart`](lib/models/tunnel_config.dart) | VK TURN profile (не Hive entity) |
| `ConnectionSettings` | [`lib/domain/entities/connection_settings.dart`](lib/domain/entities/connection_settings.dart) | `mtu`, `fragmentEnabled` |
| `SplitTunnelConfig` | [`lib/domain/entities/split_tunnel_rule.dart`](lib/domain/entities/split_tunnel_rule.dart) | `mode`, `rules` |
| `Server` / `ServerModel` | [`server.dart`](lib/domain/entities/server.dart), [`server_model.dart`](lib/data/models/server_model.dart) | Полная VPN node config |

### Data layer

Отдельного `SettingsRepository` **нет**. Все настройки — через:

```
ServerLocalDatasourceImpl  →  ServerRepositoryImpl  →  Use Cases  →  UI
```

Файлы:
- [`lib/data/datasources/server_local_datasource.dart`](lib/data/datasources/server_local_datasource.dart)
- [`lib/data/repositories/server_repository_impl.dart`](lib/data/repositories/server_repository_impl.dart)
- [`lib/domain/repositories/server_repository.dart`](lib/domain/repositories/server_repository.dart)

### Reactive UI (Cubit/Bloc)

| Компонент | Файл | Что управляет |
|-----------|------|---------------|
| `ServerListCubit` | [`server_list_cubit.dart`](lib/presentation/blocs/server_list/server_list_cubit.dart) | Серверы, latency, subscriptions, per-sub ping, sort |
| `SplitTunnelCubit` | [`split_tunnel_cubit.dart`](lib/presentation/blocs/split_tunnel/split_tunnel_cubit.dart) | Split tunnel mode/rules |
| `LocaleCubit` | [`locale_cubit.dart`](lib/presentation/blocs/locale/locale_cubit.dart) | Язык (Hive `app_language`) |
| `VpnConnectionBloc` | [`vpn_connection_bloc.dart`](lib/presentation/blocs/vpn_connection/vpn_connection_bloc.dart) | Connect/disconnect/reload, traffic |
| `VkTurnCalibrationCubit` | [`vk_turn_calibration_cubit.dart`](lib/presentation/blocs/vk_turn_calibration/vk_turn_calibration_cubit.dart) | MTU calibration UI state |
| `TspuAuditCubit` | [`tspu_audit_cubit.dart`](lib/presentation/blocs/tspu_audit/tspu_audit_cubit.dart) | TSPU forensic run + verdicts |
| `SettingsPage` | [`settings_page.dart`](lib/presentation/pages/settings/settings_page.dart) | Entry to dev/TSPU/VK calibration |

**Provider wiring** — [`app_router.dart`](lib/core/router/app_router.dart):

```dart
MultiBlocProvider(
  providers: [
    BlocProvider(create: (_) => sl<VpnConnectionBloc>()),
    BlocProvider(create: (_) => sl<ServerListCubit>()..loadServers()),
    BlocProvider(create: (_) => sl<SplitTunnelCubit>()),
  ],
  // ...
)
```

`LocaleCubit` — на уровне [`App`](lib/app.dart).

### Data flow (settings persistence)

```mermaid
flowchart TB
  subgraph init [Startup]
    main["main.dart"] --> di["injection.dart"]
    di --> hiveInit["Hive.initFlutter()"]
    hiveInit --> serversBox["servers_box"]
    hiveInit --> settingsBox["settings_box"]
  end

  subgraph data [Data Layer]
    settingsBox --> ds["ServerLocalDatasourceImpl"]
    serversBox --> ds
    ds --> repo["ServerRepositoryImpl"]
  end

  subgraph ui [Reactive UI]
    repo --> slc["ServerListCubit"]
    repo --> stc["SplitTunnelCubit"]
    settingsBox --> lc["LocaleCubit"]
    platform["Platform VPN stream"] --> vcb["VpnConnectionBloc"]
    repo --> vcb
    settingsPage["SettingsPage"] --> repo
  end
```

### Что персистится vs runtime

| Настройка | Персистится? | Где |
|-----------|--------------|-----|
| Выбранный сервер | ✅ | `selected_server_id` в Hive; также при connect в `VpnConnectionBloc` |
| Ping target / auto-ping | ✅ | `DevSettings` → `settings_box` |
| VPN connection state | ❌ | Runtime: platform channel → `VpnConnectionBloc` |
| Split tunnel rules | ✅ | `settings_box` |
| Язык | ✅ | `app_language` (читается `LocaleCubit` напрямую из Hive) |

> **Note:** `ConnectionSettings` (MTU, fragment) сохраняются в Hive, но **не зарегистрированы в DI** и не имеют UI.

---

## 🔌 Сетевое ядро: протоколы, парсеры и хардкод (Protocols & Routing Core)

> **⚠️ Критичный раздел.** Здесь сосредоточена вся логика VPN-туннелей, парсинга ссылок и генерации sing-box JSON.

### 5.1 Парсинг ссылок

#### VLESS — [`lib/core/utils/vless_parser.dart`](lib/core/utils/vless_parser.dart)

Формат: `vless://uuid@host:port?params#name`

| Источник | Параметр | → Server field |
|----------|----------|----------------|
| Authority | `uuid@host:port` | `uuid`, `address`, `port` |
| Query | `security` | `security` |
| Query | `type` | `network` |
| Query | `sid` | `shortId` |
| Query | `flow` | `flow` |
| Query | `pbk` | `publicKey` |
| Query | `fp` | `fingerprint` (default: **`chrome`**) |
| Query | `sni` | `serverName` (default: **host**) |
| Query | `spx` | `spiderX` |
| Query | `serviceName` / `service_name` | `serviceName` |
| Query | `path` | `wsPath` (WS / XHTTP) |
| Query | `host` | `wsHost` (WS / XHTTP) |
| Query | `mode` | `xhttpMode` (только при `type=xhttp`) |
| Fragment `#...` | — | `name` |

XHTTP / SplitHTTP (`type=xhttp|splithttp`):
- `splithttp` нормализуется в `network=xhttp`
- Reality + пустой/`auto` `mode` → в sing-box JSON эмитится `stream-one` (workaround для hiddify-sing-box)
- VPN DNS для xhttp: `dns-remote` = DoH `https://dns.google/dns-query` через proxy (не `address: remote`)
- SNI/address/wsHost домена добавляются в bootstrap DNS rules
- Path нормализуется с `/` в начале и конце; default ALPN `h2`, `http/1.1`
- Требует **hiddify-core** (не vanilla sing-box gomobile)

Defaults:
- `network` = `tcp` если `type` пуст
- `flow` очищается для `grpc` и `reality`

Deep link: `vpnapp://add?link=...` → `extractVlessFromDeepLink()`.

#### VMess — [`lib/core/utils/vmess_parser.dart`](lib/core/utils/vmess_parser.dart)

Формат: `vmess://` + base64 JSON

| JSON key | → Server field |
|----------|----------------|
| `add` | `address` |
| `port` | `port` |
| `id` | `uuid` |
| `ps` | `name` |
| `net` | `network` (default: `tcp`) |
| `path` | `wsPath` |
| `host` | `wsHost` |
| `sni` | `serverName` (fallback: address) |
| `tls` | `security` (`tls` if tls=true or sni non-empty) |
| `aid` | `alterId` |
| `scy` | `encryption` (default: `auto`) |
| `allowInsecure` / `insecure` | `tlsInsecure` |
| `fp` | `fingerprint` |

#### Дополнительные протоколы

| Парсер | Схемы | Поля |
|--------|-------|------|
| [`hysteria2_parser.dart`](lib/core/utils/hysteria2_parser.dart) | `hy2://`, `hysteria2://` | `password`, `obfs*`, `tlsInsecure` |
| [`trojan_parser.dart`](lib/core/utils/trojan_parser.dart) | `trojan://` | `password`, WS transport, `tlsInsecure` |
| [`tuic_parser.dart`](lib/core/utils/tuic_parser.dart) | `tuic://` | `uuid`, `password`, `alpn`, `congestionControl` |

Единая точка маршрутизации: [`proxy_link_parser.dart`](lib/core/utils/proxy_link_parser.dart). VLESS XHTTP/SplitHTTP импортируется как обычный vless.

#### Subscription — [`lib/core/utils/subscription_fetcher.dart`](lib/core/utils/subscription_fetcher.dart)

1. HTTP GET subscription URL (max **10 MB** UTF-8 body)
2. Base64-decode (или plain text) → lines
3. Каждая строка → `ProxyLinkParser` (vless, vmess, trojan, hy2, tuic)
4. `fetchWithStats()` → `SubscriptionParseResult` (imported + unknown/parseFailed skip counts)
5. URL подписки сохраняется **после** успешного fetch ([`server_list_cubit.dart`](lib/presentation/blocs/server_list/server_list_cubit.dart))

Hardcoded fetch headers:

```dart
headers: {
  'User-Agent': 'v2rayN/6.0',
  'Accept': '*/*',
},
```

Timeouts: receive 15s, send 10s.

### 5.2 Генерация sing-box JSON

Файл: [`lib/core/utils/singbox_config_builder.dart`](lib/core/utils/singbox_config_builder.dart)

#### Outbound tags

| Constant | Value | Назначение |
|----------|-------|------------|
| `vlessPrimaryTag` | `vless-primary` | VLESS outbound tag |
| `vmessBackupTag` | `cloudflare-backup` | VMess outbound tag |
| `proxyOutboundTag(server)` | `node-{id}` | Batch probe per-node tag |
| `urlTestGroupTag` | `latency-test` | urltest group tag |

#### Ключевые методы

| Метод | Строки | Назначение |
|-------|--------|------------|
| `build()` | 37–68 | Полный VPN config для одного сервера |
| `buildBatchUrlTestProbeConfig()` | 74–115 | Batch latency probe |
| `_buildProxyOutbound()` | — | Единая точка: vless/vmess/trojan/hysteria2/tuic |
| `_buildOutbounds()` | — | VPN mode: один proxy + utility outbounds |
| `_buildVlessTransport()` | — | ws, http, grpc, xhttp |
| `_buildVmessTransport()` | — | ws, http, grpc |
| `_buildVmessTls()` | — | TLS + ALPN по network + uTLS + tlsInsecure |
| `_buildTrojanOutbound()` / `_buildHysteria2Outbound()` / `_buildTuicOutbound()` | — | Новые протоколы |
| `_buildProbeCommandInbound()` | 138–143 | Loopback mixed inbound (command.sock) |
| `_buildDns()` | 151–200 | DNS servers + bootstrap domain rules |

#### VLESS outbound (242–271)

```dart
Map<String, dynamic> _buildVlessOutbound(Server server, {required String tag}) {
  final outbound = <String, dynamic>{
    'type': 'vless',
    'tag': tag,
    'server': server.address,
    'server_port': server.port,
    'uuid': server.uuid,
  };
  // + flow (если не grpc/reality)
  // + tls (reality/tls)
  // + transport (ws/http/grpc/xhttp)
  return outbound;
}
```

#### VMess outbound

```dart
Map<String, dynamic> _buildVmessOutbound(Server server, {required String tag}) {
  final outbound = <String, dynamic>{
    'type': 'vmess',
    'tag': tag,
    'server': server.address.isNotEmpty
        ? server.address
        : _pickCloudflareCleanIp(),          // ← HARDCODE fallback
    'server_port': server.port > 0 ? server.port : _vmessCleanPort,  // ← 2053
    'uuid': server.uuid,
    'security': server.encryption.isNotEmpty ? server.encryption : 'auto',
    'alter_id': server.alterId,
  };
  // + transport (ws), tls
  return outbound;
}
```

### 5.3 ⚠️ Точки хардкода (Infrastructure Defaults)

> **Note:** Эти значения зашиты в коде и должны быть первым местом для поиска при смене инфраструктуры. Рекомендуется вынести в `infra_config.dart` или env-конфиг.

#### [`singbox_config_builder.dart`](lib/core/utils/singbox_config_builder.dart) — основной infra hardcode

| Значение | Строки | Назначение |
|----------|--------|------------|
| **`vpn.k1f1.xyz`**, **`safe.k1f1.xyz`** | 24–27 | DNS bootstrap domains (`_bootstrapDomains`) |
| **`safe.k1f1.xyz`** | 28, 329, 365 | VMess WS `Host` header / TLS SNI fallback (`_vmessTransportHost`) |
| **`104.16.132.229`** | 31 | Cloudflare clean IP fallback |
| **`104.16.133.229`** | 32 | Cloudflare clean IP fallback |
| **`172.67.73.4`** | 33 | Cloudflare clean IP fallback |
| Port **`2053`** | 35, 283 | VMess port fallback (`_vmessCleanPort`) |
| **`1.1.1.1`** | 162 | Direct DNS server |
| **`1.1.1.1`**, **`8.8.8.8`** | probe DNS | Probe DNS primary (direct) |
| **`https://dns.google/dns-query`** | probe DNS | Probe DNS DoH fallback |
| **`65535`** | [`ping_delay_normalizer.dart`](lib/core/utils/ping_delay_normalizer.dart) | urltest failure sentinel (`kUrlTestDelayFailure`) |
| **`127.0.0.1`** | 141 | Probe mixed inbound listen |
| Port **`10001`** | 20, 142 | Probe command inbound port |
| **`grpc`** | 311 | Default gRPC service name |
| **`/`** | 325 | Default WebSocket path |
| Private IP CIDRs | 390–408 | Route rules (RFC1918, link-local) |

```dart
// singbox_config_builder.dart:24-35
static const List<String> _bootstrapDomains = [
  'vpn.k1f1.xyz',
  'safe.k1f1.xyz',
];
static const String _vmessTransportHost = 'safe.k1f1.xyz';

static const List<String> _cloudflareCleanIps = [
  '104.16.132.229',
  '104.16.133.229',
  '172.67.73.4',
];
static const int _vmessCleanPort = 2053;
```

#### [`app_constants.dart`](lib/core/constants/app_constants.dart) — TUN/DNS ports

| Значение | Строки | Назначение |
|----------|--------|------------|
| TUN **`172.19.0.1/30`** | 54 | IPv4 TUN address |
| TUN **`fdfe:dcba:9876::1/126`** | 55 | IPv6 TUN address |
| MTU **`1420`** | 56 | TUN MTU |
| DNS port **`6450`** | 57 | sing-box DNS inbound |
| Mixed port **`6480`** | 58 | sing-box mixed inbound |

#### [`server.dart`](lib/domain/entities/server.dart) — entity defaults

| Default | Значение |
|---------|----------|
| `security` | **`reality`** |
| `fingerprint` | **`chrome`** |
| `network` | **`tcp`** |
| `encryption` | **`auto`** |

#### Прочий hardcode

| Значение | Файл | Строки | Назначение |
|----------|------|--------|------------|
| **`k1f1.xyz`** | [`server_deduplicator.dart`](lib/core/utils/server_deduplicator.dart) | 18–19 | Subscription dedup detection |
| **`https://api.telegram.org`** | [`ping_target.dart`](lib/domain/entities/ping_target.dart) | 6 | Default ping target |
| **`https://www.gstatic.com/generate_204`** | `ping_target.dart` | 11 | Google ping target |
| **`1.1.1.1`** | [`SingBoxVpnService.kt`](android/app/src/main/kotlin/com/vpnapp/SingBoxVpnService.kt) | ~269 | Android DNS fallback |
| gRPC port **`17078`** | [`core_interface_helper.dart`](lib/core/hiddify/core_interface/core_interface_helper.dart), [`HiddifyCoreHelper/main.swift`](macos/HiddifyCoreHelper/main.swift) | 15, 21 | Desktop core gRPC |
| Port **`8447`** | — | — | **Не в lib/** — только в test fixtures |

> **Note:** Port **8447** встречается только в тестовых subscription fixtures, не в production коде.

### 5.4 Связанные утилиты

| Файл | Назначение |
|------|------------|
| [`server_deduplicator.dart`](lib/core/utils/server_deduplicator.dart) | `identityKey` по протоколу; `configChanged()`; domain-over-IP dedup |
| [`ping_delay_normalizer.dart`](lib/core/utils/ping_delay_normalizer.dart) | Фильтр urltest sentinel 65535 |
| [`server_latency_tester.dart`](lib/core/utils/server_latency_tester.dart) | TCP ping (non-QUIC) + batch urltest; hy2/tuic только urltest |
| [`server_pinger.dart`](lib/core/utils/server_pinger.dart) | TCP connect ping (не QUIC) |
| [`server_sorter.dart`](lib/core/utils/server_sorter.dart) | Сортировка по ping; игнор 65535 |
| [`server_grouper.dart`](lib/core/utils/server_grouper.dart) | Группировка серверов (country, etc.) |
| [`ru_app_filter.dart`](lib/core/utils/ru_app_filter.dart) | RU split-tunnel presets |
| [`deep_link_service.dart`](lib/core/utils/deep_link_service.dart) | `vpnapp://` deep links |
| [`xhttp_transport_extra.dart`](lib/core/utils/xhttp_transport_extra.dart) | XHTTP mode normalization, HEAD probe |
| [`vk_turn_link_parser.dart`](lib/core/utils/vk_turn_link_parser.dart) | `vk-turn://` profile links |
| [`vk_turn_proxy_subscription_importer.dart`](lib/core/utils/vk_turn_proxy_subscription_importer.dart) | Subscription lines → TunnelConfig |
| [`wireguard_key_generator.dart`](lib/core/utils/wireguard_key_generator.dart) | WG keypair для VK TURN |
| [`incoming_app_link.dart`](lib/core/utils/incoming_app_link.dart) | Desktop argv / URI parsing |

### VPN data flow (упрощённо)

```mermaid
flowchart LR
  Link["proxy link / subscription URL"]
  Router["ProxyLinkParser / SubscriptionFetcher"]
  Server["Server entity + Hive 21-28"]
  Builder["SingBoxConfigBuilder"]
  JSON["sing-box JSON"]
  Probe["ServerLatencyTester urltest"]
  Platform["Platform Datasource"]
  Native["SingBoxVpnService / Desktop FFI"]

  Link --> Router --> Server --> Builder --> JSON --> Platform --> Native
  Server --> Probe
```

---

## 🔀 VK TURN (Android)

> **Android-only.** VK TURN — отдельный путь подключения через VK OAuth, TURN relay и локальный WireGuard hub. Обычные VLESS/VMess/HY2 серверы идут через sing-box как раньше; VK TURN использует тот же `SingBoxVpnService`, но трафик HY2/WG маршрутизируется на `127.0.0.1:9000`.

### Архитектура

```mermaid
flowchart LR
  UI["Flutter UI\nTunnelConfigCard"]
  Svc["VkTurnProxyService"]
  Plugin["VkTurnProxyPlugin.kt"]
  Go["libvkturnproxy.so\n(go_plugin/vk_turn_proxy)"]
  Hub["WG hub :9000"]
  VPN["SingBoxVpnService\nsing-box HY2 outbound"]
  TURN["VK TURN relay"]

  UI --> Svc --> Plugin --> Go --> TURN
  Go --> Hub
  VPN --> Hub
```

| Слой | Ключевые файлы | Роль |
|------|----------------|------|
| Flutter UI | [`tunnel_config_card.dart`](lib/presentation/widgets/tunnel_config_card.dart), [`vk_turn_calibration_page.dart`](lib/presentation/pages/settings/vk_turn_calibration_page.dart) | Профиль, captcha WebView, калибровка MTU |
| Connect flow | [`vk_turn_connect_flow.dart`](lib/services/vk_turn_connect_flow.dart) | Фазы connect, abort, notification connect |
| Bridge | [`vk_turn_proxy_service.dart`](lib/services/vk_turn_proxy_service.dart) | Method/Event channels, status stream |
| Kotlin | [`VkTurnProxyPlugin.kt`](android/app/src/main/kotlin/com/vpnapp/VkTurnProxyPlugin.kt) | JNI callbacks, status coalescing |
| Network | [`VkTurnNetworkWatcher.kt`](android/app/src/main/kotlin/com/vpnapp/VkTurnNetworkWatcher.kt) | Reload TURN при смене default network |
| VPN | [`SingBoxVpnService.kt`](android/app/src/main/kotlin/com/vpnapp/SingBoxVpnService.kt) | TUN + sing-box; отдельная ветка для `__vk_turn_proxy__` |
| Go core | [`go_plugin/vk_turn_proxy/`](go_plugin/vk_turn_proxy/) | Auth, captcha, TURN, WG multistream hub |
| Config | [`singbox_config_builder.dart`](lib/core/utils/singbox_config_builder.dart) | HY2 outbound → `127.0.0.1:9000`, split DNS, TURN bypass rules |

### Константы и каналы

Из [`app_constants.dart`](lib/core/constants/app_constants.dart):

| Constant | Значение | Назначение |
|----------|----------|------------|
| `vkTurnProxyServerId` | `__vk_turn_proxy__` | Synthetic server id в Hive/UI |
| `vkTurnProxyListenAddr` | `127.0.0.1:9000` | Локальный WG/HY2 hub |
| `vkTurnProxyChannelName` | `com.vpnapp/vk_turn_proxy` | Method channel |
| `vkTurnProxyEventChannelName` | `com.vpnapp/vk_turn_proxy/events` | Status stream |
| `vkTurnScheme` | `vk-turn` | Deep link / subscription scheme |

### Сборка native библиотеки

```bash
cd go_plugin/vk_turn_proxy
./build.sh   # требует ANDROID_NDK_HOME
# → android/app/src/main/jniLibs/*/libvkturnproxy.so
```

Справочные upstream-копии (`vk-turn-proxy-2.0/`, `wireguard-turn-android-2.2.20/`) лежат локально для чтения и **не** участвуют в сборке — см. `.gitignore`.

### VPN data flow (VK TURN)

1. Пользователь выбирает VK TURN профиль → `VkTurnConnectFlow` вызывает `VkTurnProxyService.start()`.
2. Go-клиент проходит VK auth / captcha, поднимает TURN, стартует WG hub на `:9000`.
3. `VpnConnectionBloc` подключает synthetic server `__vk_turn_proxy__`.
4. `SingBoxConfigBuilder` строит sing-box JSON с HY2 outbound на `127.0.0.1:9000` и bypass-маршрутами для TURN IP.
5. `SingBoxVpnService` поднимает TUN; при смене сети `VkTurnNetworkWatcher` инициирует reload TURN.

### TunnelConfig и Hive

Профиль VK TURN хранится в `settings_box` через [`tunnel_config_storage.dart`](lib/services/tunnel_config_storage.dart). Модель [`TunnelConfig`](lib/models/tunnel_config.dart): VPS IP, session UUID, VK call link, WG keys, stream count, TURN overrides, MTU, `turnMode` / `turnPeerType`.

### Калибровка MTU

| Компонент | Файл | Роль |
|-----------|------|------|
| Sweep logic | [`vk_turn_calibration_sweep.dart`](lib/core/services/vk_turn_calibration_sweep.dart) | Диапазон MTU шагом `vkTurnProxyMtuStep` |
| Service | [`vk_turn_calibration_service.dart`](lib/core/services/vk_turn_calibration_service.dart) | Probe через `vk_turn_traffic_probe` |
| UI | [`vk_turn_calibration_page.dart`](lib/presentation/pages/settings/vk_turn_calibration_page.dart) | Результаты + apply |
| Cubit | [`vk_turn_calibration_cubit.dart`](lib/presentation/blocs/vk_turn_calibration/vk_turn_calibration_cubit.dart) | State machine |
| Overrides | [`vk_turn_calibration_overrides.dart`](lib/services/vk_turn_calibration_overrides.dart) | Временные MTU для sweep |

### Captcha и уведомления

- **In-app:** [`vk_captcha_webview_sheet.dart`](lib/presentation/widgets/vk_captcha_webview_sheet.dart) + [`VkTurnProxyCaptchaListener`](lib/presentation/widgets/vk_turn_proxy_captcha_listener.dart)
- **Native WebView:** `VkCaptchaWebViewActivity.kt` (fullscreen fallback)
- **Notification:** `VkCaptchaNotificationHelper.kt`, [`vk_captcha_notification_service.dart`](lib/services/vk_captcha_notification_service.dart)

### VPN health (код есть, reconnect notifications выключены)

[`vpn_health_monitor.dart`](lib/services/vpn_health_monitor.dart) + [`VpnHealthWatcher`](lib/presentation/widgets/vpn_health_watcher.dart). Флаг `AppConstants.vpnReconnectNotificationsEnabled = false` — UI уведомления о reconnect отключены до валидации.

### Разблокировка VK TURN

Deep link stub: `vpnapp://unlock/vk-turn` → [`VkTurnProxyAccessService`](lib/core/services/vk_turn_proxy_access_service.dart) выставляет `dev_vk_turn_unlocked`.

### Связанные тесты

| Файл | Что проверяет |
|------|---------------|
| [`singbox_config_builder_test.dart`](test/domain/usecases/singbox_config_builder_test.dart) | HY2/VK TURN outbound, DNS detour |
| [`vk_turn_proxy_streams_test.dart`](test/services/vk_turn_proxy_streams_test.dart) | Status stream parsing |
| [`vk_turn_proxy_subscription_importer_test.dart`](test/core/utils/vk_turn_proxy_subscription_importer_test.dart) | `vk-turn://` import |

| [`vk_turn_calibration_sweep_test.dart`](test/core/services/vk_turn_calibration_sweep_test.dart) | MTU sweep |
| [`tunnel_config_storage_test.dart`](test/services/tunnel_config_storage_test.dart) | Hive tunnel keys |
| [`vk_turn_link_parser_test.dart`](test/core/utils/vk_turn_link_parser_test.dart) | `vk-turn://` parse |

---

## 🛡️ TSPU Network Audit

> Диагностика сетевых ограничений (DNS poisoning, whitelist, port filter). **Не требует VPN** — чистые TCP/DNS/HTTP пробы с устройства.

### Компоненты

| Слой | Файл | Роль |
|------|------|------|
| UI | [`tspu_audit_page.dart`](lib/presentation/pages/settings/tspu_audit_page.dart) | Запуск audit, отчёт, copy |
| State | [`tspu_audit_cubit.dart`](lib/presentation/blocs/tspu_audit/tspu_audit_cubit.dart) | Прогресс, результаты |
| Forensic | [`tspu_forensic_service.dart`](lib/core/services/tspu_forensic_service.dart) | Сетевые пробы |
| Verdicts | [`tspu_verdict_compiler.dart`](lib/core/services/tspu_verdict_compiler.dart) | Человекочитаемые вердикты |
| Settings | [`tspu_audit_settings.dart`](lib/domain/entities/tspu_audit_settings.dart) | RU VDS IP, foreign IP, DNS hosts, whitelist URLs |
| Use cases | `get_tspu_audit_settings.dart`, `set_tspu_audit_settings.dart` | Hive persistence |

### Hive keys (`tspu_audit_*`)

`ruvds_ip`, `foreign_ip`, `custom_port`, `balancer_ip`, `fronting_host`, `timeout_sec`, `system_dns_hosts`, `dns_servers`, `whitelist_urls` — см. [`app_constants.dart`](lib/core/constants/app_constants.dart).

### Вердикты (`TspuVerdictKey`)

`systemDnsPoisoned`, `dnsPortBlocked`, `whitelistMode`, `hostingAsnBlocked`, `ipSniMatching`, `portFiltering`, `balancerProtection`.

### Тесты

[`tspu_verdict_compiler_test.dart`](test/core/services/tspu_verdict_compiler_test.dart), [`tspu_audit_settings_test.dart`](test/domain/entities/tspu_audit_settings_test.dart).

---

## 🤖 Нативная обвязка и Unix-сокет (Platform Channels)

### Android Kotlin — файлы

| Файл | Путь | Роль |
|------|------|------|
| `MainActivity.kt` | [`android/app/src/main/kotlin/com/vpnapp/MainActivity.kt`](android/app/src/main/kotlin/com/vpnapp/MainActivity.kt) | Регистрация `SingBoxPlugin`, `VkTurnProxyPlugin` |
| `SingBoxPlugin.kt` | [`android/.../SingBoxPlugin.kt`](android/app/src/main/kotlin/com/vpnapp/SingBoxPlugin.kt) | Method/Event channels → start/stop/status/logs/traffic |
| `SingBoxVpnService.kt` | [`android/.../SingBoxVpnService.kt`](android/app/src/main/kotlin/com/vpnapp/SingBoxVpnService.kt) | `VpnService` + libbox TUN interface |
| `SingBoxEphemeralProxy.kt` | [`android/.../SingBoxEphemeralProxy.kt`](android/app/src/main/kotlin/com/vpnapp/SingBoxEphemeralProxy.kt) | Ephemeral proxy для batch urltest |
| `VkTurnProxyPlugin.kt` | [`android/.../VkTurnProxyPlugin.kt`](android/app/src/main/kotlin/com/vpnapp/VkTurnProxyPlugin.kt) | VK TURN Method/Event channels → JNI |
| `VkTurnNetworkWatcher.kt` | [`android/.../VkTurnNetworkWatcher.kt`](android/app/src/main/kotlin/com/vpnapp/VkTurnNetworkWatcher.kt) | Network callback → TURN reload |
| `InstalledAppsChannel.kt` | [`android/.../InstalledAppsChannel.kt`](android/app/src/main/kotlin/com/vpnapp/InstalledAppsChannel.kt) | Список установленных приложений |
| `VkCaptchaWebViewActivity.kt` | [`android/.../VkCaptchaWebViewActivity.kt`](android/app/src/main/kotlin/com/vpnapp/VkCaptchaWebViewActivity.kt) | Fullscreen captcha WebView |
| `VkTurnProxyNative.kt` | [`android/.../VkTurnProxyNative.kt`](android/app/src/main/kotlin/com/vpnapp/VkTurnProxyNative.kt) | JNI load + native calls |
| `VpnReconnectNotificationHelper.kt` | [`android/.../VpnReconnectNotificationHelper.kt`](android/app/src/main/kotlin/com/vpnapp/VpnReconnectNotificationHelper.kt) | Reconnect notification (disabled) |

Native libs: `android/libs/libcore.aar` (Hiddify libcore, не в git); `jniLibs/*/libvkturnproxy.so` (собирается из `go_plugin/vk_turn_proxy/`).

### Platform channels

Из [`app_constants.dart`](lib/core/constants/app_constants.dart):

| Channel | Name | Тип |
|---------|------|-----|
| Method | `com.vpnapp/singbox` | start, stop, reload, getStatus, getLogs |
| Event | `com.vpnapp/singbox/status` | VPN status stream |
| Event | `com.vpnapp/singbox/traffic` | Upload/download stats |
| Event | `com.vpnapp/singbox/notification_action` | Notification button actions |
| Method | `com.vpnapp/vk_turn_proxy` | VK TURN start/stop/status |
| Event | `com.vpnapp/vk_turn_proxy/events` | VK TURN phased status stream |

Dart-side: [`singbox_platform_datasource.dart`](lib/data/datasources/singbox_platform_datasource.dart).

### command.sock — Unix-сокет управления

#### Путь сокета

Сокет **не** имеет фиксированного абсолютного пути. Создаётся по адресу:

```
{context.filesDir}/command.sock
```

где `context.filesDir` = internal app files directory Android.

#### Константы (SingBoxEphemeralProxy.kt)

```kotlin
private const val PROBE_COMMAND_INBOUND_TAG = "probe-command"
private const val PROBE_COMMAND_INBOUND_PORT = 10001
private const val COMMAND_SOCK_NAME = "command.sock"
private const val SOCKET_WAIT_MS = 10_000L
```

#### CommandServer.start()

Единственный вызов `.start()` — в `ensureCommandServerStarted()`:

```kotlin
// SingBoxEphemeralProxy.kt:207-212
private fun ensureCommandServerStarted(server: CommandServer) {
    if (commandServerStarted) return
    server.start()
    commandServerStarted = true
    Log.i(TAG, "CommandServer.start() OK")
}
```

Вызывается из `applyConfig()` (line 74) **до** `startOrReloadService()`.

> **Note:** `SingBoxVpnService` (основной VPN tunnel) **не** вызывает `CommandServer.start()` — только `startOrReloadService()`.

#### Sequence diagram — urltest flow

```mermaid
sequenceDiagram
  participant Dart as ServerLatencyTester
  participant Proxy as SingBoxEphemeralProxy
  participant Libbox as Libbox/Hiddify
  participant Sock as command.sock

  Dart->>Proxy: applyConfig(probe JSON with mixed:10001)
  Proxy->>Libbox: Libbox.setup(basePath=filesDir)
  Proxy->>Libbox: CommandServer.start()
  Libbox->>Sock: create filesDir/command.sock
  Proxy->>Libbox: startOrReloadService(probe config)
  Proxy->>Sock: waitForCommandSocket(timeout=10s)
  Proxy->>Libbox: StandaloneCommandClient.urlTest(groupTag)
  Libbox-->>Proxy: outbound delays
  Proxy-->>Dart: Map of tag → latency ms
```

#### Dart trigger — probe inbound

В `buildBatchUrlTestProbeConfig()` создаётся скрытый loopback inbound, который заставляет libbox создать `command.sock`:

```dart
// singbox_config_builder.dart:18-20, 138-143
static const String probeCommandInboundTag = 'probe-command';
static const int probeCommandInboundPort = 10001;

Map<String, dynamic> _buildProbeCommandInbound() => {
  'type': 'mixed',
  'tag': probeCommandInboundTag,
  'listen': '127.0.0.1',
  'listen_port': probeCommandInboundPort,
};
```

### VPN tunnel vs Ephemeral proxy

| Режим | Kotlin class | CommandServer.start() | Config source |
|-------|-------------|----------------------|---------------|
| **VPN tunnel** | `SingBoxVpnService` | ❌ Нет | `SingBoxConfigBuilder.build()` |
| **Urltest probe** | `SingBoxEphemeralProxy` | ✅ Да | `SingBoxConfigBuilder.buildBatchUrlTestProbeConfig()` |

---

## 🖥️ Desktop (Windows / macOS)

| Компонент | Файл | Роль |
|-----------|------|------|
| gRPC client | [`hiddify_core_service.dart`](lib/core/hiddify/hiddify_core_service.dart) | Start/stop/reload core, status stream |
| FFI bindings | [`core_interface/`](lib/core/hiddify/core_interface/) | Generated + desktop FFI |
| Desktop datasource | [`singbox_platform_datasource_desktop.dart`](lib/data/datasources/singbox_platform_datasource_desktop.dart) | Единый API с Android datasource |
| Core paths | [`core_directories.dart`](lib/core/hiddify/core_directories.dart) | Config/working dirs |
| Shell | [`desktop_shell.dart`](lib/core/platform/desktop_shell.dart) | Tray icon, hide window, admin relaunch |
| Privileged helper | [`macos/HiddifyCoreHelper/main.swift`](macos/HiddifyCoreHelper/main.swift) | gRPC **:17078** (TUN privileges) |
| Binaries | [`native/macos/bin/`](native/macos/bin/), [`native/windows/bin/`](native/windows/bin/) | `hiddify-core` + wintun (не в git) |

### Подготовка native libs

| Платформа | Скрипт | CI |
|-----------|--------|-----|
| Windows | [`scripts/prepare_windows_libs.ps1`](scripts/prepare_windows_libs.ps1) | [`.github/workflows/windows-build.yml`](.github/workflows/windows-build.yml) |
| macOS | [`scripts/prepare_macos_libs.sh`](scripts/prepare_macos_libs.sh) | [`.github/workflows/macos-build.yml`](.github/workflows/macos-build.yml) |

### Особенности desktop

- **Admin/root** нужен для TUN (Release; Debug на macOS — без relaunch для hot reload).
- **Split tunnel:** sing-box `process_name` rules (`chrome.exe`, `Telegram`, …).
- **Tray:** закрытие окна не останавливает VPN (`tray_manager`).
- **Deep link:** `vpnapp://` в Info.plist (macOS) / registry (Windows, см. [`scripts/register_vpnapp_protocol.reg`](scripts/register_vpnapp_protocol.reg)).
- VK TURN **не поддерживается** на desktop (только Android).

---

## 🔗 Deep links и импорт

| Схема | Пример | Обработчик |
|-------|--------|------------|
| Add server | `vpnapp://add?link=vless%3A%2F%2F...` | [`deep_link_service.dart`](lib/core/utils/deep_link_service.dart) |
| Raw link | `vless://`, `vmess://`, … | `ProxyLinkParser` в main / clipboard |
| VK TURN unlock | `vpnapp://unlock/vk-turn` | `VkTurnProxyAccessService` |
| Desktop argv | `--dart-entry-point-args` | [`incoming_app_link.dart`](lib/core/utils/incoming_app_link.dart) |

Пакеты: `app_links` (mobile), clipboard paste на desktop. Subscription URL — HTTP через `dio` в [`subscription_fetcher.dart`](lib/core/utils/subscription_fetcher.dart).

---

## 🧩 Use cases, сервисы и global listeners

### Use cases (20)

| Use case | Файл |
|----------|------|
| `ConnectVpn` | [`connect_vpn.dart`](lib/domain/usecases/connect_vpn.dart) |
| `DisconnectVpn` | [`disconnect_vpn.dart`](lib/domain/usecases/disconnect_vpn.dart) |
| `ReloadVpn` | [`reload_vpn.dart`](lib/domain/usecases/reload_vpn.dart) |
| `GetVpnStatus` / `GetVpnStatusStream` / `GetVpnTrafficStream` | status + traffic streams |
| `GetServers` / `UpdateServer` / `DeleteServer` | server CRUD |
| `AddServerFromLink` / `AddServersFromSubscription` / `UpdateSubscription` | import |
| `GetDevSettings` / `SetDevSettings` | dev + ping settings |
| `GetConnectionSettings` / `SetConnectionSettings` | MTU, fragment |
| `GetSplitTunnelConfig` / `SetSplitTunnelConfig` | split tunnel |
| `GetTspuAuditSettings` / `SetTspuAuditSettings` | TSPU audit |

### Global shell listeners (`app_router.dart`)

| Widget | Роль |
|--------|------|
| `VpnCommandGatewayBinder` | Notification actions → bloc |
| `VkTurnProxyCaptchaListener` | Captcha sheet lifecycle |
| `VkTurnNetworkReloadListener` | Network change → VK reload |
| `VkTurnNotificationConnectListener` | Notification "Connect" for VK TURN |
| `VpnHealthWatcher` | Degraded connection detection |
| `VpnNotificationListener` | Foreground notification sync |

### Singleton services (`lib/services/`)

| Сервис | Роль |
|--------|------|
| `VkTurnProxyService` | Android VK TURN bridge (не в GetIt — `instance`) |
| `VkTurnConnectFlow` | Orchestration connect phases |
| `TunnelConfigStorage` | Hive read/write TunnelConfig |
| `VpnHealthMonitor` | Traffic/phase health checks |
| `VpnReconnectNotificationService` | Reconnect prompts (feature-flagged off) |

---

## 🧪 Тестирование и CI

### Запуск

```bash
flutter test                    # все 37 тестов
flutter test test/core/utils/   # только parsers
```

### Покрытие по зонам

| Зона | Примеры тестов |
|------|----------------|
| Parsers | `vless_parser_test`, `hysteria2_parser_test`, `vk_turn_link_parser_test` |
| Config | `singbox_config_builder_test` (VLESS, VMess, VK TURN HY2) |
| Cubit | `server_list_cubit_test` |
| Widgets | `server_tile_test`, `latency_badge_test`, `traffic_display_test` |
| TSPU | `tspu_verdict_compiler_test` |
| VK TURN | `vk_turn_proxy_streams_test`, `vk_turn_calibration_sweep_test` |
| Storage | `tunnel_config_storage_test`, `hive_box_opener_test` |

Dev deps: `bloc_test`, `mocktail`, `flutter_lints`.

### CI (GitHub Actions)

- **macOS:** сборка release `.app` + core helper
- **Windows:** сборка release `.exe` + DLL bundle

Файлы: [`.github/workflows/`](.github/workflows/). Android/iOS CI **нет** — локальная сборка + `libcore.aar` / `libvkturnproxy.so`.

### Локальные справочники (не в git)

`vk-turn-proxy-2.0/`, `wireguard-turn-android-2.2.20/` — upstream reference, см. `.gitignore` / `.cursorignore`.

---

## Связанные документы

| Документ | Содержание |
|----------|------------|
| [README.md](README.md) | Setup, сборка AAR/DLL, CI |
| [flutter_launcher_icons.yaml](flutter_launcher_icons.yaml) | Генерация launcher icons |
| [scripts/](scripts/) | Build/prep scripts для native libs |

---

*Последнее обновление: полный аудит стека и модулей (VK TURN, TSPU, desktop, CI).*
