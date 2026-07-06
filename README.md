<div align="center">

# KIFI VPN

**Клиент multi-protocol VPN и VK TURN для Android, Windows и macOS**

[![Flutter](https://img.shields.io/badge/Flutter-3.19+-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.3+-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows%20%7C%20macOS-lightgrey)](https://github.com/Kifurrka/Kifi_VPN_app)
[![sing-box](https://img.shields.io/badge/VPN-sing--box%20%2F%20Hiddify%20libcore-0ea5e9)](https://github.com/SagerNet/sing-box)
[![VK TURN](https://img.shields.io/badge/VK%20TURN-Go%20%2B%20JNI-00ADD8?logo=go&logoColor=white)](go_plugin/vk_turn_proxy/)
[![Stack](https://img.shields.io/badge/Stack-BLoC%20%C2%B7%20Hive%20%C2%B7%20go__router-8b5cf6)](DEVELOPER_GUIDE.md)

[Репозиторий](https://github.com/Kifurrka/Kifi_VPN_app) · [Developer Guide](DEVELOPER_GUIDE.md)

</div>

---

## О проекте

KIFI VPN — это **клиентская часть** сервиса: мобильное и desktop-приложение, которое подключает пользователя к VPN-инфраструктуре, управляет узлами, пингом, split tunnel и (на Android) отдельным каналом **VK TURN** для звонков через TURN relay.

Приложение не заменяет сервер и бота — оно принимает от них конфигурацию и устанавливает туннель на устройстве.

---

## Место в экосистеме сервиса

Помимо клиента, сервис состоит из трёх внешних компонентов:

| Компонент | Роль |
|-----------|------|
| **Telegram-бот** | Выдаёт подписки, proxy-ссылки, deep links в приложение; отдельно — доступ к VK TURN |
| **VPN-сервер** | Marzban / sing-box: узлы VLESS, VMess, Trojan, Hysteria2, TUIC |
| **VK TURN-сервер** | vk-turn-proxy на VPS: OAuth VK, TURN relay, сигналинг для звонков |

```mermaid
flowchart TB
  subgraph users [Пользователь]
    App[KIFI_VPN_app]
  end

  subgraph distribution [Дистрибуция]
    Bot[Telegram_бот]
  end

  subgraph infra [Инфраструктура]
    Panel[VPN_сервер_Marzban_sing-box]
    VkTurn[VK_TURN_сервер_vk-turn-proxy]
  end

  Bot -->|"subscription URL, vless/vmess/…, vpnapp://"| App
  Bot -->|"vpnapp://unlock/vk-turn"| App
  App -->|"sing-box JSON, TUN"| Panel
  App -->|"OAuth, TURN, WG hub :9000"| VkTurn
  Panel --> Internet
  VkTurn --> Internet
```

### Потоки входа и выхода

**1. Обычный VPN (proxy-узлы)**

1. Пользователь получает в боте **URL подписки** или отдельную ссылку (`vless://`, `vmess://`, …).
2. Приложение загружает подписку (`dio`), парсит строки и сохраняет узлы в **Hive**.
3. Пользователь выбирает узел, при необходимости запускает **batch urltest ping**.
4. `SingBoxConfigBuilder` собирает JSON → нативный слой поднимает **TUN** → трафик идёт на VPN-сервер.

**2. VK TURN (только Android)**

1. Бот присылает ссылку разблокировки `vpnapp://unlock/vk-turn` (отдельная подписка на VK TURN).
2. Пользователь импортирует профиль `vk-turn://` или настраивает tunnel config на экране Nodes.
3. Go-клиент (`libvkturnproxy.so`) проходит VK auth / captcha, поднимает **TURN** и локальный **WG hub** на `127.0.0.1:9000`.
4. sing-box маршрутизирует HY2 outbound на hub → VPN поверх TURN.

**3. Deep link «добавить сервер»**

```
vpnapp://add?link=vless%3A%2F%2F...
```

Тап по ссылке из бота → `app_links` / desktop argv → парсер → узел добавляется без ручного ввода.

> **Документация для разработчиков.** Карта кода, парсеры, platform channels, хардкод инфраструктуры, тесты и CI — в **[DEVELOPER_GUIDE.md](DEVELOPER_GUIDE.md)**.

---

## Внедрённые решения

### Архитектура и состояние

- **Clean Architecture** — `presentation` → `domain` (20 use cases) → `data` → `core`
- **GetIt** — dependency injection ([`lib/core/di/injection.dart`](lib/core/di/injection.dart))
- **BLoC / Cubit** — `VpnConnectionBloc`, `ServerListCubit`, `SplitTunnelCubit`, `LocaleCubit`, `TspuAuditCubit`, `VkTurnCalibrationCubit`
- **go_router** — shell с вкладками + push-маршруты (logs, dev settings, TSPU, VK calibration)

### VPN и протоколы

- **sing-box** через **Hiddify libcore** (AAR на Android, DLL/dylib + FFI/gRPC на desktop)
- Поддерживаемые схемы: **VLESS** (Reality, WS, gRPC, XHTTP/SplitHTTP), **VMess**, **Trojan**, **Hysteria2**, **TUIC**
- Единый роутер ссылок [`ProxyLinkParser`](lib/core/utils/proxy_link_parser.dart) и генератор конфига [`SingBoxConfigBuilder`](lib/core/utils/singbox_config_builder.dart)
- **Split tunneling** — include/exclude; Android по package name, desktop по `process_name`
- **Anti-DPI** — MTU и TLS fragment (настройки в Hive, UI минимальный)

### Android

- `VpnService` + foreground notification (`flutter_foreground_task`)
- **Ephemeral proxy** + `command.sock` для batch urltest без полного VPN
- Список установленных приложений для split tunnel (platform channel)

### VK TURN (Android)

- Go **c-shared** → `libvkturnproxy.so` (JNI), сборка: [`go_plugin/vk_turn_proxy/build.sh`](go_plugin/vk_turn_proxy/build.sh)
- WireGuard **multistream hub**, VK OAuth, slider captcha (WebView + native activity)
- Reload TURN при смене default network (`VkTurnNetworkWatcher`)
- **MTU calibration** — sweep и apply оптимального MTU для WG path

### Desktop (Windows / macOS)

- **FFI + gRPC** (`:17078`) к Hiddify core; macOS — privileged helper `HiddifyCoreHelper`
- **System tray** — закрытие окна не рвёт VPN (`tray_manager`, `window_manager`)
- Admin / root для TUN (Release на macOS; UAC на Windows)

### Узлы и UX

- Группировка по подпискам, пользовательский порядок групп
- Latency badges с настраиваемыми порогами (зелёный / жёлтый / красный)
- **Config inspector** — long-press на плитке узла (dev setting)
- Рекомендованный узел на Home, live traffic stream

### Диагностика

- **TSPU Network Audit** — DNS/port/HTTP пробы с устройства без VPN; вердикты о блокировках (страница в Settings)

### Прочее

- Локализация **EN / RU** через кастомный `AppStrings` (без `.arb`)
- Персистентность **Hive** — `servers_box`, `settings_box`
- **37** unit/widget тестов; CI: [macOS](.github/workflows/macos-build.yml) и [Windows](.github/workflows/windows-build.yml) release builds

---

## Интерфейс

Скриншоты кладутся в [`docs/screenshots/`](docs/screenshots/). Ниже — плейсхолдеры: замените пути на реальные файлы или URL.

### Главный экран (Home)

<!-- SCREENSHOT: docs/screenshots/home.png -->
![Главный экран — кнопка подключения, трафик, VK plaque](docs/screenshots/home.png)

*Вставить: Home после выбора сервера — видны статус подключения, upload/download и рекомендованный узел.*

### Узлы (Servers)

<!-- SCREENSHOT: docs/screenshots/servers.png -->
![Экран узлов — подписки, ping badges, сортировка](docs/screenshots/servers.png)

*Вставить: список узлов с группами подписок и цветными badge пинга.*

### Добавление сервера

<!-- SCREENSHOT: docs/screenshots/add_server.png -->
![Bottom sheet добавления — ссылка или subscription URL](docs/screenshots/add_server.png)

*Вставить: sheet «+» с полем для `vless://` / URL подписки.*

### VK TURN

<!-- SCREENSHOT: docs/screenshots/vk_turn.png -->
![Карточка VK TURN — профиль и параметры туннеля](docs/screenshots/vk_turn.png)

*Вставить: секция VK TURN на Nodes — tunnel config, connect, статус фаз.*

### Split tunnel

<!-- SCREENSHOT: docs/screenshots/split_tunnel.png -->
![Split tunnel — режим include/exclude и список приложений](docs/screenshots/split_tunnel.png)

*Вставить: экран split tunnel с переключателем режима и списком apps.*

### Настройки

<!-- SCREENSHOT: docs/screenshots/settings.png -->
![Настройки — подписка, ping, вход в dev/TSPU](docs/screenshots/settings.png)

*Вставить: Settings с блоками подписки, ping и ссылками на расширенные экраны.*

### Desktop (tray)

<!-- SCREENSHOT: docs/screenshots/desktop_tray.png -->
![Desktop — окно приложения и иконка в system tray](docs/screenshots/desktop_tray.png)

*Вставить: Windows или macOS — главное окно + tray при активном VPN.*

<details>
<summary>Дополнительные скриншоты (опционально)</summary>

| Файл | Содержание |
|------|------------|
| `docs/screenshots/vk_turn_calibration.png` | Страница калибровки MTU |
| `docs/screenshots/tspu_audit.png` | TSPU Network Audit — отчёт |
| `docs/screenshots/logs.png` | Экран логов sing-box |

</details>

---

## Подход к разработке

Проект создавался **с активным использованием ИИ** — для генерации и рефакторинга кода, документации и ускорения рутины.

При этом **архитектура, бизнес-логика и ключевые решения — на стороне разработчика:**

- выбор слоёв (Clean Architecture, границы domain/data/core);
- сценарии connect/disconnect, VK TURN, ping, subscription refresh;
- продуктовые приоритеты (что в релиз, что за feature flag);
- **поиск, воспроизведение и исправление багов**, в том числе в нативных и сетевых краевых случаях;
- финальная приёмка поведения на реальных устройствах и сетях.

ИИ здесь — инструмент скорости, а не замена ответственности за дизайн системы.

---

## Локальная сборка

### Требования

- [Flutter SDK](https://docs.flutter.dev/get-started/install) `>= 3.19`, Dart `>= 3.3`
- **Android:** Android SDK, NDK (для пересборки VK TURN Go lib)
- **Windows:** Visual Studio 2022 (Desktop C++, Windows SDK)
- **macOS:** Xcode + command line tools

### Клонирование

```bash
git clone https://github.com/Kifurrka/Kifi_VPN_app.git
cd Kifi_VPN_app
flutter pub get
flutter test   # опционально, 37 тестов
```

### Android

**1. sing-box AAR** (не в git, >100 MB):

```bash
# Вариант A — Hiddify libcore (рекомендуется)
git clone https://github.com/hiddify/hiddify-core
# Собрать по их README → libcore.aar
cp libcore.aar android/libs/libcore.aar

# Вариант B — gomobile bind sing-box
go install golang.org/x/mobile/cmd/gomobile@latest
gomobile init
gomobile bind -target android -androidapi 21 -o libcore.aar github.com/sagernet/sing-box/mobile
cp libcore.aar android/libs/
```

**2. VK TURN native lib** (уже в репо; пересобрать при изменении Go):

```bash
cd go_plugin/vk_turn_proxy
./build.sh   # нужен ANDROID_NDK_HOME
# → android/app/src/main/jniLibs/*/libvkturnproxy.so
```

**3. Запуск**

```bash
flutter run
# или
flutter build apk --release
```

### Windows

```powershell
./scripts/prepare_windows_libs.ps1   # hiddify-core.dll, wintun.dll → native/windows/bin/
flutter pub get
flutter run -d windows               # UAC для TUN
flutter build windows --release
# Артефакт: build/windows/x64/runner/Release/kifi_vpn.exe
```

Другие VPN-клиенты (WireGuard и т.п.) могут конфликтовать с wintun. Deep link `vpnapp://` — [`scripts/register_vpnapp_protocol.reg`](scripts/register_vpnapp_protocol.reg).

### macOS

```bash
./scripts/prepare_macos_libs.sh      # hiddify-core.dylib → native/macos/bin/
flutter pub get
flutter run -d macos                 # Debug: UI без admin relaunch
```

**VPN connect требует Release** (admin для TUN):

```bash
flutter build macos --release
codesign --force --deep --sign - build/macos/Build/Products/Release/kifi_vpn.app
xattr -cr build/macos/Build/Products/Release/kifi_vpn.app
open build/macos/Build/Products/Release/kifi_vpn.app
```

Закрытие окна сворачивает в tray; VPN продолжает работать.

### Что не хранится в git

| Артефакт | Путь |
|----------|------|
| Hiddify AAR | `android/libs/libcore.aar` |
| Desktop core binaries | `native/windows/bin/`, `native/macos/bin/` |
| Справочные upstream-копии | `vk-turn-proxy-2.0/`, `wireguard-turn-android-2.2.20/` (локально, см. `.gitignore`) |

Порты TUN/DNS, platform channels, детали CI — в **[DEVELOPER_GUIDE.md](DEVELOPER_GUIDE.md)**.

---

<div align="center">

**KIFI VPN** · [GitHub](https://github.com/Kifurrka/Kifi_VPN_app) · [Developer Guide](DEVELOPER_GUIDE.md)

</div>
