import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../data/visit_store.dart';
import '../models/visit.dart';
import 'sync_client.dart';

/// Offline-first coordinator that owns local persistence, sync queue execution,
/// crash recovery, and exponential backoff retries.
class VisitSyncController extends ChangeNotifier {
  VisitSyncController({
    required VisitStore store,
    required VisitSyncClient syncClient,
    DateTime Function()? now,
    String Function()? idGenerator,
    this.baseRetryDelay = const Duration(seconds: 2),
    this.maxRetryDelay = const Duration(seconds: 30),
  }) : _store = store,
       _syncClient = syncClient,
       _now = now ?? DateTime.now,
       _idGenerator = idGenerator ?? const Uuid().v4;

  final VisitStore _store;
  final VisitSyncClient _syncClient;
  final DateTime Function() _now;
  final String Function() _idGenerator;
  final Duration baseRetryDelay;
  final Duration maxRetryDelay;

  final List<Visit> _visits = <Visit>[];
  bool _initialized = false;
  bool _isSyncing = false;
  bool _syncRequestedWhileBusy = false;
  bool _forceRequestedWhileBusy = false;
  bool _disposed = false;
  Timer? _retryTimer;

  bool get isInitialized => _initialized;
  bool get isSyncing => _isSyncing;
  DateTime get currentTime => _now();

  /// All stored visits across days, newest first.
  List<Visit> get allVisits {
    final sorted = List<Visit>.from(_visits)
      ..sort((a, b) => b.visitedAt.compareTo(a.visitedAt));
    return List<Visit>.unmodifiable(sorted);
  }

  /// Visits logged on the current local calendar day, newest first.
  List<Visit> get todayVisits {
    final today = _now();
    final filtered =
        _visits.where((visit) => visit.isOnLocalDay(today)).toList()
          ..sort((a, b) => b.visitedAt.compareTo(a.visitedAt));
    return List<Visit>.unmodifiable(filtered);
  }

  /// Visits logged on the previous local calendar day, newest first.
  List<Visit> get yesterdayVisits {
    final yesterday = _now().subtract(const Duration(days: 1));
    final filtered =
        _visits.where((visit) => visit.isOnLocalDay(yesterday)).toList()
          ..sort((a, b) => b.visitedAt.compareTo(a.visitedAt));
    return List<Visit>.unmodifiable(filtered);
  }

  int get syncedTodayCount =>
      todayVisits.where((v) => v.syncStatus == SyncStatus.synced).length;

  int get unsyncedTodayCount => todayVisits.where((v) => v.needsSync).length;

  int get totalUnsyncedCount => _visits.where((v) => v.needsSync).length;

  /// Computes capped exponential backoff: 2s, 4s, 8s, 16s, 30s (by default).
  Duration computeBackoffDelay(int retryCount) {
    final exponent = (retryCount - 1).clamp(0, 10);
    final multiplier = 1 << exponent;
    final candidateMs = baseRetryDelay.inMilliseconds * multiplier;
    final cappedMs = candidateMs.clamp(
      baseRetryDelay.inMilliseconds,
      maxRetryDelay.inMilliseconds,
    );
    return Duration(milliseconds: cappedMs);
  }

  /// Loads persisted visits from local storage and recovers any visits that
  /// were left in `syncing` when the app was killed mid-request.
  Future<void> initialize({bool autoSync = true}) async {
    final loaded = await _store.loadAll();
    if (_disposed) return;

    var recoveredAny = false;
    _visits
      ..clear()
      ..addAll(
        loaded.map((visit) {
          if (visit.syncStatus == SyncStatus.syncing) {
            recoveredAny = true;
            return visit.copyWith(
              syncStatus: SyncStatus.pending,
              clearNextRetryAt: true,
            );
          }
          return visit;
        }),
      );

    if (recoveredAny) {
      await _store.saveAll(_visits);
      if (_disposed) return;
    }

    _initialized = true;
    _safeNotify();

    _scheduleNextRetryTimer();
    if (autoSync && _hasEligibleVisits(force: false)) {
      unawaited(syncPending());
    }
  }

  /// Persists a new visit locally first, updates the UI immediately, and then
  /// triggers an asynchronous sync pass.
  Future<Visit> logVisit({
    required String shopName,
    required VisitOutcome outcome,
    String note = '',
    bool triggerSync = true,
  }) async {
    final trimmedShop = shopName.trim();
    if (trimmedShop.isEmpty) {
      throw ArgumentError.value(shopName, 'shopName', 'Shop name is required.');
    }

    final visit = Visit(
      id: _idGenerator(),
      shopName: trimmedShop,
      outcome: outcome,
      note: note.trim(),
      visitedAt: _now().toUtc(),
      syncStatus: SyncStatus.pending,
    );

    _visits.add(visit);
    await _store.saveAll(_visits);
    _safeNotify();

    if (triggerSync) {
      unawaited(syncPending());
    }

    return visit;
  }

  /// Attempts to upload all pending visits (and any failed visits whose backoff
  /// window has elapsed, or all failed visits when [force] is true).
  Future<void> syncPending({bool force = false}) async {
    if (_disposed) return;

    if (_isSyncing) {
      _syncRequestedWhileBusy = true;
      if (force) {
        _forceRequestedWhileBusy = true;
      }
      return;
    }

    _isSyncing = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    _safeNotify();

    var currentForce = force;
    try {
      while (!_disposed) {
        final candidates = _eligibleVisits(force: currentForce);
        if (candidates.isEmpty) {
          break;
        }

        for (final candidate in candidates) {
          if (_disposed) break;
          await _syncSingleVisit(candidate.id);
        }

        if (_syncRequestedWhileBusy) {
          currentForce = _forceRequestedWhileBusy;
          _syncRequestedWhileBusy = false;
          _forceRequestedWhileBusy = false;
        } else {
          break;
        }
      }
    } finally {
      _isSyncing = false;
      _syncRequestedWhileBusy = false;
      _forceRequestedWhileBusy = false;
      _safeNotify();
      _scheduleNextRetryTimer();
    }
  }

  /// Clears backoff on a single failed/pending visit and immediately retries it.
  Future<void> retryVisit(String visitId) async {
    if (_disposed) return;

    final index = _visits.indexWhere((v) => v.id == visitId);
    if (index == -1) return;

    final current = _visits[index];
    if (current.syncStatus == SyncStatus.synced ||
        current.syncStatus == SyncStatus.syncing) {
      return;
    }

    _visits[index] = current.copyWith(
      syncStatus: SyncStatus.pending,
      clearNextRetryAt: true,
    );
    await _store.saveAll(_visits);
    _safeNotify();

    await syncPending();
  }

  Future<void> _syncSingleVisit(String visitId) async {
    final index = _visits.indexWhere((v) => v.id == visitId);
    if (index == -1) return;

    final current = _visits[index];
    if (current.syncStatus == SyncStatus.synced) return;

    final syncingVisit = current.copyWith(
      syncStatus: SyncStatus.syncing,
      clearNextRetryAt: true,
    );
    _visits[index] = syncingVisit;
    await _store.saveAll(_visits);
    _safeNotify();

    try {
      await _syncClient.uploadVisit(syncingVisit);
      if (_disposed) return;

      final latestIndex = _visits.indexWhere((v) => v.id == visitId);
      if (latestIndex == -1) return;

      _visits[latestIndex] = _visits[latestIndex].copyWith(
        syncStatus: SyncStatus.synced,
        syncedAt: _now().toUtc(),
        clearLastError: true,
        clearNextRetryAt: true,
      );
      await _store.saveAll(_visits);
      _safeNotify();
    } catch (error) {
      if (_disposed) return;

      final latestIndex = _visits.indexWhere((v) => v.id == visitId);
      if (latestIndex == -1) return;

      final latest = _visits[latestIndex];
      final nextRetryCount = latest.retryCount + 1;
      final delay = computeBackoffDelay(nextRetryCount);
      final errorMessage =
          error is SyncException ? error.message : 'Sync failed: $error';

      _visits[latestIndex] = latest.copyWith(
        syncStatus: SyncStatus.failed,
        retryCount: nextRetryCount,
        nextRetryAt: _now().toUtc().add(delay),
        lastError: errorMessage,
      );
      await _store.saveAll(_visits);
      _safeNotify();
    }
  }

  bool _hasEligibleVisits({required bool force}) =>
      _eligibleVisits(force: force).isNotEmpty;

  /// Returns visits ready to sync in FIFO order (oldest first), including any
  /// unsynced visits carried over from previous days.
  List<Visit> _eligibleVisits({required bool force}) {
    final nowUtc = _now().toUtc();
    final eligible =
        _visits.where((visit) {
          switch (visit.syncStatus) {
            case SyncStatus.pending:
              return true;
            case SyncStatus.failed:
              if (force) return true;
              final retryAt = visit.nextRetryAt;
              return retryAt == null || !retryAt.toUtc().isAfter(nowUtc);
            case SyncStatus.syncing:
            case SyncStatus.synced:
              return false;
          }
        }).toList()..sort((a, b) => a.visitedAt.compareTo(b.visitedAt));
    return eligible;
  }

  void _scheduleNextRetryTimer() {
    _retryTimer?.cancel();
    _retryTimer = null;
    if (_disposed) return;

    DateTime? earliestRetry;
    for (final visit in _visits) {
      if (visit.syncStatus == SyncStatus.failed && visit.nextRetryAt != null) {
        final retryUtc = visit.nextRetryAt!.toUtc();
        if (earliestRetry == null || retryUtc.isBefore(earliestRetry)) {
          earliestRetry = retryUtc;
        }
      }
    }

    if (earliestRetry == null) return;

    final delay = earliestRetry.difference(_now().toUtc());
    final effectiveDelay = delay.isNegative ? Duration.zero : delay;
    _retryTimer = Timer(effectiveDelay, () {
      if (!_disposed) {
        unawaited(syncPending());
      }
    });
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    super.dispose();
  }
}
