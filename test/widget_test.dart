import 'package:field_visits/data/visit_store.dart';
import 'package:field_visits/main.dart';
import 'package:field_visits/sync/stub_sync_client.dart';
import 'package:field_visits/sync/sync_engine.dart';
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
        FieldVisitsApp(
          controller: firstSessionController,
          stubClient: stubClient,
        ),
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
      expect(find.text('Order Placed'), findsOneWidget);
      expect(find.text('Restock 10 packs on Monday'), findsOneWidget);
      expect(find.text('Retry queued'), findsOneWidget);

      // Simulate full app restart with a fresh controller reading the same store.
      final restartedController = VisitSyncController(
        store: sharedStore,
        syncClient: stubClient,
        now: () => fixedNow,
      );
      addTearDown(restartedController.dispose);

      await tester.pumpWidget(
        FieldVisitsApp(
          controller: restartedController,
          stubClient: stubClient,
        ),
      );
      await tester.pumpAndSettle();

      // Visit is still there after restart.
      expect(find.text('Sharma General Store'), findsOneWidget);
      expect(find.text('Retry queued'), findsOneWidget);

      // Switch stub endpoint back to Online -> syncs automatically.
      await tester.tap(find.text('Online'));
      await tester.pumpAndSettle();

      expect(find.text('Synced'), findsAtLeastNWidgets(1));
      expect(find.text('Retry queued'), findsNothing);
      expect(stubClient.syncedServerIds.length, 1);
    },
  );
}
