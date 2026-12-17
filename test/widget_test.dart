import 'package:field_visits/data/visit_store.dart';
import 'package:field_visits/main.dart';
import 'package:field_visits/models/visit.dart';
import 'package:field_visits/sync/stub_sync_client.dart';
import 'package:field_visits/sync/sync_engine.dart';
import 'package:field_visits/ui/widgets/visit_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'logs a visit offline, survives app restart, and syncs when back online',
    (WidgetTester tester) async {
      final sharedStore = InMemoryVisitStore();
      final stubClient = StubSyncClient(
        mode: StubNetworkMode.offline,
        latency: Duration.zero,
      );
      final fixedNow = DateTime(2026, 12, 17, 15, 30);

      final firstSessionController = VisitSyncController(
        store: sharedStore,
        syncClient: stubClient,
        now: () => fixedNow,
      );
      addTearDown(firstSessionController.dispose);

      await tester.pumpWidget(
        FieldVisitsApp(controller: firstSessionController),
      );
      await tester.pumpAndSettle();

      // Starts empty on Today's Visits screen.
      expect(find.text('No visits logged today'), findsOneWidget);

      // Open Log Visit screen.
      await tester.tap(find.byKey(const Key('log_visit_fab')));
      await tester.pumpAndSettle();

      // Submitting empty form shows validation messages.
      await tester.tap(find.byKey(const Key('save_visit_button')));
      await tester.pump();
      expect(find.text('Enter the shop name'), findsOneWidget);
      expect(find.text('Select a visit outcome'), findsOneWidget);

      // Fill out the form and save while offline.
      await tester.enterText(
        find.byKey(const Key('shop_name_field')),
        'Sharma General Store',
      );
      await tester.tap(find.byKey(const Key('outcome_order_placed')));
      await tester.enterText(
        find.byKey(const Key('visit_note_field')),
        'Restock 10 packs on Monday',
      );
      await tester.tap(find.byKey(const Key('save_visit_button')));
      await tester.pumpAndSettle();

      // Visit appears on Today's Visits queued for retry.
      expect(find.text('Sharma General Store'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(VisitCard),
          matching: find.text('Order Placed'),
        ),
        findsOneWidget,
      );
      expect(find.text('Restock 10 packs on Monday'), findsOneWidget);
      expect(find.text('Retry queued'), findsOneWidget);

      // Simulate full app restart with a fresh controller reading the same store.
      final restartedController = VisitSyncController(
        store: sharedStore,
        syncClient: stubClient,
        now: () => fixedNow,
      );
      addTearDown(restartedController.dispose);

      await tester.pumpWidget(FieldVisitsApp(controller: restartedController));
      await tester.pumpAndSettle();

      // Visit is still there after restart.
      expect(find.text('Sharma General Store'), findsOneWidget);
      expect(find.text('Retry queued'), findsOneWidget);

      // Signal returns -> tapping Sync now uploads the queued visit.
      stubClient.mode = StubNetworkMode.online;
      await tester.tap(find.byKey(const Key('sync_now_button')));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(VisitCard),
          matching: find.text('Synced'),
        ),
        findsOneWidget,
      );
      expect(find.text('Retry queued'), findsNothing);
      expect(stubClient.syncedServerIds.length, 1);
    },
  );

  testWidgets('searches and filters visits by sync status and outcome', (
    WidgetTester tester,
  ) async {
    final fixedNow = DateTime(2026, 12, 17, 16, 0);
    final seedVisits = <Visit>[
      Visit(
        id: 'v-1',
        shopName: 'Sharma General Store',
        outcome: VisitOutcome.orderPlaced,
        note: 'Ordered tea packs',
        visitedAt: fixedNow.subtract(const Duration(minutes: 30)).toUtc(),
        syncStatus: SyncStatus.synced,
        syncedAt: fixedNow.subtract(const Duration(minutes: 29)).toUtc(),
      ),
      Visit(
        id: 'v-2',
        shopName: 'Patel Medicals',
        outcome: VisitOutcome.shopClosed,
        note: 'Lunch break until 3pm',
        visitedAt: fixedNow.subtract(const Duration(minutes: 10)).toUtc(),
        syncStatus: SyncStatus.failed,
        retryCount: 1,
        nextRetryAt: fixedNow.add(const Duration(minutes: 5)).toUtc(),
        lastError: 'No signal',
      ),
    ];

    final stubClient = StubSyncClient(
      mode: StubNetworkMode.offline,
      latency: Duration.zero,
    );
    final controller = VisitSyncController(
      store: InMemoryVisitStore(seedVisits),
      syncClient: stubClient,
      now: () => fixedNow,
    );
    await controller.initialize(autoSync: false);

    await tester.pumpWidget(FieldVisitsApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('Sharma General Store'), findsOneWidget);
    expect(find.text('Patel Medicals'), findsOneWidget);

    // Search by note text.
    await tester.enterText(
      find.byKey(const Key('visits_search_field')),
      'lunch',
    );
    await tester.pump();
    expect(find.text('Patel Medicals'), findsOneWidget);
    expect(find.text('Sharma General Store'), findsNothing);

    // Clear search -> both return.
    await tester.tap(find.byKey(const Key('clear_search_button')));
    await tester.pump();
    expect(find.text('Sharma General Store'), findsOneWidget);
    expect(find.text('Patel Medicals'), findsOneWidget);

    // Filter by Synced status.
    await tester.tap(find.byKey(const Key('filter_sync_synced')));
    await tester.pump();
    expect(find.text('Sharma General Store'), findsOneWidget);
    expect(find.text('Patel Medicals'), findsNothing);

    // Combine with non-matching outcome -> shows empty filtered state + clear.
    final shopClosedChip = find.byKey(const Key('filter_outcome_shop_closed'));
    await tester.ensureVisible(shopClosedChip);
    await tester.pumpAndSettle();
    await tester.tap(shopClosedChip);
    await tester.pump();
    expect(find.text('No matching visits'), findsOneWidget);

    await tester.tap(find.byKey(const Key('clear_filters_button')));
    await tester.pump();
    expect(find.text('Sharma General Store'), findsOneWidget);
    expect(find.text('Patel Medicals'), findsOneWidget);

    controller.dispose();
  });

  testWidgets('switches between Today, Yesterday, and All visits', (
    WidgetTester tester,
  ) async {
    final fixedNow = DateTime(2026, 12, 17, 16, 0);
    final seedVisits = <Visit>[
      Visit(
        id: 'today-v',
        shopName: 'Today Corner Mart',
        outcome: VisitOutcome.orderPlaced,
        note: '',
        visitedAt: DateTime(2026, 12, 17, 10, 0).toUtc(),
        syncStatus: SyncStatus.synced,
      ),
      Visit(
        id: 'yesterday-v',
        shopName: 'Yesterday Bakery',
        outcome: VisitOutcome.followUp,
        note: '',
        visitedAt: DateTime(2026, 12, 16, 15, 0).toUtc(),
        syncStatus: SyncStatus.synced,
      ),
      Visit(
        id: 'older-v',
        shopName: 'Last Week Hardware',
        outcome: VisitOutcome.notInterested,
        note: '',
        visitedAt: DateTime(2026, 12, 12, 11, 0).toUtc(),
        syncStatus: SyncStatus.synced,
      ),
    ];

    final controller = VisitSyncController(
      store: InMemoryVisitStore(seedVisits),
      syncClient: StubSyncClient(latency: Duration.zero),
      now: () => fixedNow,
    );
    await controller.initialize(autoSync: false);

    await tester.pumpWidget(FieldVisitsApp(controller: controller));
    await tester.pumpAndSettle();

    // Default is Today.
    expect(find.text('Today Corner Mart'), findsOneWidget);
    expect(find.text('Yesterday Bakery'), findsNothing);
    expect(find.text('Last Week Hardware'), findsNothing);

    // Switch to Yesterday.
    await tester.tap(find.text('Yesterday'));
    await tester.pump();
    expect(find.text('Yesterday Bakery'), findsOneWidget);
    expect(find.text('Today Corner Mart'), findsNothing);

    // Switch to All (inside date_scope_selector to avoid collision with filter chip).
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('date_scope_selector')),
        matching: find.text('All'),
      ),
    );
    await tester.pump();
    expect(find.text('Today Corner Mart'), findsOneWidget);
    expect(find.text('Yesterday Bakery'), findsOneWidget);
    expect(find.text('Last Week Hardware'), findsOneWidget);

    controller.dispose();
  });
}
