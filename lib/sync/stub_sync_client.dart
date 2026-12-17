import 'dart:math';

import '../models/visit.dart';
import 'sync_client.dart';

/// Simulated network states exposed by [StubSyncClient] so reviewers and agents
/// can test offline queueing and flaky-signal retries locally.
enum StubNetworkMode {
  online('Online'),
  flaky('Flaky'),
  offline('Offline');

  const StubNetworkMode(this.label);

  final String label;
}

/// Local in-process stub endpoint simulating an idempotent `POST /visits` API.
class StubSyncClient implements VisitSyncClient {
  StubSyncClient({
    this.mode = StubNetworkMode.online,
    this.latency = const Duration(milliseconds: 550),
    this.flakyFailureRate = 0.6,
    Random? random,
  }) : _random = random ?? Random();

  static const List<String> _flakyErrors = <String>[
    'Connection timed out',
    'Signal dropped mid-upload',
    'Server temporarily unavailable (503)',
  ];

  final Duration latency;
  final double flakyFailureRate;
  final Random _random;

  StubNetworkMode mode;
  int _attemptCount = 0;
  final Set<String> _syncedServerIds = <String>{};

  int get attemptCount => _attemptCount;

  /// IDs accepted by the stub backend (verifies idempotency across retries).
  Set<String> get syncedServerIds => Set<String>.unmodifiable(_syncedServerIds);

  @override
  Future<void> uploadVisit(Visit visit) async {
    _attemptCount += 1;

    if (latency > Duration.zero) {
      await Future<void>.delayed(latency);
    }

    switch (mode) {
      case StubNetworkMode.offline:
        throw const SyncException('No signal — saved locally for retry');
      case StubNetworkMode.flaky:
        if (_random.nextDouble() < flakyFailureRate) {
          final reason = _flakyErrors[_random.nextInt(_flakyErrors.length)];
          throw SyncException(reason);
        }
        _syncedServerIds.add(visit.id);
      case StubNetworkMode.online:
        _syncedServerIds.add(visit.id);
    }
  }
}
