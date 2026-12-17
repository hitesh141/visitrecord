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

  static StubNetworkMode fromName(String? value) {
    return StubNetworkMode.values.firstWhere(
      (mode) => mode.name == value,
      orElse: () => StubNetworkMode.online,
    );
  }
}

/// Local in-process stub endpoint simulating an idempotent `POST /visits` API.
///
/// When [connectivityCheck] is supplied, the stub also verifies real device
/// network reachability so turning on Airplane Mode or disabling Wi-Fi/cellular
/// data causes uploads to fail and queue for retry even in [StubNetworkMode.online].
class StubSyncClient implements VisitSyncClient {
  StubSyncClient({
    this.mode = StubNetworkMode.online,
    this.latency = const Duration(milliseconds: 550),
    this.flakyFailureRate = 0.6,
    this.connectivityCheck,
    Random? random,
  }) : _random = random ?? Random();

  static const List<String> _flakyErrors = <String>[
    'Connection timed out',
    'Signal dropped mid-upload',
    'Server temporarily unavailable (503)',
  ];

  final Duration latency;
  final double flakyFailureRate;
  final Future<bool> Function()? connectivityCheck;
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

    if (mode == StubNetworkMode.offline) {
      throw const SyncException('No signal — saved locally for retry');
    }

    if (connectivityCheck != null) {
      final reachable = await connectivityCheck!();
      if (!reachable) {
        throw const SyncException('No device network — saved locally for retry');
      }
    }

    if (mode == StubNetworkMode.flaky &&
        _random.nextDouble() < flakyFailureRate) {
      final reason = _flakyErrors[_random.nextInt(_flakyErrors.length)];
      throw SyncException(reason);
    }

    _syncedServerIds.add(visit.id);
  }
}
