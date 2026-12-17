import '../models/visit.dart';

/// Error raised when uploading a visit to the remote endpoint fails.
class SyncException implements Exception {
  const SyncException(this.message, {this.isRetryable = true});

  final String message;
  final bool isRetryable;

  @override
  String toString() => 'SyncException($message)';
}

/// Transport contract for syncing a persisted local visit to a backend.
///
/// Implementations are expected to treat [Visit.id] as an idempotency key so
/// retrying a visit after an ambiguous timeout cannot create duplicates.
abstract class VisitSyncClient {
  Future<void> uploadVisit(Visit visit);
}
