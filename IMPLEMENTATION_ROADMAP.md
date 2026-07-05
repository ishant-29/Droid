# Implementation Roadmap

## 1. Development Milestones

### Milestone 1: Network Foundation (Discovery)
- [ ] Setup project with Clean Architecture folder structure.
- [ ] Implement mDNS advertisement logic (Device $\rightarrow$ Network).
- [ ] Implement mDNS scanning logic (Network $\rightarrow$ Device).
- [ ] Build the "Nearby Devices" UI list.
- [ ] **Goal:** Two devices can see each other's names and IPs on the same WiFi.

### Milestone 2: The TCP Engine (Core Transfer)
- [ ] Implement `SocketServer` for receiving and `SocketClient` for sending.
- [ ] Design and implement the Length-Prefix Binary Protocol (Packet headers).
- [ ] Implement single file streaming from disk $\rightarrow$ socket $\rightarrow$ disk.
- [ ] Implement basic error handling (Connection timeout, Socket reset).
- [ ] **Goal:** Send a single 100MB file from Android to Windows.

### Milestone 3: Transfer Orchestration (Production Quality)
- [ ] Implement multi-file transfer logic (Meta packet list).
- [ ] Add real-time progress tracking (bytes transferred / total size).
- [ ] Implement speed calculation (sliding window average) and ETA estimation.
- [ ] Add "Cancel Transfer" functionality (Signaling packet).
- [ ] Implement duplicate filename handling (e.g., `file(1).jpg`).
- [ ] **Goal:** Stable transfer of multiple large files with accurate progress bars.

### Milestone 4: Data Persistence & UX
- [ ] Integrate Isar Database for transfer history.
- [ ] Implement "Transfer History" screen.
- [ ] Build "Settings" screen (Device name, Save paths).
- [ ] Implement responsive layout for Windows (Sidebar) and Android (BottomNav).
- [ ] **Goal:** Complete app flow from discovery to history.

### Milestone 5: Hardening & Platform Optimization
- [ ] Implement Android Foreground Service for background receiving.
- [ ] Handle Windows Firewall exceptions and prompts.
- [ ] Add retry strategies for interrupted transfers.
- [ ] Final performance profiling and memory leak checks.
- [ ] **Goal:** Production-ready, stable binary.

---

## 2. Recommended Implementation Order

1.  **Infrastructure:** `core/` $\rightarrow$ `settings/` $\rightarrow$ `history/` (Basic DB setup).
2.  **Discovery:** `discovery/data` $\rightarrow$ `discovery/domain` $\rightarrow$ `discovery/presentation`.
3.  **Transfer Core:** `transfer/data` (Protocol/Sockets) $\rightarrow$ `transfer/domain` (Use Cases).
4.  **Transfer UI:** `transfer/presentation` (Progress/Speed/Cancellation).
5.  **UX Polishing:** `main.dart` $\rightarrow$ App theme $\rightarrow$ Responsive layouts.

## 3. Key Technical Risks & Mitigations

| Risk | Mitigation |
| :--- | :--- |
| **mDNS failure** | Implement a "Manual IP" input fallback in the Discovery screen. |
| **UI Thread Blocking** | Offload socket reads/writes to Dart Isolates for large files. |
| **Memory Overflow** | Use `dart:io` `Stream` and `openRead()`; never use `readAsBytes()`. |
| **OS Permissions** | Implement a robust permission handler (e.g. `permission_handler` package). |
| **Windows Firewall** | Include a clear guide/dialog on how to allow the app through the firewall. |
