import 'package:flutter/material.dart';

import '../../models/visit.dart';

/// Compact semantic pill indicating whether a visit is synced or queued.
class SyncStatusBadge extends StatelessWidget {
  const SyncStatusBadge({super.key, required this.status});

  final SyncStatus status;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg, String label, Widget icon) = switch (status) {
      SyncStatus.synced => (
        const Color(0xFFE6F4EA),
        const Color(0xFF137333),
        'Synced',
        const Icon(Icons.cloud_done_rounded, size: 15, color: Color(0xFF137333)),
      ),
      SyncStatus.syncing => (
        const Color(0xFFE8F0FE),
        const Color(0xFF1967D2),
        'Syncing',
        const SizedBox(
          width: 13,
          height: 13,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Color(0xFF1967D2),
          ),
        ),
      ),
      SyncStatus.pending => (
        const Color(0xFFFEF7E0),
        const Color(0xFFB06000),
        'Pending',
        const Icon(Icons.schedule_rounded, size: 15, color: Color(0xFFB06000)),
      ),
      SyncStatus.failed => (
        const Color(0xFFFCE8E6),
        const Color(0xFFC5221F),
        'Retry queued',
        const Icon(
          Icons.sync_problem_rounded,
          size: 15,
          color: Color(0xFFC5221F),
        ),
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          icon,
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
