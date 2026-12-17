import 'package:flutter/foundation.dart';

/// Outcome recorded by the field agent for a shop visit.
enum VisitOutcome {
  orderPlaced('order_placed', 'Order Placed'),
  followUp('follow_up', 'Follow-up'),
  shopClosed('shop_closed', 'Shop Closed'),
  notInterested('not_interested', 'Not Interested');

  const VisitOutcome(this.key, this.label);

  final String key;
  final String label;

  static VisitOutcome fromKey(String key) {
    return VisitOutcome.values.firstWhere(
      (outcome) => outcome.key == key,
      orElse: () => VisitOutcome.followUp,
    );
  }
}

/// Explicit sync lifecycle for an offline-first visit record.
enum SyncStatus {
  pending('pending'),
  syncing('syncing'),
  synced('synced'),
  failed('failed');

  const SyncStatus(this.key);

  final String key;

  static SyncStatus fromKey(String key) {
    return SyncStatus.values.firstWhere(
      (status) => status.key == key,
      orElse: () => SyncStatus.pending,
    );
  }
}

/// Immutable representation of a field agent's shop visit.
///
/// The client-generated [id] (UUID v4) is persisted locally before any network
/// call and doubles as an idempotency key so retries cannot duplicate records.
@immutable
class Visit {
  const Visit({
    required this.id,
    required this.shopName,
    required this.outcome,
    required this.note,
    required this.visitedAt,
    this.syncStatus = SyncStatus.pending,
    this.syncedAt,
    this.retryCount = 0,
    this.nextRetryAt,
    this.lastError,
  });

  final String id;
  final String shopName;
  final VisitOutcome outcome;
  final String note;
  final DateTime visitedAt;
  final SyncStatus syncStatus;
  final DateTime? syncedAt;
  final int retryCount;
  final DateTime? nextRetryAt;
  final String? lastError;

  bool get needsSync => syncStatus != SyncStatus.synced;

  /// Returns whether this visit occurred on the same local calendar day as [day].
  bool isOnLocalDay(DateTime day) {
    final localVisit = visitedAt.toLocal();
    final localDay = day.toLocal();
    return localVisit.year == localDay.year &&
        localVisit.month == localDay.month &&
        localVisit.day == localDay.day;
  }

  Visit copyWith({
    String? id,
    String? shopName,
    VisitOutcome? outcome,
    String? note,
    DateTime? visitedAt,
    SyncStatus? syncStatus,
    DateTime? syncedAt,
    bool clearSyncedAt = false,
    int? retryCount,
    DateTime? nextRetryAt,
    bool clearNextRetryAt = false,
    String? lastError,
    bool clearLastError = false,
  }) {
    return Visit(
      id: id ?? this.id,
      shopName: shopName ?? this.shopName,
      outcome: outcome ?? this.outcome,
      note: note ?? this.note,
      visitedAt: visitedAt ?? this.visitedAt,
      syncStatus: syncStatus ?? this.syncStatus,
      syncedAt: clearSyncedAt ? null : (syncedAt ?? this.syncedAt),
      retryCount: retryCount ?? this.retryCount,
      nextRetryAt: clearNextRetryAt ? null : (nextRetryAt ?? this.nextRetryAt),
      lastError: clearLastError ? null : (lastError ?? this.lastError),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'shopName': shopName,
      'outcome': outcome.key,
      'note': note,
      'visitedAt': visitedAt.toUtc().toIso8601String(),
      'syncStatus': syncStatus.key,
      'syncedAt': syncedAt?.toUtc().toIso8601String(),
      'retryCount': retryCount,
      'nextRetryAt': nextRetryAt?.toUtc().toIso8601String(),
      'lastError': lastError,
    };
  }

  factory Visit.fromJson(Map<String, dynamic> json) {
    return Visit(
      id: json['id'] as String,
      shopName: json['shopName'] as String,
      outcome: VisitOutcome.fromKey(json['outcome'] as String? ?? ''),
      note: json['note'] as String? ?? '',
      visitedAt: DateTime.parse(json['visitedAt'] as String),
      syncStatus: SyncStatus.fromKey(json['syncStatus'] as String? ?? ''),
      syncedAt:
          json['syncedAt'] != null
              ? DateTime.parse(json['syncedAt'] as String)
              : null,
      retryCount: json['retryCount'] as int? ?? 0,
      nextRetryAt:
          json['nextRetryAt'] != null
              ? DateTime.parse(json['nextRetryAt'] as String)
              : null,
      lastError: json['lastError'] as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Visit &&
        other.id == id &&
        other.shopName == shopName &&
        other.outcome == outcome &&
        other.note == note &&
        other.visitedAt.toUtc() == visitedAt.toUtc() &&
        other.syncStatus == syncStatus &&
        other.syncedAt?.toUtc() == syncedAt?.toUtc() &&
        other.retryCount == retryCount &&
        other.nextRetryAt?.toUtc() == nextRetryAt?.toUtc() &&
        other.lastError == lastError;
  }

  @override
  int get hashCode => Object.hash(
    id,
    shopName,
    outcome,
    note,
    visitedAt.toUtc(),
    syncStatus,
    syncedAt?.toUtc(),
    retryCount,
    nextRetryAt?.toUtc(),
    lastError,
  );

  @override
  String toString() =>
      'Visit(id: $id, shop: $shopName, outcome: ${outcome.key}, '
      'status: ${syncStatus.key}, retries: $retryCount)';
}
