# Droid

A secure, peer-to-peer file-sharing application built with Flutter. It runs on **Android, Windows, macOS, Linux, and iOS**. 

Devices on the same local network (WiFi) automatically discover each other and transfer files directly via secure sockets — no internet access, no external servers, and no cloud integration required. Think of it as a premium, privacy-respecting, and completely local alternative to SHAREit or Xender.

---

## 🌟 Key Features

- **Auto-discovery** — Utilizes mDNS to instantly discover nearby devices; includes a manual IP entry fallback.
- **Fast, Direct TCP Transfers** — Files are streamed in chunks (keeping memory usage flat) over TCP socket connections with SHA-256 integrity verification.
- **End-to-End Security** — Connections are secured using TLS with self-signed certificates generated dynamically on each device. Employs TOFU (Trust On First Use) certificate fingerprint pinning to verify trusted devices.
- **Pause & Resume** — Fully supports pausing and resuming. Interrupted transfers automatically resume from the exact byte offset where they left off.
- **Batch & Folder Support** — Easily send multiple files and complete folder structures in a single action.
- **Share via Web Link** — Share files with devices that don't have the Droid app installed by hosting a temporary local HTTP server, allowing them to download the files directly via any web browser on the same WiFi.
- **Universal Clipboard Sync** — Push clipboard text instantly between connected devices, with a local persistent log of clipboard history.
- **Background-Friendly (Android)** — Runs as an Android Foreground Service displaying live transfer progress notifications, allowing you to share files from other applications using the system share sheet.

---

## 📐 Design & Visual Identity

Droid features a premium, custom-designed visual theme called **"aurora glass"**:
- **Palette**: Deep near-black navy canvas (`#05070F` - `#11172A`) with slowly drifting radial cyan/violet/azure glows.
- **Glassmorphism**: Translucent, frosted glass cards with interactive hover-lift and press-scale feedback.
- **Clean Semantics**: 
  - **Send**: Cyan color theme, arrows pointing upwards (↑)
  - **Receive**: Violet color theme, arrows pointing downwards (↓)
- **Accessibility**: High-contrast ratios, flexible text resizing, full screen-reader label compliance, and a reduced-motion setting that freezes all background animations.

---

## 🏗️ Architecture

Droid is built using a vertical, **Feature-first Clean Architecture** layout. Each feature (`discovery`, `transfer`, `history`, `settings`, `home`) is separated into three layers:
- **Presentation**: UI widgets, screens, and Riverpod State Notifiers.
- **Domain**: Pure business logic, entity definitions, and interface specifications.
- **Data**: Socket management, mDNS responders, serialization, and persistence logic.

```
lib/
├── main.dart                 # App entry point, bootstrap, background service setup
├── app.dart                  # Router setup, sharing intents, global incoming request dialogs
├── core/
│   ├── constants/            # Port numbers, protocol identifiers, name constants
│   ├── router/               # go_router configuration and navigation animations
│   ├── theme/                # Theme extensions, palettes, and background canvas
│   └── utils/                # TLS generation, firewall helpers, Android locks, formatters, logging
└── features/
    ├── discovery/            # DNS-SD/mDNS client (browsing) and responder (advertising)
    ├── transfer/             # TCP/TLS engine, HTTP link-sharing, clipboard sync, transfer views
    ├── history/              # Transferred file list, JSON-backed logs (capped at 500)
    ├── settings/             # User settings, TLS cert fingerprint pinning, trusted peers
    └── home/                 # Main control dashboard and quick action panels
```

### Protocol & Sockets
- **mDNS Service**: Advertises on `_localshare._tcp.local`. On Android, a multicast lock is acquired.
- **Wire Protocol**: Utilizes newline-delimited JSON for handshakes (`connect`, `file_transfer` headers, `file_ready` offset, `file_result`, `clipboard` and `ping`/`pong` keep-alives) combined with raw byte streams for file payloads.
- **Persistence**: Plain JSON files (`droid_settings.json` and `droid_history.json`) stored in the application's document directory. No external database engines are required.

---

## 🚀 Running the App

### Prerequisites
Make sure you have [Flutter SDK](https://flutter.dev/docs/get-started/install) installed.

### Build and Run
```bash
# Retrieve dependencies
flutter pub get

# Run on your default connected device
flutter run
```

*Note: Both devices must be on the same local subnet. On Windows, ensure you allow the application through the Windows Defender Firewall (a helper utility is included in Settings).*

### Automated Tests
To run unit and widget tests (including multi-peer protocol transfer tests over loopback):
```bash
flutter test
```

### Release Builds
You can compile release packages for all supported platforms using:
```bash
# Android APK
flutter build apk

# Desktop Platforms
flutter build windows
flutter build macos
flutter build linux

# iOS (Requires macOS with Xcode)
flutter build ios
```

---

## 🔒 Security Model

- **Dynamic Certificates**: Uses `SecureServerSocket` and `SecureSocket`. Keys are generated locally on-device.
- **TOFU (Trust On First Use)**: The first time you accept a connection from a peer, its certificate fingerprint is saved. Subsequent connections verify that the fingerprint matches, preventing Man-in-the-Middle (MitM) attacks.
- **Auth PINs**: Supports optional pre-shared PINs for immediate peer authentication.
