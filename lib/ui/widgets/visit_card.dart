import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/visit.dart';
import '../theme.dart';
import 'sync_status_badge.dart';

/// Displays a single logged shop visit with its outcome, note, and sync state.
class VisitCard extends StatelessWidget {
  const VisitCard({
    super.key,
    required this.visit,
    required this.onRetry,
    this.showDate = false,
  });

  final Visit visit;
  final VoidCallback onRetry;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final localTime = visit.visitedAt.toLocal();
    final timeLabel =
        showDate
            ? DateFormat('MMM d, h:mm a').format(localTime)
            : DateFormat.jm().format(localTime);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Text(
                    visit.shopName,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.inkPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SyncStatusBadge(status: visit.syncStatus),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                _OutcomePill(outcome: visit.outcome),
                const SizedBox(width: 10),
                const Icon(
                  Icons.access_time_rounded,
                  size: 14,
                  color: AppTheme.inkMuted,
                ),
                const SizedBox(width: 4),
                Text(
                  timeLabel,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.inkMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            if (visit.note.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                visit.note,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.35,
                  color: Color(0xFF2F3D3A),
                ),
              ),
            ],
            if (visit.syncStatus == SyncStatus.failed) ...<Widget>[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF5F4),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFF6D0CC)),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            visit.lastError ?? 'Sync failed — waiting to retry',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFFA50E0E),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Attempt ${visit.retryCount} • Auto-retry scheduled',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF7B3E3B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Retry'),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFA50E0E),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OutcomePill extends StatelessWidget {
  const _OutcomePill({required this.outcome});

  final VisitOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = switch (outcome) {
      VisitOutcome.orderPlaced => (
        const Color(0xFFE3F2F1),
        const Color(0xFF0B5351),
      ),
      VisitOutcome.followUp => (
        const Color(0xFFE8F0FE),
        const Color(0xFF1A56B0),
      ),
      VisitOutcome.shopClosed => (
        const Color(0xFFFFF3E0),
        const Color(0xFF9A5200),
      ),
      VisitOutcome.notInterested => (
        const Color(0xFFECEFF1),
        const Color(0xFF455A64),
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        outcome.label,
        style: TextStyle(
          color: fg,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
