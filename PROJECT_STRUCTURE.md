# Project Structure

Feature-first layout; each feature is a vertical slice with
`domain / data / presentation`. See `ARCHITECTURE.md` for how the pieces
talk to each other.

```
lib/
├── main.dart                 # ProviderContainer bootstrap; starts receiver + scan
├── app.dart                  # root widget, share-intent intake, incoming dialog
├── core/
│   ├── constants/            # AppConstants (name, ports, protocol id)
│   ├── router/               # go_router routes + shared page transition
│   ├── theme/                # AppPalette (ThemeExtension), themes, aurora canvas
│   ├── widgets/              # GlassCard, ProgressBar, StatusBadge, FileThumbnail,
│   │                         # RadarPulse, LsScaffold, DroidLogo
│   └── utils/                # motion (Entrance/reduce-motion), tls_certificate,
│                             # firewall_helper, multicast_lock, foreground_service,
│                             # format, logger, share_actions
└── features/
    ├── discovery/            # mDNS browse + hand-rolled advertise responder
    ├── transfer/             # TCP/TLS engine, link-share HTTP server,
    │                         # transfer/receiver/clipboard/link providers,
    │                         # transfer + connection detail + clips + link screens
    ├── history/              # JSON-backed transfer log (capped at 500)
    ├── settings/             # JSON-backed settings incl. trusted devices + cert pins
    └── home/                 # dashboard + receive sheet
```

## Persistence

Plain JSON files in the app documents directory — no database:

| File                  | Contents                                             |
| --------------------- | ---------------------------------------------------- |
| `droid_settings.json` | device name/id, save dir, PIN, trusted devices, cert pins, clipboard + theme prefs |
| `droid_history.json`  | transfer records (newest first, max 500)             |
| `droid_cert.pem/_key` | this device's TLS certificate + private key          |

Received files land in the configured save directory (default: a `DROID`
folder under Downloads/external storage).

## Tests

```
test/
├── unit/      # protocol (resume, batch, folder send), repositories, settings
├── widget/    # screens, incoming-request dialog, trusted devices
└── widget_test.dart
```

`flutter test` runs everything; two `TcpTransferService` instances talk over
loopback in the protocol tests — no mocks of the wire.

## Platforms

`android/ windows/ ios/ macos/ linux/` are all scaffolded. CI
(`.github/workflows/build.yml`) builds and uploads artifacts for all five;
locally you can only build the platforms your OS supports.
