import 'package:fake_async/fake_async.dart';
import 'package:field_visits/data/visit_store.dart';
import 'package:field_visits/models/visit.dart';
import 'package:field_visits/sync/stub_sync_client.dart';
import 'package:field_visits/sync/sync_client.dart';
import 'package:field_visits/sync/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';

class _ScriptedSyncClient implements VisitSyncClient {
  _ScriptedSyncClient(this._outcomes);

  final List<Object?> _outcomes;
  final List<String> uploadedIds = <String>[];

  @override
  Future<void> uploadVisit(Visit visit) async {
    uploadedIds.add(visit.id);
    if (_outcomes.isEmpty) return;
    final next = _outcomes.removeAt(0);
    if (next != null) {
      throw next;
    }
  }
}

void main() {
  group('VisitSyncController', () {
    test('saves locally first even when offline and marks retry queued', () async {
      final store = InMemoryVisitStore();
      final client = StubSyncClient(
        mode: StubNetworkMode.offline,
        latency: Duration.zero,
      );
      final fixedNow = DateTime(2026, 12, 17, 11, 0);

      final controller = VisitSyncController(
        store: store,
        syncClient: client,
        now: () => fixedNow,
        idGenerator: () => 'id-offline-1',
      );
      addTearDown(controller.dispose);

      await controller.initialize(autoSync: false);
      final saved = await controller.logVisit(
        shopName: 'Patel Traders',
        outcome: VisitOutcome.followUp,
        note: 'Owner asked for price list',
        triggerSync: false,
      );

      // Persisted immediately before any sync attempt.
      expect(saved.syncStatus, SyncStatus.pending);
      expect((await store.loadAll()).single.id, 'id-offline-1');

      await controller.syncPending();

      final stored = (await store.loadAll()).single;
      expect(stored.syncStatus, SyncStatus.failed);
      expect(stored.retryCount, 1);
      expect(stored.lastError, contains('No signal'));
      expect(
        stored.nextRetryAt,
        fixedNow.toUtc().add(const Duration(seconds: 2)),
      );
    });

    test('retries failed uploads automatically with exponential backoff', () {
      fakeAsync((async) {
        var clock = DateTime.utc(2026, 12, 17, 9, 0, 0);
        final store = InMemoryVisitStore();
        final client = _ScriptedSyncClient(<Object?>[
          const SyncException('Timeout 1'),
          const SyncException('Timeout 2'),
          null, // Succeeds on the 3rd attempt
        ]);

        final controller = VisitSyncController(
          store: store,
          syncClient: client,
          now: () => clock,
          idGenerator: () => 'id-backoff-1',
          baseRetryDelay: const Duration(seconds: 2),
          maxRetryDelay: const Duration(seconds: 30),
        );

        controller.initialize(autoSync: false);
        async.flushMicrotasks();

        controller.logVisit(
          shopName: 'Sunrise Mart',
          outcome: VisitOutcome.orderPlaced,
          note: 'Needs morning delivery',
        );
        async.flushMicrotasks();

        // Attempt 1 failed -> retry scheduled in 2s.
        expect(client.uploadedIds, equals(<String>['id-backoff-1']));
        expect(controller.todayVisits.single.syncStatus, SyncStatus.failed);
        expect(controller.todayVisits.single.retryCount, 1);

        // Just before 2s: no retry yet.
        clock = clock.add(const Duration(milliseconds: 1900));
        async.elapse(const Duration(milliseconds: 1900));
        expect(client.uploadedIds.length, 1);

        // At 2s: attempt 2 runs and fails -> next retry scheduled in 4s.
        clock = clock.add(const Duration(milliseconds: 100));
        async.elapse(const Duration(milliseconds: 100));
        expect(client.uploadedIds.length, 2);
        expect(controller.todayVisits.single.syncStatus, SyncStatus.failed);
        expect(controller.todayVisits.single.retryCount, 2);

        // At +3.9s: still waiting for 4s backoff.
        clock = clock.add(const Duration(milliseconds: 3900));
        async.elapse(const Duration(milliseconds: 3900));
        expect(client.uploadedIds.length, 2);

        // At +4s: attempt 3 runs and succeeds using the same idempotency ID.
        clock = clock.add(const Duration(milliseconds: 100));
        async.elapse(const Duration(milliseconds: 100));
        expect(
          client.uploadedIds,
          equals(<String>['id-backoff-1', 'id-backoff-1', 'id-backoff-1']),
        );
        final synced = controller.todayVisits.single;
        expect(synced.syncStatus, SyncStatus.synced);
        expect(synced.lastError, isNull);
        expect(synced.nextRetryAt, isNull);
        expect(synced.syncedAt, isNotNull);

        controller.dispose();
      });
    });

    test('caps exponential backoff delay at maxRetryDelay', () {
      final controller = VisitSyncController(
        store: InMemoryVisitStore(),
        syncClient: StubSyncClient(latency: Duration.zero),
        baseRetryDelay: const Duration(seconds: 2),
        maxRetryDelay: const Duration(seconds: 30),
      );
      addTearDown(controller.dispose);

      expect(controller.computeBackoffDelay(1), const Duration(seconds: 2));
      expect(controller.computeBackoffDelay(2), const Duration(seconds: 4));
      expect(controller.computeBackoffDelay(3), const Duration(seconds: 8));
      expect(controller.computeBackoffDelay(4), const Duration(seconds: 16));
      expect(controller.computeBackoffDelay(5), const Duration(seconds: 30));
      expect(controller.computeBackoffDelay(12), const Duration(seconds: 30));
    });

    test(
      'recovers visits stuck in syncing after an app crash and syncs them',
      () async {
        final stuckVisit = Visit(
          id: 'stuck-1',
          shopName: 'Metro Corner Shop',
          outcome: VisitOutcome.shopClosed,
          note: 'Shutter down at 11am',
          visitedAt: DateTime.utc(2026, 12, 17, 11, 0),
          syncStatus: SyncStatus.syncing,
        );
        final store = InMemoryVisitStore(<Visit>[stuckVisit]);
        final client = StubSyncClient(
          mode: StubNetworkMode.online,
          latency: Duration.zero,
        );

        final controller = VisitSyncController(
          store: store,
          syncClient: client,
          now: () => DateTime.utc(2026, 12, 17, 11, 5),
        );
        addTearDown(controller.dispose);

        await controller.initialize(autoSync: false);
        expect(controller.todayVisits.single.syncStatus, SyncStatus.pending);

        await controller.syncPending();
        expect(controller.todayVisits.single.syncStatus, SyncStatus.synced);
        expect(client.syncedServerIds, contains('stuck-1'));
      },
    );

    test(
      'todayVisits filters by local day while still syncing yesterday visits',
      () async {
        final yesterdayVisit = Visit(
          id: 'yesterday-1',
          shopName: 'Old Town Dairy',
          outcome: VisitOutcome.orderPlaced,
          note: 'Logged offline yesterday',
          visitedAt: DateTime(2026, 12, 16, 18, 0).toUtc(),
          syncStatus: SyncStatus.pending,
        );
        final todayVisit = Visit(
          id: 'today-1',
          shopName: 'Green Leaf Grocer',
          outcome: VisitOutcome.followUp,
          note: '',
          visitedAt: DateTime(2026, 12, 17, 10, 0).toUtc(),
          syncStatus: SyncStatus.pending,
        );

        final store = InMemoryVisitStore(<Visit>[yesterdayVisit, todayVisit]);
        final client = StubSyncClient(
          mode: StubNetworkMode.online,
          latency: Duration.zero,
        );

        final controller = VisitSyncController(
          store: store,
          syncClient: client,
          now: () => DateTime(2026, 12, 17, 12, 0),
        );
        addTearDown(controller.dispose);

        await controller.initialize(autoSync: false);
        expect(controller.todayVisits.map((v) => v.id), <String>['today-1']);
        expect(controller.totalUnsyncedCount, 2);

        await controller.syncPending();

        // Both yesterday's and today's visits synced; UI still lists only today's.
        expect(
          client.syncedServerIds,
          containsAll(<String>['yesterday-1', 'today-1']),
        );
        expect(controller.totalUnsyncedCount, 0);
        expect(controller.todayVisits.single.syncStatus, SyncStatus.synced);
      },
    );

    test('manual retryVisit bypasses backoff cooldown immediately', () async {
      final store = InMemoryVisitStore();
      final client = StubSyncClient(
        mode: StubNetworkMode.offline,
        latency: Duration.zero,
      );
      final fixedNow = DateTime(2026, 12, 17, 14, 0);

      final controller = VisitSyncController(
        store: store,
        syncClient: client,
        now: () => fixedNow,
        idGenerator: () => 'manual-retry-1',
      );
      addTearDown(controller.dispose);

      await controller.initialize(autoSync: false);
      await controller.logVisit(
        shopName: 'Laxmi Store',
        outcome: VisitOutcome.orderPlaced,
        triggerSync: false,
      );
      await controller.syncPending();
      expect(controller.todayVisits.single.syncStatus, SyncStatus.failed);

      // Signal comes back before the backoff timer fires.
      client.mode = StubNetworkMode.online;
      await controller.retryVisit('manual-retry-1');

      expect(controller.todayVisits.single.syncStatus, SyncStatus.synced);
      expect(client.syncedServerIds, equals(<String>{'manual-retry-1'}));
    });

    test(
      'queues for retry when real device connectivity is offline even in Online stub mode',
      () async {
        var deviceOnline = false;
        final store = InMemoryVisitStore();
        final client = StubSyncClient(
          mode: StubNetworkMode.online,
          latency: Duration.zero,
          connectivityCheck: () async => deviceOnline,
        );
        final fixedNow = DateTime(2026, 12, 17, 16, 0);

        final controller = VisitSyncController(
          store: store,
          syncClient: client,
          now: () => fixedNow,
          idGenerator: () => 'airplane-mode-1',
        );
        addTearDown(controller.dispose);

        await controller.initialize(autoSync: false);
        await controller.logVisit(
          shopName: 'Highway Kiosk',
          outcome: VisitOutcome.followUp,
          triggerSync: false,
        );
        await controller.syncPending();

        expect(controller.todayVisits.single.syncStatus, SyncStatus.failed);
        expect(
          controller.todayVisits.single.lastError,
          contains('No device network'),
        );

        deviceOnline = true;
        await controller.syncPending(force: true);

        expect(controller.todayVisits.single.syncStatus, SyncStatus.synced);
        expect(client.syncedServerIds, contains('airplane-mode-1'));
      },
    );
  });
}
