# VLESS VPN App

Flutter VPN application powered by sing-box with VLESS Reality protocol, Clean Architecture, BLoC, and Android Split Tunneling.

## Architecture

```
lib/
├── core/            # constants, DI, theme, router, utils
├── data/            # models (Hive), datasources, repository impls
├── domain/          # entities, repositories (abstract), use cases
└── presentation/    # BLoC/Cubit, pages, widgets
```

## Setup

### 1. Get the sing-box AAR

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

After placing the AAR, uncomment the dependency in `android/app/build.gradle`:
```gradle
implementation(name: 'libcore', ext: 'aar')
```

Then in `SingBoxVpnService.kt`, replace the stub calls with the real Libcore API:
```kotlin
Libcore.startService(config)   // instead of the stub
Libcore.stopService()
```

### 2. Flutter setup

```bash
flutter pub get
flutter pub run build_runner build --delete-conflicting-outputs
```

### 3. Run on Android

```bash
flutter run
```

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
- **Exclude Apps** — all traffic through VPN, except selected apps (default)
- **Include Apps** — only selected apps use VPN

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
