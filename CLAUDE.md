# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Droid — a Flutter peer-to-peer LAN file-sharing app for **Android, Windows, macOS, Linux and iOS** (Xender/SHAREit-style, local-only). Two devices on the same WiFi discover each other via mDNS and transfer files over direct TCP sockets secured with TLS. No internet, server, or cloud.

The Dart package name is `droid` and the product name is "Droid" (branding lives in `AppConstants.appName`). Wire/data identifiers intentionally keep older names for compatibility — the mDNS service type is `_localshare._tcp.local`, the save folder is `DROID`, and the settings/history files are `droid_settings.json`/`droid_history.json`. Don't "fix" these.

## Commands

```bash
flutter pub get          # install deps
flutter run              # pick an Android device or Windows desktop
flutter analyze          # static analysis / lints
flutter test             # all tests
flutter test test/unit/settings_repository_test.dart   # single test file
flutter test --plain-name "substring of test name"     # single test by name
```

Tests live in `test/unit/`, `test/widget/`, and `test/widget_test.dart`. There is no codegen step despite `build_runner`/`riverpod_generator` appearing in `pubspec.yaml` — see Gotchas.

## Architecture

Feature-first Clean Architecture (`domain` / `data` / `presentation`) per feature, **Riverpod** for state, **go_router** for navigation.

```
lib/
├── main.dart        # builds a ProviderContainer, eagerly loads settings + history, runs the app
├── app.dart         # root widget, theme, router wiring
├── core/            # constants, di, router, theme, widgets, utils (TLS, firewall, mdns lock, format, logger)
└── features/        # discovery/ transfer/ history/ settings/ home/  (each: data/ domain/ presentation/)
```

Dependency direction: `presentation → domain (interfaces) → data (implements interfaces) → external (sockets, mDNS, JSON files)`. Presentation depends only on domain abstractions.

### The two systems that matter

**Discovery (`features/discovery/`)** — `MDnsDiscoveryService` does two jobs over `_localshare._tcp.local`:
- *Browse* with `multicast_dns`'s `MDnsClient` to find peers and resolve SRV/TXT/A records into devices.
- *Advertise* with a hand-rolled DNS responder on a `RawDatagramSocket` (224.0.0.251:5353), because `multicast_dns` only browses, it can't announce. Re-announces periodically.
- Manual-IP entry is the fallback when a router blocks multicast.

**Transfer (`features/transfer/data/services/tcp_transfer_service.dart`)** — the protocol engine. Each device runs a `(Secure)ServerSocket` listener and dials peers as a client. Wire protocol is **newline-delimited JSON headers followed by raw bytes**:
- `connect` → `accepted`/`rejected` handshake (optional shared PIN)
- `file_transfer` header (`filename`, `filesize`, `mimeType`), then exactly `filesize` raw bytes
- `ping`/`pong` keepalive
- Receiver reads exactly `filesize` bytes; any TCP overflow past that boundary is buffered and treated as the start of the next message. Files stream in 64KB chunks (`File.openRead()` → socket; socket → `IOSink` → disk) so memory stays flat.

**TLS** — `core/utils/tls_certificate.dart` generates/loads a self-signed cert; `TcpTransferService` binds `SecureServerSocket`/`SecureSocket` when `TlsCertificate.usePlainTcp` is false, otherwise falls back to plain `ServerSocket`/`Socket`. Both ends must agree on plain-vs-TLS.

### State & persistence

Riverpod notifiers, one per feature: `DiscoveryNotifier`, `TransferNotifier` (tracks live speed/ETA/bytes), `HistoryNotifier`, `SettingsNotifier`. Persistence is plain **JSON files in the app documents directory** (`path_provider`): `localshare_settings.json` and `localshare_history.json`. History auto-saves via an `onTransferComplete` callback in `transfer_provider.dart`.

Navigation routes (`core/router/app_router.dart`): `/` home, `/devices`, `/transfer` (takes a `Device` via `state.extra`), `/history`, `/settings`. A static `rootNavigatorKey` lets the incoming-connection dialog pop above any current route.

## Gotchas (where the code and the docs disagree — trust the code)

- **No Riverpod codegen.** Providers are written by hand (`Provider`, notifier classes) — there are no `.g.dart` files and no `@riverpod` annotations. The unused codegen packages (`riverpod_generator`/`build_runner`/`custom_lint`/`riverpod_lint`/`riverpod_annotation`) have been removed from `pubspec.yaml`. Do **not** add them back or run `build_runner` expecting generated providers; follow the existing hand-written pattern.
- `ARCHITECTURE.md`, `PROJECT_STRUCTURE.md`, and `README.md` were rewritten (2026-07) to match the code. If code and docs disagree again, trust the code.

## Known open work (see REVIEW.md)

Most of the original punch-list is now done in code (multi-file/folder send, send-side backpressure via `socket.addStream`, the `_completeFileReceive` race, PIN-mismatch rejection, SHA-256 integrity verification, and **resume/retry of interrupted transfers**). Resume is negotiated in the connect/accepted handshake (`resume:true`); when both peers support it the receiver keeps a `<name>.<sha16>.part` file and replies `file_ready{offset}` so the sender seeks and streams only the remainder, then the `.part` is renamed to the final name and the whole-file hash is re-verified. An unexpected disconnect now **keeps** the partial (a user cancel deletes it); `TransferNotifier.retryTransfer` reconnects and resends. End-to-end behaviour is covered by `test/unit/resume_transfer_test.dart` (two real services over loopback). The **mDNS discovery reliability** issue (responder mute when no routable LAN address) is hardened further (sender socket now binds when the address appears late) but still needs two real devices on WiFi to confirm. Folder send uses `FilePicker.getDirectoryPath`, which returns a real path on desktop but may not on all Android versions.

## Platform notes

- **Windows:** the app must be allowed through the firewall for inbound connections — the Settings screen has a helper (`core/utils/firewall_helper.dart`).
- **Android:** acquiring a multicast lock is required for mDNS to receive (`core/utils/multicast_lock.dart`); background transfers want a foreground service (`core/utils/foreground_service.dart`).