# Droid

A peer-to-peer file-sharing app built with Flutter — **Android, Windows,
macOS, Linux, iOS**. Devices on the same WiFi discover each other
automatically and transfer files directly — no internet, no server, no
cloud. (Xender/SHAREit-style, but local-only.)

## Features

- **Auto-discovery** — mDNS finds nearby devices; manual IP entry as fallback.
- **Fast direct transfer** — TCP + TLS, streamed in chunks (flat memory),
  SHA-256 integrity verification on every file, batch & folder send.
- **Pause / resume** — interrupted or paused transfers continue from the
  byte offset the receiver already has.
- **Share via link** — no app on the other device? Serve the files over
  HTTP and download them in any browser on the same WiFi.
- **Clipboard sync + history** — push text between devices; every received
  clip is kept in a log.
- **Trusted devices** — auto-accept known peers, with their TLS certificate
  pinned on first contact (TOFU).
- **Background-friendly on Android** — foreground service with live
  transfer progress; share into the app from any other app.

## Running

```bash
flutter pub get
flutter run           # pick a device: Android, Windows, macOS, or Linux
```

Two devices must be on the **same WiFi network**. On Windows, allow the app
through the firewall when prompted (Settings has a helper).

### Release builds

CI (`.github/workflows/build.yml`) builds artifacts for all five platforms
on push/tag. Locally: `flutter build apk` / `windows` / `macos` / `linux` /
`ios` (Apple targets require a Mac with Xcode).

## Docs

[`ARCHITECTURE.md`](ARCHITECTURE.md) — protocol and system design ·
[`PROJECT_STRUCTURE.md`](PROJECT_STRUCTURE.md) — layout and persistence ·
[`REVIEW.md`](REVIEW.md) — punch-list history.
