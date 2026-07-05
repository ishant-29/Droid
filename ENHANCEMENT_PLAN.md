# LocalShare — Enhancement Plan

> Adding **Proximity transfer** (no shared network — like SHAREit/Xender) and **Remote transfer** (secure send over the internet), merged into one seamless app, plus a UX overhaul and a broader backlog.
>
> Status of this doc: planning / design. Nothing here is built yet. It is grounded in the current code (June 2026) and meant to sit alongside `ARCHITECTURE.md` and `REVIEW.md`.

---

## 1. Executive summary

Today LocalShare does one thing well: two devices **on the same WiFi** discover each other (mDNS) and stream files over a direct **TCP/TLS** socket, with SHA-256 integrity, resume/retry, multi-file/folder send, and an optional PIN. The protocol engine is solid; the limitation is purely about **reach** — both devices must already share a network.

This plan removes that limit by adding two new ways for devices to connect, **without rewriting the transfer engine**:

1. **Proximity Mode** — when there's *no shared network*, one device spins up a Wi-Fi Direct group / hotspot and the other joins it. The two are now on the same link, so the existing discovery + transfer stack runs unchanged. This is exactly how SHAREit/Xender work, but you keep TLS + integrity + resume.
2. **Remote Mode** — when the devices are *far apart*, they pair with a short human code and transfer end-to-end-encrypted bytes through a relay over the internet (Magic-Wormhole / WebRTC model). The relay never sees plaintext, which is what makes it safe for critical files.

The unifying idea is **one protocol, three transports**. The current code already hides the transport behind interfaces (`DiscoveryService`, `TransferService`) and a plain `Socket`. We introduce a small `Link` abstraction (a duplex byte channel) and a `ConnectionManager` that automatically picks LAN → Proximity → Remote and falls back silently. The user never chooses a "mode" — they tap **Send**, and it connects.

The remaining theme is **UX**: collapse discovery + pairing + PIN + transport choice into a single gesture (a QR scan), so the experience has no obstacles regardless of distance.

---

## 2. Where the project stands today

### 2.1 What's already solid (don't rebuild it)

| Area | Reality in code |
| --- | --- |
| Discovery | `MDnsDiscoveryService` browses **and** advertises over `_droid._tcp.local` (hand-rolled DNS responder on `RawDatagramSocket`), with manual-IP fallback. |
| Transfer | `TcpTransferService` — newline-delimited JSON handshake (`connect`→`accepted`/`rejected`) then raw streamed bytes; 64 KB chunks; send-side backpressure via `socket.addStream`. |
| Security | Self-signed TLS (`SecureSocket`), optional shared **PIN**, **SHA-256** integrity check per file, filename sanitization. |
| Reliability | **Resume/retry** of interrupted transfers (`.part` files + `file_ready{offset}` handshake, capability-negotiated with `resume:true`), keepalive ping/pong. |
| Scope | Multi-file **and** folder send (preserves subtree via `relativePath`). |
| State/persistence | Riverpod notifiers per feature; JSON files for settings + history; trusted-device auto-accept; clipboard-sync scaffolding. |
| Platform glue | Windows firewall helper, Android multicast lock + foreground service, `desktop_drop`, `receive_sharing_intent`, local notifications. |

The protocol is already **byte-stream oriented and capability-negotiated** — which is precisely why new transports drop in cleanly.

### 2.2 What's still open (from `REVIEW.md`)

- mDNS discovery reliability on real two-device WiFi (responder mute when no routable address — hardened but unconfirmed).
- Resume across app restart / true mid-stream drop (tested via seeded partial only).
- A few `flush()` calls not awaited (ping/pong, accept/reject writes).
- Sandbox couldn't run `flutter analyze` / `test` / `run` — needs a local pass.

These are **Phase 0** below — worth closing before layering new transports on top.

### 2.3 The architectural opportunity

The single most important fact for this plan: **the transfer engine talks to a `Socket`, and that is the only thing tying it to "same network."** Look at `_connectOutbound()` — it does `Socket.connect(peerIp, peerPort)` (or `SecureSocket`), wraps it in `_PeerConnection`, and everything after that (`_onData`, `_processBuffer`, file framing, resume, hashing) is pure byte-stream logic that does not care *how* the bytes arrive.

So if we replace "concrete `Socket`" with "anything that gives us a duplex byte stream," we can reach the same peer over a hotspot link or an encrypted internet relay **using the identical protocol**. That refactor is the backbone of this plan.

---

## 3. The big idea: one protocol, three transports

```mermaid
flowchart TD
    UI["Send / Receive UI"] --> CM["ConnectionManager<br/>(picks best path, auto-fallback)"]
    CM --> L1["LanTransport<br/>direct TCP/TLS socket<br/>(EXISTS today)"]
    CM --> L2["ProximityTransport<br/>Wi-Fi Direct / hotspot group,<br/>then same TCP/TLS"]
    CM --> L3["RemoteTransport<br/>code pairing + E2E relay<br/>over the internet"]
    L1 --> P["Transfer protocol engine<br/>(JSON handshake + raw bytes,<br/>resume, SHA-256) — UNCHANGED"]
    L2 --> P
    L3 --> P
    P --> FS["Files on disk"]
```

Every transport's job is the same: **produce a `Link`** — a bidirectional channel of bytes. The protocol engine consumes a `Link` and is oblivious to whether the underlying carrier is a LAN socket, a Wi-Fi Direct socket, or an encrypted relay tunnel. We build the engine once, reuse it three times.

---

## 4. Feature A — Proximity Mode (no shared network)

### 4.1 What the user experiences

Two phones in an elevator with no WiFi. User A taps **Send**, picks files, and a QR appears. User B taps **Receive** and scans it. Behind the scenes A creates a Wi-Fi Direct group (its own private hotspot), the QR carried the SSID + password + a session key, B joins automatically, and the transfer rips across at Wi-Fi speed. No settings, no "turn on hotspot," no internet. Same TLS + integrity + resume as on a home network.

### 4.2 How it works technically

A Wi-Fi Direct "group owner" **is** a soft access point. Once the group forms:

- The group owner has a fixed IP (on Android, typically `192.168.49.1`), so we can even **skip mDNS** and dial the owner directly — faster and more reliable than multicast.
- Both devices are on the same L2 link → the existing `TcpTransferService` works **verbatim**. Proximity Mode is "form the link, then hand off to today's code."

```mermaid
sequenceDiagram
    participant A as Device A (sender)
    participant B as Device B (receiver)
    A->>A: Create Wi-Fi Direct group (soft-AP)
    A->>A: Show QR { ssid, psk, ip, port, sessionKey }
    B->>A: Scan QR
    B->>A: Join Wi-Fi Direct group (OS-level)
    Note over A,B: Now on the same link
    B->>A: TCP/TLS connect to 192.168.49.1:port
    A-->>B: existing handshake + file stream (unchanged)
```

### 4.3 Packages & the platform reality (be honest about this)

| Platform | Path | Maturity |
| --- | --- | --- |
| **Android** | `flutter_p2p_connection` (Wi-Fi Direct group + BLE discovery + file transfer) or `wifi_direct_plugin`. Host creates group, clients join. | Mature, actively used for exactly this. |
| **Android ↔ Windows** | Phone hosts the Wi-Fi Direct group / hotspot; **Windows joins as an ordinary Wi-Fi client** (we just need to connect to an SSID). | Reliable; the easy win. |
| **Windows hosting** | Windows *can* be the hotspot via WinRT `NetworkOperatorTetheringManager` (Mobile Hotspot) or Wi-Fi Direct `WiFiDirectLegacySettings`, but **no Flutter plugin exists** — needs a small platform channel (C++/WinRT). Mobile Hotspot and legacy Wi-Fi Direct GO can't run at once. | Custom work; defer. |
| **iOS** (future) | MultipeerConnectivity (Apple's equivalent); `wifi_direct_plugin` claims iOS support. | Only if iOS is on the roadmap. |

**Pragmatic recommendation:** ship Proximity Mode as **"the phone is always the hotspot host."** Phone-hosts covers phone↔phone and phone↔PC (PC just joins a Wi-Fi network — trivial, and can be guided by the QR even without WinRT). Windows-as-host is a later enhancement behind a WinRT platform channel. This gets 90% of the value without the hard part.

### 4.4 Integration points in current code

- **New:** `lib/features/transport/proximity/` — `ProximityLinkProvider` wrapping the Wi-Fi Direct plugin (create group, advertise creds, join group).
- **Reuse:** once joined, call into the existing `TcpTransferService` with the group-owner IP. Optionally bypass `MDnsDiscoveryService` and pass the known `192.168.49.1`.
- **Settings/entity:** extend `Device` with an optional `transport` tag (`lan` / `proximity` / `remote`) so the UI can badge how a peer is reachable.

---

## 5. Feature B — Remote Mode (secure internet transfer)

### 5.1 What the user experiences

User A needs to send a sensitive contract to User B in another city. A taps **Send → Send remotely**, picks the file, and gets a short code like `7-canyon-turtle` (or a QR/link). A texts/says the code to B. B opens the app, taps **Receive remotely**, enters the code, and the file transfers — end-to-end encrypted, with the same progress/resume UX. Neither the relay operator nor anyone on the wire can read it.

### 5.2 Security model (this is the point of the feature)

For *critical* files the threat model changes: the path now crosses the public internet and an untrusted relay. The design borrows directly from **Magic-Wormhole**:

- **Short code → strong key via PAKE (SPAKE2).** A weak, human-friendly code plus a round of interaction yields a strong shared session key. A passive eavesdropper learns nothing; an active attacker gets exactly **one** online guess at the code, then the channel dies.
- **End-to-end encryption.** All file bytes are encrypted under the PAKE-derived key. The rendezvous (signaling) server and the transit relay **only ever see ciphertext** — they cannot decrypt, so you don't have to trust the server operator.
- **Direct-first, relay-fallback.** Try a direct P2P path (NAT hole-punching); if that fails (common behind NAT), forward E2E-encrypted bytes through a transit relay.
- **Keep what you already have on top:** SHA-256 integrity still verifies the file end-to-end; trusted-device IDs and the existing PIN concept can gate auto-accept.

### 5.3 Two implementation options

| | **Option B1 — WebRTC data channel** (`flutter_webrtc`) | **Option B2 — Wormhole-style relay** (custom) |
| --- | --- | --- |
| NAT traversal | Built-in ICE/STUN/TURN | DIY hole-punch + transit relay |
| Encryption | DTLS-SRTP (transport E2E) | Your own E2E (NaCl/`cryptography`) over the PAKE key |
| Servers you run | Signaling (WebSocket) + STUN/TURN | Rendezvous/mailbox + transit relay |
| Reuses your byte protocol? | Yes — data channel is a duplex byte stream | Yes — relay socket is a duplex byte stream |
| Effort | Medium (mature plugin, ICE handles edge cases) | Higher (more crypto/relay to own), but maximal control |
| Best when | You want robustness fast | You want minimal-trust, code-based UX exactly like wormhole |

**Recommendation:** start with **B1 (WebRTC)** for time-to-value — `flutter_webrtc` is mature, ICE solves the ugly NAT cases, and DTLS gives transport encryption out of the box. Layer the **wormhole-style short-code pairing (SPAKE2)** on top of WebRTC's signaling so the *user experience* is "type a code," while ICE/TURN does the plumbing. This is the best of both: wormhole UX + WebRTC robustness. Add your own message-layer E2E if you want zero trust in TURN.

### 5.4 The one new piece of infrastructure

Remote Mode is the only feature that needs a server. Keep it tiny and stateless:

- **Signaling/rendezvous** — a small WebSocket service that matches two clients by code and relays SDP offers/answers + ICE candidates (a few KB, no file data).
- **TURN relay** — `coturn` (standard, self-hostable) for when direct P2P fails.
- Both are off-the-shelf and cheap; the file bytes are E2E-encrypted so the server is a dumb pipe. Document a one-command Docker compose so users can self-host their own relay (great for the "critical/private" positioning).

```mermaid
sequenceDiagram
    participant A as Sender
    participant S as Signaling + TURN
    participant B as Receiver
    A->>S: register code "7-canyon-turtle"
    B->>S: claim code "7-canyon-turtle"
    Note over A,B: SPAKE2 over signaling → shared key
    A->>S: SDP offer + ICE
    B->>S: SDP answer + ICE
    A-->>B: direct P2P if possible...
    A->>S: ...else E2E-encrypted bytes via TURN
    S->>B: forwards ciphertext (cannot read it)
```

### 5.5 Integration points

- **New:** `lib/features/transport/remote/` — `RemoteLinkProvider` (signaling client, SPAKE2, WebRTC peer connection) that exposes a `Link` over the data channel.
- **Reuse:** the same `TcpTransferService` protocol logic runs over that `Link` (after the refactor in §6).
- **New tiny repo/folder:** `server/` — signaling service + coturn config + Docker compose.

---

## 6. Merging the three: the Connection Manager

### 6.1 The `Link` abstraction (the key refactor)

Extract the protocol from the socket. Introduce a duplex byte channel and make `TcpTransferService` consume it instead of a raw `Socket`:

```dart
/// A bidirectional byte channel — the only thing the protocol engine needs.
abstract class Link {
  Stream<List<int>> get incoming;   // bytes from peer
  void add(List<int> data);         // bytes to peer
  Future<void> flush();
  Future<void> close();
  String get peerId;
  TransportKind get kind;           // lan | proximity | remote
}

/// Each transport knows how to *establish* a Link to a target.
abstract class LinkProvider {
  TransportKind get kind;
  Future<bool> isAvailableFor(PeerTarget target);  // can I reach them this way?
  Future<Link> connect(PeerTarget target);
}
```

`LanLinkProvider` wraps today's `Socket`/`SecureSocket` (near-zero change — `_PeerConnection.socket` becomes a `Link`). `ProximityLinkProvider` forms the group then returns a LAN-style `Link`. `RemoteLinkProvider` returns a `Link` over a WebRTC data channel. **`_PeerConnection` holds a `Link`, not a `Socket`** — that one-line conceptual change is what unlocks everything.

### 6.2 Auto-fallback logic (no "mode picker")

```mermaid
flowchart TD
    Start["User taps Send / scans QR"] --> Q1{"Same LAN? peer seen via<br/>mDNS or QR has reachable ip+port"}
    Q1 -- yes --> LAN["LanTransport (fastest)"]
    Q1 -- no --> Q2{"Nearby? QR scanned in<br/>person / BLE sees peer"}
    Q2 -- yes --> PROX["ProximityTransport<br/>(form hotspot group)"]
    Q2 -- no --> Q3{"Have a remote code?"}
    Q3 -- yes --> REM["RemoteTransport<br/>(code + relay)"]
    Q3 -- no --> Hint["Show code entry / QR"]
    LAN --> Done["Transfer (one protocol)"]
    PROX --> Done
    REM --> Done
    LAN -. on failure .-> PROX
    PROX -. on failure .-> REM
```

`ConnectionManager.connect(target)` asks each provider `isAvailableFor()` in priority order (LAN → Proximity → Remote), tries the best, and **silently falls back** on failure. The UI shows one "Connecting…" state and, once connected, a small badge of which path won (e.g. "Direct", "Hotspot", "Internet").

### 6.3 Why this is safe to do incrementally

The refactor is behind interfaces, so it lands in steps without breaking the working app: (1) introduce `Link` and make the *existing* socket implement it (no behavior change, all current tests still pass); (2) add `ProximityLinkProvider`; (3) add `RemoteLinkProvider`; (4) add `ConnectionManager` + fallback. Each step is independently testable, and the loopback resume test in `test/unit/resume_transfer_test.dart` becomes the template for testing each new transport.

---

## 7. UX overhaul — "super smooth, no obstacles"

The features above only feel magical if the user never has to think about *how* the connection is made. Three principles:

### 7.1 One verb, not three modes

Don't ship "LAN tab / Hotspot tab / Internet tab." Ship **Send** and **Receive**. The `ConnectionManager` decides the transport; the user decides *what* and *to whom*. Distance becomes invisible. The only branch a user ever sees is "same place" vs "far away," and even that is implied by whether they scan a QR (in person) or exchange a code (remote).

### 7.2 QR code as the universal pairing primitive

A single QR collapses discovery + address + PIN + transport choice into one scan. The QR payload is just a small JSON the scanner knows how to act on:

- **LAN:** `{ ip, port, key }` → connect directly.
- **Proximity:** `{ ssid, psk, ip, port, key }` → join group, then connect.
- **Remote:** `{ code }` (or a deep link) → enter the relay flow.

Receiver shows the QR; sender scans; the right transport fires automatically. No typing IPs, no PIN dialogs, no "is it discoverable?" The existing `radar_pulse` discovery stays as the zero-touch path for same-network peers; QR is the universal fallback that also works across rooms and cities.

### 7.3 Specific UX upgrades

- **Single "Connecting…" state** with a post-connect badge ("Direct · 240 MB/s", "Hotspot", "Internet · encrypted").
- **Drag-and-drop** (already have `desktop_drop`) and **share-sheet** (`receive_sharing_intent`) flow straight into Send — no extra screen.
- **Transfer queue** — multiple sends pipeline visibly; each item shows speed/ETA/resume (engine already supports it; surface it).
- **Resumable by default, visible** — a dropped transfer shows a calm "Paused — will resume" with one-tap retry (logic already exists via `retryTransfer`).
- **Thumbnails/previews** for images, videos, docs in the picker and history.
- **Frictionless first run** — onboarding that requests the *right* permissions at the *right* moment (location/nearby-devices for Wi-Fi Direct on Android, firewall on Windows) with plain-language reasons.
- **Accessibility & i18n** — large-text support (there's already a `fontSize` setting), screen-reader labels, and externalized strings.

---

## 8. What more you can do (broader backlog)

Beyond the two headline features, grouped by theme. None of these block the transports; they're the menu for "what's next."

**Close out current open work (do first):**

- Confirm mDNS discovery on two real devices; fix the "PC can't see phone" case for good.
- Verify resume across app restart and a real mid-stream network drop.
- Await the fire-and-forget `flush()` calls (ping/pong, accept/reject).
- Run `flutter analyze` / `flutter test` / device runs locally (sandbox couldn't).

**Transfer power-ups:**

- **1→many (group send)** — broadcast one file to several receivers at once.
- **Folder sync / mirror** — "keep these two folders in sync," delta-only.
- **Small-file batching** — tar-stream many tiny files so per-file handshake overhead disappears (huge for photo dumps).
- **Optional compression** for compressible payloads; **hashing on an isolate** so the UI never stutters on big files.
- **Text / link / clipboard snippets** as first-class sends (clipboard sync is already scaffolded).

**Reach & platform:**

- **Browser receiver** (Snapdrop-style) — a peer with no app installed receives via a web page on the LAN.
- **iOS + macOS + Linux** — folders already exist in the repo; the engine is portable Dart.
- **Windows-as-hotspot-host** via the WinRT platform channel (the deferred half of Proximity Mode).

**Trust & security:**

- **Trust-on-first-use device identities** — per-device keypairs so "trusted devices" is cryptographic, not just an ID list.
- **Per-transfer E2E even on LAN** (defense in depth beyond TLS).
- **Pin/verify the relay** and ship the self-host Docker compose for privacy-sensitive users.

**Delight & retention:**

- **History search/filter, re-send from history, export.**
- **Themes** (the `ls_canvas` / `glass_card` system is a nice base), and a polished empty/edge-state pass.
- **Diagnostics** — a "why can't I see my device?" troubleshooter (network, firewall, multicast, permissions) that turns the #1 support issue into a self-serve fix.

---

## 9. Phased roadmap

| Phase | Theme | Key deliverables | Outcome |
| --- | --- | --- | --- |
| **0** | Harden current build | Close `REVIEW.md` open items; local `analyze`/`test`/device runs; await `flush()` | Trusted, verified base to build on |
| **1** | `Link` refactor | Introduce `Link`/`LinkProvider`; wrap existing socket as `LanLinkProvider`; all current tests green | Transport-pluggable engine, zero behavior change |
| **2** | Proximity Mode | `ProximityLinkProvider` (Android Wi-Fi Direct, phone-hosts); QR pairing; skip-mDNS direct dial | Works with **no shared network** |
| **3** | Remote Mode | `RemoteLinkProvider` (WebRTC + SPAKE2 code); signaling + TURN; self-host compose | Secure send **over the internet** |
| **4** | Merge + UX | `ConnectionManager` auto-fallback; unified Send/Receive; queue, badges, previews | "It just connects," any distance |
| **5** | Polish & reach | Group send, batching, browser receiver, iOS/macOS, diagnostics, themes | Breadth + delight |

Phases 1→4 are the spine; each is shippable on its own. Phase 5 is the ongoing backlog from §8.

---

## 10. Risks & mitigations

| Risk | Mitigation |
| --- | --- |
| **Windows can't host Wi-Fi Direct via Flutter** (no plugin) | Ship "phone-hosts" first (covers phone↔PC); add WinRT platform channel later. |
| **Android Wi-Fi Direct needs location/nearby permissions** and varies by OEM | Just-in-time permission prompts with clear reasons; fall back to manual hotspot + QR if the API misbehaves. |
| **Relay/TURN is infrastructure to run and pay for** | E2E encryption makes it a dumb pipe; keep it stateless; ship self-host Docker; direct-P2P-first minimizes relay traffic. |
| **NAT traversal sometimes fails** | TURN relay as guaranteed fallback (the whole point of Option B1). |
| **`Link` refactor could regress the working engine** | Land it as a no-op wrap of the existing socket first; the loopback resume test guards behavior. |
| **Security of remote transfers for critical files** | PAKE short-code (one online guess), E2E so relay can't read, SHA-256 end-to-end, optional self-hosted relay. |
| **Scope creep across 5 phases** | Phases are independently shippable; ship Phase 2 alone if remote isn't needed yet. |

---

## 11. Appendix

### 11.1 Likely new dependencies

- `flutter_p2p_connection` *or* `wifi_direct_plugin` (Proximity, Android)
- `flutter_webrtc` (Remote transport)
- a SPAKE2 / PAKE implementation (short-code pairing) + `cryptography` for message-layer E2E
- `qr_flutter` (render) + `mobile_scanner` (scan) for QR pairing
- Server side: a small Dart/Node WebSocket signaling service + `coturn`

### 11.2 New code layout (additive — nothing moved)

```text
lib/features/transport/            # new shared transport layer
├── domain/        link.dart, link_provider.dart, transport_kind.dart, connection_manager.dart
├── lan/           lan_link_provider.dart        # wraps today's Socket/SecureSocket
├── proximity/     proximity_link_provider.dart  # Wi-Fi Direct / hotspot group
└── remote/        remote_link_provider.dart      # WebRTC + SPAKE2 over signaling
lib/features/pairing/              # QR generate/scan + code entry
server/                            # signaling service + coturn + docker-compose
```

### 11.3 Protocol additions (all backward-compatible)

- Handshake gains optional capability flags (mirroring the existing `resume:true` pattern): `transport`, `e2e`, `pake`.
- A peer that doesn't understand a flag ignores it and the current behavior runs — same compatibility contract resume already uses.

### 11.4 Source notes

This plan trusts the **code** over the older docs where they disagree (e.g. the mDNS service type is `_droid._tcp.local` in `mdns_discovery_service.dart`, not the `_http._tcp.local` in `ARCHITECTURE.md`; History/Settings use JSON files, not Isar/SharedPreferences as `PROJECT_STRUCTURE.md` claims). See `CLAUDE.md` for the authoritative summary.

External references that informed the transport design are listed with the chat response that produced this document.

