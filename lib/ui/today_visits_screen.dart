import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/visit.dart';
import '../sync/stub_sync_client.dart';
import '../sync/sync_engine.dart';
import 'log_visit_screen.dart';
import 'theme.dart';
import 'widgets/visit_card.dart';

/// Screen 1: Today's logged shop visits, sync summary, and stub network toggle.
class TodayVisitsScreen extends StatefulWidget {
  const TodayVisitsScreen({
    super.key,
    required this.controller,
    this.stubClient,
    this.onStubModeChanged,
  });

  final VisitSyncController controller;
  final StubSyncClient? stubClient;
  final ValueChanged<StubNetworkMode>? onStubModeChanged;

  @override
  State<TodayVisitsScreen> createState() => _TodayVisitsScreenState();
}

class _TodayVisitsScreenState extends State<TodayVisitsScreen> {
  Future<void> _openLogVisitForm() async {
    final savedVisit = await Navigator.of(context).push<Visit>(
      MaterialPageRoute<Visit>(
        builder: (_) => LogVisitScreen(controller: widget.controller),
      ),
    );

    if (!mounted || savedVisit == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Saved "${savedVisit.shopName}" on device'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _setStubMode(StubNetworkMode mode) {
    final stub = widget.stubClient;
    if (stub == null) return;
    setState(() {
      stub.mode = mode;
    });
    widget.onStubModeChanged?.call(mode);
    if (mode == StubNetworkMode.online) {
      unawaited(widget.controller.syncPending(force: true));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final todayVisits = controller.todayVisits;
        final dateSubtitle = DateFormat(
          'EEEE, MMM d',
        ).format(controller.currentTime.toLocal());
        final carryOverUnsynced =
            controller.totalUnsyncedCount - controller.unsyncedTodayCount;

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  "Today's Visits",
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
                Text(
                  dateSubtitle,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.inkMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            actions: <Widget>[
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: TextButton.icon(
                  key: const Key('sync_now_button'),
                  onPressed:
                      controller.isSyncing
                          ? null
                          : () => controller.syncPending(force: true),
                  icon:
                      controller.isSyncing
                          ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                          : const Icon(Icons.sync_rounded, size: 19),
                  label: Text(controller.isSyncing ? 'Syncing' : 'Sync now'),
                ),
              ),
            ],
          ),
          body: Column(
            children: <Widget>[
              _SummaryHeader(
                todayCount: todayVisits.length,
                syncedCount: controller.syncedTodayCount,
                unsyncedCount: controller.unsyncedTodayCount,
                carryOverUnsynced: carryOverUnsynced,
                stubMode: widget.stubClient?.mode,
                onModeChanged: _setStubMode,
              ),
              Expanded(
                child:
                    !controller.isInitialized
                        ? const Center(child: CircularProgressIndicator())
                        : todayVisits.isEmpty
                        ? _EmptyState(onLogVisit: _openLogVisitForm)
                        : RefreshIndicator(
                          onRefresh: () => controller.syncPending(force: true),
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                            itemCount: todayVisits.length,
                            separatorBuilder:
                                (_, __) => const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final visit = todayVisits[index];
                              return VisitCard(
                                key: ValueKey<String>(visit.id),
                                visit: visit,
                                onRetry: () => controller.retryVisit(visit.id),
                              );
                            },
                          ),
                        ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            key: const Key('log_visit_fab'),
            onPressed: _openLogVisitForm,
            icon: const Icon(Icons.add_business_rounded),
            label: const Text('Log Visit'),
          ),
        );
      },
    );
  }
}

class _SummaryHeader extends StatelessWidget {
  const _SummaryHeader({
    required this.todayCount,
    required this.syncedCount,
    required this.unsyncedCount,
    required this.carryOverUnsynced,
    required this.stubMode,
    required this.onModeChanged,
  });

  final int todayCount;
  final int syncedCount;
  final int unsyncedCount;
  final int carryOverUnsynced;
  final StubNetworkMode? stubMode;
  final ValueChanged<StubNetworkMode> onModeChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppTheme.cardBorder)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: _MetricTile(
                  label: 'Logged today',
                  value: '$todayCount',
                  valueColor: AppTheme.inkPrimary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricTile(
                  label: 'Synced',
                  value: '$syncedCount',
                  valueColor: const Color(0xFF137333),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricTile(
                  label: 'Waiting sync',
                  value: '$unsyncedCount',
                  valueColor:
                      unsyncedCount > 0
                          ? const Color(0xFFB06000)
                          : AppTheme.inkMuted,
                ),
              ),
            ],
          ),
          if (carryOverUnsynced > 0) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              '+$carryOverUnsynced earlier visit${carryOverUnsynced == 1 ? '' : 's'} still queued in background sync',
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFFB06000),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          if (stubMode != null) ...<Widget>[
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                const Text(
                  'Stub endpoint:',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.inkMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SegmentedButton<StubNetworkMode>(
                    key: const Key('network_mode_selector'),
                    showSelectedIcon: false,
                    style: ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: WidgetStateProperty.all(
                        const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    segments: const <ButtonSegment<StubNetworkMode>>[
                      ButtonSegment<StubNetworkMode>(
                        value: StubNetworkMode.online,
                        label: Text('Online'),
                      ),
                      ButtonSegment<StubNetworkMode>(
                        value: StubNetworkMode.flaky,
                        label: Text('Flaky'),
                      ),
                      ButtonSegment<StubNetworkMode>(
                        value: StubNetworkMode.offline,
                        label: Text('Offline'),
                      ),
                    ],
                    selected: <StubNetworkMode>{stubMode!},
                    onSelectionChanged: (selection) {
                      onModeChanged(selection.first);
                    },
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.canvas,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
          ),
          Text(
            label,
            style: const TextStyle(fontSize: 11.5, color: AppTheme.inkMuted),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onLogVisit});

  final VoidCallback onLogVisit;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                color: Color(0xFFEAF3F2),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.storefront_rounded,
                size: 36,
                color: AppTheme.primary,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'No visits logged today',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppTheme.inkPrimary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Record each shop visit as you go. Visits are saved on your phone immediately and sync whenever signal is back.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: AppTheme.inkMuted,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: onLogVisit,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Log your first visit'),
            ),
          ],
        ),
      ),
    );
  }
}
