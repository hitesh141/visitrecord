# Field Visits — Offline-First Shop Visit Logger

A lightweight, offline-first Flutter app for field agents visiting small shops in areas with unreliable cellular signal. Visits are saved directly to on-device storage first, survive app restarts and mid-sync crashes, and sync automatically with exponential backoff retries.

## Quick Start (One Command)

### Prerequisites
- Flutter SDK `3.29+` (Dart `3.7+`)
- An iOS Simulator, Android Emulator, macOS desktop, or Chrome browser

### Run the app
```bash
flutter run
```
(`flutter run` automatically fetches dependencies on first run if needed. To target a specific device, e.g. `flutter run -d chrome` or `flutter run -d ios`.)

### Run the tests
```bash
flutter test
```

## How to Test Offline & Retry Behavior

The top of **Today's Visits** includes a **Stub endpoint** toggle (`Online` / `Offline`) that controls the built-in local sync stub (`lib/sync/stub_sync_client.dart`). The stub also checks real device connectivity, so turning on Airplane Mode or disabling Wi-Fi/mobile data behaves as offline too:

1. Switch the stub endpoint to **Offline** (or turn off Wi-Fi/mobile data on your device).
2. Tap **Log Visit**, enter a shop name, choose an outcome, add a note, and tap **Save Visit**.
3. The visit appears immediately on **Today's Visits** marked **Retry queued**, and automatic exponential-backoff retries (`2s -> 4s -> 8s -> 16s -> 30s`) are scheduled in the background.
4. Force-quit and relaunch the app — the visit is still there, loaded from local disk.
5. Switch back to **Online** (or restore device connectivity) to sync pending visits immediately to **Synced**.

## Architecture

```text
lib/
├── main.dart                          # Dependency wiring and app entry point
├── models/visit.dart                  # Immutable Visit model, VisitOutcome, SyncStatus
├── data/
│   ├── visit_store.dart               # Storage interface + in-memory test double
│   ├── atomic_file_visit_store.dart   # Write-to-temp, flush, and atomic rename (mobile/desktop)
│   ├── prefs_visit_store.dart         # SharedPreferences/localStorage fallback (web)
│   └── store_factory*.dart            # Platform conditional wiring (IO vs Web)
├── sync/
│   ├── sync_client.dart               # Transport interface + SyncException
│   ├── stub_sync_client.dart          # Idempotent local stub with Online/Offline modes + connectivity check
│   └── sync_engine.dart               # Offline-first queue, crash recovery, exponential backoff
└── ui/
    ├── today_visits_screen.dart       # Screen 1: Today's visits, summary metrics, sync controls
    ├── log_visit_screen.dart          # Screen 2: Field-friendly form (shop name, outcome, note)
    └── widgets/                       # SyncStatusBadge and VisitCard
```

### Key Reliability Decisions
- **Local-first writes:** `logVisit()` flushes the visit to local disk *before* notifying the UI or starting any network call.
- **Atomic file persistence:** On mobile and desktop, `AtomicFileVisitStore` serializes writes through an async queue, writes to `visits_v1.json.tmp` with `flush: true`, and atomically renames it over `visits_v1.json` so a crash or power loss cannot corrupt stored visits.
- **Crash recovery on boot:** Any visit left in `syncing` when the app was killed mid-upload is automatically reset to `pending` during `initialize()`.
- **Idempotent retries:** Each visit gets a client-generated UUID v4 persisted on creation. Retries send the same ID so a real backend can deduplicate safely if a response was lost after commit.
- **Cross-day sync safety:** The home screen shows **Today's Visits**, while the sync queue continues uploading any unsynced visits carried over from previous days.

## Test Coverage

- [`test/atomic_file_visit_store_test.dart`](test/atomic_file_visit_store_test.dart): Disk persistence across store restarts, atomic temp-file cleanup, concurrent write serialization, and corrupt-file recovery.
- [`test/sync_engine_test.dart`](test/sync_engine_test.dart): Offline local-first queuing, deterministic exponential backoff timing (`fake_async`), backoff cap, crash recovery (`syncing` -> `pending`), cross-day sync queue handling, and manual retry bypassing cooldown.
- [`test/widget_test.dart`](test/widget_test.dart): End-to-end UI flow logging a visit offline, verifying form validation, surviving a simulated app restart, and syncing when back online.

## What I'd Change / Do Next

1. **Move from single-file JSON to SQLite (e.g. `drift` or `sqflite`)** — Atomic JSON is simple and reliable for dozens or hundreds of visits, but as an agent accumulates months of history (and shop photos), rewriting the whole file on every status transition won't scale. SQLite enables indexed per-day queries, per-row updates, and an explicit outbox table.
2. **Real OS background sync & connectivity listeners** — Pair `connectivity_plus` (to flush immediately when signal returns) with platform background schedulers (`WorkManager` on Android, `BGTaskScheduler` on iOS) so queued visits sync even when the app is backgrounded.
3. **Shop-front photo attachments** — Store compressed images in app documents with a two-step upload (presigned URL upload + visit metadata commit) and clean up local thumbnails once synced.
4. **Auth, jittered backoff, and server-side conflict handling** — Add random jitter to backoff delays to avoid thundering-herd retries after regional outages, distinguish retryable (`5xx`/timeout) from permanent (`4xx`) errors, and support editing an unsynced visit safely.
