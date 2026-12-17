import 'dart:io';

import 'package:field_visits/data/atomic_file_visit_store.dart';
import 'package:field_visits/models/visit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('field_visits_store_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('persists visits across store restarts and leaves no temp file', () async {
    final visit = Visit(
      id: 'visit-1',
      shopName: 'Kiran Provision Store',
      outcome: VisitOutcome.orderPlaced,
      note: 'Ordered 2 cases of soap',
      visitedAt: DateTime.utc(2026, 12, 17, 9, 30),
      syncStatus: SyncStatus.pending,
    );

    final writerStore = AtomicFileVisitStore(
      directoryProvider: () async => tempDir,
    );
    await writerStore.saveAll(<Visit>[visit]);

    // Simulate an app restart by constructing a brand-new store instance.
    final readerStore = AtomicFileVisitStore(
      directoryProvider: () async => tempDir,
    );
    final loaded = await readerStore.loadAll();

    expect(loaded, equals(<Visit>[visit]));
    expect(File('${tempDir.path}/visits_v1.json.tmp').existsSync(), isFalse);
  });

  test('serializes concurrent saveAll calls so latest snapshot wins', () async {
    final store = AtomicFileVisitStore(directoryProvider: () async => tempDir);

    final first = Visit(
      id: 'v-1',
      shopName: 'First Shop',
      outcome: VisitOutcome.followUp,
      note: '',
      visitedAt: DateTime.utc(2026, 12, 17, 10, 0),
    );
    final second = Visit(
      id: 'v-2',
      shopName: 'Second Shop',
      outcome: VisitOutcome.shopClosed,
      note: 'Reopens at 4pm',
      visitedAt: DateTime.utc(2026, 12, 17, 10, 15),
    );

    await Future.wait<void>(<Future<void>>[
      store.saveAll(<Visit>[first]),
      store.saveAll(<Visit>[first, second]),
    ]);

    final loaded = await store.loadAll();
    expect(loaded.map((v) => v.id), equals(<String>['v-1', 'v-2']));
  });

  test('backs up corrupt storage file instead of crashing on boot', () async {
    final file = File('${tempDir.path}/visits_v1.json');
    await file.writeAsString('{not valid json');

    final store = AtomicFileVisitStore(directoryProvider: () async => tempDir);
    final loaded = await store.loadAll();

    expect(loaded, isEmpty);
    expect(File('${tempDir.path}/visits_v1.json.corrupt').existsSync(), isTrue);
  });
}
