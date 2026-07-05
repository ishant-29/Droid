# Droid — Architecture

Peer-to-peer LAN file sharing. Two devices on the same WiFi discover each
other via mDNS and transfer files over direct TCP sockets secured with TLS.
No internet, server, or cloud. (Product name: **Droid**; the Dart package is
`droid` and some wire/data identifiers still say `localshare`/`DROID` — kept
for compatibility.)

## Layering

Feature-first Clean Architecture, one vertical slice per feature
(`discovery`, `transfer`, `history`, `settings`, `home`), each split into
`domain` (entities + abstract services/repositories), `data`
(implementations), and `presentation` (Riverpod notifiers + screens).

Dependency direction: `presentation → domain ← data`. Presentation only sees
domain abstractions; data implements them against sockets, mDNS, and JSON
files. State is hand-written Riverpod (no codegen); navigation is go_router.

## Discovery (`features/discovery/`)

`MDnsDiscoveryService` over the service type **`_localshare._tcp.local`**:

- **Browse** with `multicast_dns`'s `MDnsClient`, resolving PTR → SRV/TXT/A
  into `Device` entities (name, ip, port, platform, deviceId).
- **Advertise** with a hand-rolled DNS responder on a `RawDatagramSocket`
  bound to 224.0.0.251:5353 — `multicast_dns` can only browse. Re-announces
  periodically; handles the no-routable-address case by binding the sender
  socket when an address appears late.
- **Fallbacks** when a router blocks multicast: manual IP entry, and the
  "share via link" HTTP server for app-less receivers.

Android needs a multicast lock (`core/utils/multicast_lock.dart`); scanning
pauses while the app is backgrounded on mobile (advertising keeps running).

## Transfer (`features/transfer/data/services/tcp_transfer_service.dart`)

Every device runs a listener from launch (the "always-on receiver",
`receiver_provider.dart`) and dials peers as a client.

**Wire protocol** — newline-delimited JSON control messages, raw bytes for
file bodies:

- `connect` → `accepted` / `rejected` handshake. Carries device name/id,
  optional shared PIN (authoritative when set), and `resume:true` capability.
- `file_transfer` header (`filename`, `filesize`, `sha256`, `relativePath`,
  batch fields) followed by exactly `filesize` raw bytes. Bytes past the
  boundary are buffered as the start of the next message.
- `file_ready {offset}` — receiver tells the sender where to resume from.
- `file_result {ok}` — receiver's integrity verdict, surfaced on the sender.
- `ping`/`pong` keepalive (3 missed pongs ≈ 45 s tolerance), `clipboard`
  frames for clipboard sync.

**Integrity & resume** — the sender hashes each file (SHA-256) into the
header; the receiver hashes the incoming stream, deletes on mismatch, and
answers with `file_result`. With resume negotiated, partials live as
`<name>.<sha16>.part`; an unexpected disconnect keeps the partial, a user
cancel deletes it. Pause (sender-side) tears the connection down on purpose
and resumes via reconnect + `file_ready` offset.

**TLS** — `core/utils/tls_certificate.dart` generates a per-device
self-signed cert (pure Dart via `basic_utils`, `openssl` fallback; plain-TCP
fallback if both fail — never a baked-in key). Servers bind
`SecureServerSocket` when a cert exists; clients always try TLS first and
fall back to plain TCP. Trusted devices get their certificate fingerprint
pinned on first TLS contact (TOFU); a pinned device presenting a different
cert is rejected.

**Share via link** — `link_share_server.dart` serves picked files over plain
HTTP (port 8090) so browsers without the app can download them.

## State & persistence

One notifier per feature: `DiscoveryNotifier`, `TransferNotifier` (live
speed/ETA, notification mirroring, pause/retry), `HistoryNotifier` (capped at
500 records), `SettingsNotifier`, plus `ReceiverNotifier` (server + advertise
lifecycle), `ClipboardSyncController`, and `LinkShareNotifier`.

Persistence is plain JSON files in the app documents directory:
`droid_settings.json` and `droid_history.json` (no database, no
SharedPreferences). History auto-saves via a completion callback in
`transfer_provider.dart`.

## Routes (`core/router/app_router.dart`)

`/` home · `/devices` · `/transfer` · `/connection/:id` · `/history` ·
`/settings` · `/clips` (received clipboard log) · `/link` (share via link).
All pages share a fade-through transition; a static `rootNavigatorKey` lets
the incoming-connection dialog appear above any route.

## Platform glue

- **Windows:** inbound firewall rules (TCP 8080/8090, UDP 5353) via
  `core/utils/firewall_helper.dart`.
- **Android:** multicast lock, foreground service with live transfer
  progress (`TransferForegroundService`), share-sheet intake via
  `receive_sharing_intent` (activity is `singleTask` so shares land in the
  running instance).
- **iOS/macOS:** `NSLocalNetworkUsageDescription` + `NSBonjourServices`
  declared; the macOS sandbox has network server/client + user-file
  entitlements.
- **Linux:** no special glue.
