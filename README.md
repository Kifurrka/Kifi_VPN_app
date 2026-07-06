# KIFI VPN

Flutter VPN application powered by sing-box with VLESS Reality protocol, Clean Architecture, BLoC, split tunneling on Android, Windows, and macOS.

Supported platforms:
- **Android** — VpnService + Hiddify libcore AAR
- **Windows** — TUN via Hiddify libcore DLL (FFI + gRPC), admin rights required
- **macOS** — TUN via Hiddify libcore dylib (FFI + gRPC), admin rights required

## Architecture

```
lib/
├── core/            # constants, DI, theme, router, utils, hiddify/
├── data/            # models (Hive), datasources, repository impls
├── domain/          # entities, repositories (abstract), use cases
└── presentation/    # BLoC/Cubit, pages, widgets
```

## Setup

### Android

#### 1. Get the sing-box AAR

The Android native layer uses sing-box via a Go mobile binding (AAR). You have two options:

**Option A — Build from Hiddify libcore (recommended)**
```bash
git clone https://github.com/hiddify/hiddify-core
cd hiddify-core
# Follow their build instructions; output: libcore.aar
cp libcore.aar /path/to/vless_vpn_app/android/libs/libcore.aar
```

**Option B — Build sing-box with gomobile**
```bash
go install golang.org/x/mobile/cmd/gomobile@latest
gomobile init
gomobile bind -target android -androidapi 21 -o libcore.aar github.com/sagernet/sing-box/mobile
```

#### 2. Run on Android

```bash
flutter pub get
flutter run
```

### Windows

#### 1. Prerequisites

- Windows 10/11 x64
- [Visual Studio 2022](https://visualstudio.microsoft.com/) with **Desktop development with C++** and Windows 10/11 SDK
- [Flutter SDK](https://docs.flutter.dev/get-started/install/windows) with Windows desktop enabled

#### 2. Download Hiddify core DLLs

```powershell
./scripts/prepare_windows_libs.ps1
```

This downloads `hiddify-core.dll`, `wintun.dll`, and related files into `native/windows/bin/`.

Alternatively on macOS/Linux before cross-platform development:

```bash
./scripts/prepare_windows_libs.sh
```

#### 3. Build and run

```powershell
flutter pub get
flutter run -d windows
```

The app requests **administrator privileges** (required for TUN). Accept the UAC prompt.

Release build:

```powershell
flutter build windows --release
```

Output: `build/windows/x64/runner/Release/kifi_vpn.exe` plus bundled DLLs.

### macOS

#### 1. Prerequisites

- macOS 12.0 or later
- [Xcode](https://developer.apple.com/xcode/) with command-line tools
- [Flutter SDK](https://docs.flutter.dev/get-started/install/macos) with macOS desktop enabled

#### 2. Download Hiddify core dylib

```bash
./scripts/prepare_macos_libs.sh
```

This downloads `hiddify-core.dylib` into `native/macos/bin/`.

#### 3. Build and run

```bash
flutter pub get
flutter run -d macos
```

`flutter run` uses a **Debug** build: admin relaunch is skipped so hot reload and DevFS keep working. UI, servers, and paste/deep links can be tested this way. **VPN connect requires a Release build** (admin prompt on launch):

Release build:

```bash
flutter build macos --release
codesign --force --deep --sign - build/macos/Build/Products/Release/kifi_vpn.app
xattr -cr build/macos/Build/Products/Release/kifi_vpn.app
open build/macos/Build/Products/Release/kifi_vpn.app
```

The release app requests **administrator privileges** (required for TUN). Accept the password prompt on first launch.

Output: `build/macos/Build/Products/Release/kifi_vpn.app` with `hiddify-core.dylib` in `Contents/Frameworks/`.

Alternatively, build release without running via Flutter tooling:

```bash
flutter build macos --release
codesign --force --deep --sign - build/macos/Build/Products/Release/kifi_vpn.app
xattr -cr build/macos/Build/Products/Release/kifi_vpn.app
```

#### macOS notes

- Split tunneling uses sing-box `process_name` rules (bundle executable names such as `Telegram`)
- Close button hides the window; VPN keeps running in the system tray
- Deep links use the `vpnapp://` URL scheme registered in Info.plist

#### Windows notes

- Split tunneling uses sing-box `process_name` rules (`telegram.exe`, etc.)
- Close button minimizes to the system tray; VPN keeps running
- Other active VPN clients (WireGuard/OpenVPN) may conflict with wintun
- Register custom URL scheme `vpnapp://` via registry if deep links are needed outside the app

## Deep Links (Telegram Bot)

Configure your Telegram bot to send links in the format:

```
vpnapp://add?link=vless%3A%2F%2F<uuid>%40<host>%3A<port>%3Fsecurity%3Dreality%26pbk%3D...%26sid%3D...%26sni%3D...%26fp%3Dchrome%23<name>
```

Or send raw `vless://` links — the app handles both schemes.

The user taps the link → Android opens the app → server is added automatically.

## Adding Servers Manually

Tap **+** on the Servers screen and paste a `vless://` link:

```
vless://uuid@host:port?security=reality&pbk=PUBLIC_KEY&sid=SHORT_ID&sni=SNI&fp=chrome#Server Name
```

## Split Tunneling

Navigate to **Settings → Split Tunneling**:
- **Exclude** — all traffic through VPN, except selected apps/processes (default)
- **Include** — only selected apps/processes use VPN

On Android, rules use package names. On Windows and macOS, rules use process names such as `chrome.exe` or `Telegram`.

## State Management

```
VpnConnectionBloc  — handles connect/disconnect, status stream, traffic, timer
ServerListCubit    — server CRUD, selected server
SplitTunnelCubit   — app rules, mode switching, search
```

## sing-box Config (VLESS Reality)

The `SingBoxConfigBuilder` generates the following config structure:

```json
{
  "inbounds": [{ "type": "tun", "auto_route": true }],
  "outbounds": [{
    "type": "vless",
    "flow": "xtls-rprx-vision",
    "tls": {
      "reality": { "enabled": true, "public_key": "...", "short_id": "..." },
      "utls": { "fingerprint": "chrome" }
    }
  }]
}
```

## Testing

```bash
flutter test
```
