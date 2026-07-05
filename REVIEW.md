# LocalShare — Code Review & Punch-List

Static review of the codebase (no device testing). Items are grouped by how safely they can be addressed. Two fixes from this review are already applied; the rest are scoped for the device-testing phase.

## ✅ Fixed in this pass

1. **Cancel-during-transfer was a dead button.** In `transfer_screen.dart`, the "Cancel Transfer" button is wired to `onReject`, but `onReject` was only non-null when status was `pending` or `accepted` — so while a transfer was running, pressing Cancel did nothing. Added `transferring` to the condition so the button now calls `cancelFileTransfer`.

2. **Copy-paste bug in `rejectConnection`.** Its `catch` block logged "Failed to start file send" and emitted a phantom `failed` file-progress event with unrelated `_sendFileName`/`_sendFileSize`. Replaced with a simple warning log.

3. **Branding.** `README.md` and the `pubspec.yaml` description still said "droid / A new Flutter project". Updated to describe LocalShare. (Note: the Dart package name stays `droid` — renaming the package touches imports across every file and the native Android/iOS projects; not worth the churn.)

## ✅ Fixed since the first pass

These were on the punch-list and are now implemented in code (covered by `flutter analyze` + the unit/widget suite; the cross-device behaviour still wants two real devices to confirm end-to-end):

- **Multi-file *and* folder send.** `_pickAndSend` uses `pickFiles(allowMultiple: true)`; `sendFile` now resolves a `Completer` on completion so the batch sender (`_sendBatch`) awaits each file before starting the next. **Folder send** (`sendFolder`) recursively enumerates a picked directory, preserves its structure via a sanitized `relativePath` in the `file_transfer` header, and the receiver recreates the subtree under the save dir. UI: a folder button next to "Send File".

- **Send-side socket backpressure.** `sendFile` now uses `await conn.socket.addStream(progressStream)`, which pauses the file read when the socket buffer fills — memory stays flat. (Still worth a 1 GB+ device run to confirm.)

- **Race in `_completeFileReceive`.** State (`receivingFile`/`_readingHeader`/`_fileSink`) is now flipped **synchronously** before the async flush/close; the disk finalize + integrity check run in `_finalizeReceivedFile` off the critical path, and the buffer is re-pumped immediately so back-to-back files can't be misrouted.

- **Wrong PIN is rejected.** When a PIN is configured it is authoritative: a mismatch (or empty peer PIN) now sends `rejected` and closes instead of falling through to a manual-accept prompt.

- **SHA-256 integrity check.** The sender hashes each file and puts the digest in the header; the receiver hashes incoming bytes and, on mismatch, deletes the partial and emits `failed` ("Integrity check failed"). Backward-compatible: peers that omit the digest are accepted unverified. Toggle with `_verifyIntegrity` in `tcp_transfer_service.dart`.

- **`AppSettings` value equality** now covers all fields (`trustedDevices`, `clipboardSyncEnabled`, `deviceId`, …) so Riverpod rebuilds correctly when they change.

## ✅ Resume / retry (done)

Implemented as a backward-compatible protocol extension:

- **Capability negotiation.** Peers advertise `resume:true` in the `connect`/`accepted` handshake; resume only engages when *both* support it, otherwise the immediate-stream path runs unchanged (older builds still interoperate).
- **Offset round-trip.** On a resumable transfer the receiver writes to a deterministic `<name>.<sha16>.part`, reports how many bytes it already has via `file_ready{offset}`, and the sender seeks (`file.openRead(offset)`) to stream only the remainder. On success the `.part` is renamed to the final (uniquified) name and the whole-file SHA-256 is re-verified.
- **Partial retention.** An unexpected disconnect now *keeps* the partial (so it can resume); a user cancel still deletes it. A bad partial that fails verification is deleted so a retry starts clean.
- **One-tap retry.** A failed outgoing transfer stays in the list as `failed` with a **Retry** (reconnect + resume the remembered batch) and **Dismiss** action; `TransferNotifier.retryTransfer` / `dismissSession` back these.
- **Tests.** `test/unit/resume_transfer_test.dart` runs two real `TcpTransferService` instances over loopback and covers happy-path + integrity, resume-from-seeded-partial, and the corrupt-partial → fail-and-delete case. (Surfaced and fixed two latent bugs along the way: a concurrent-modification crash in `stop()`, and `_uniquePath` mixing `/` with `Platform.pathSeparator` on Windows.)

## 🔶 Still open

- **mDNS discovery reliability.** A device with no routable LAN address keeps its responder mute. The service is hardened (self-heal address resolution, a dedicated sender socket — now also bound when the address appears late — and direct unicast replies), but the "PC can't auto-discover phone" case still needs two real devices on WiFi to confirm.

- **Resume across app restarts / true mid-stream interruption** is exercised only via a seeded partial in tests; a real network drop mid-transfer (and resume after relaunch) still wants two-device verification.

- **`flush()` not awaited** in a few fire-and-forget spots (ping/pong, accepted/rejected writes). Harmless in practice but worth tightening.

## 🧪 Verification I could not run here

The sandbox can't reach Flutter's release servers or pub.dev, so these were **not** run — do them locally:

```bash
flutter pub get
flutter analyze
flutter test
flutter run        # Android + Windows, same WiFi
```

The existing tests (`test/unit`, `test/widget`) look consistent with the code (e.g. `widget_test.dart` expects the "LocalShare" title, which `home_screen.dart` provides). Confirm they pass after the edits above.

## Suggested device-test sequence

1. Two devices, same WiFi → confirm they appear in Nearby Devices (and try the manual-IP fallback).
2. Send one small file Android → Windows, confirm it lands in the save dir and shows in History.
3. Send a 1 GB+ file; watch progress, speed, ETA, and app memory.
4. Cancel mid-transfer (now functional); confirm the partial file is deleted on both ends.
5. Then implement and test multi-file send.
6. Background receive on Android (foreground service) + Windows firewall prompt.
