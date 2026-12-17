import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/visit.dart';
import '../sync/sync_engine.dart';
import 'log_visit_screen.dart';
import 'theme.dart';
import 'widgets/visit_card.dart';

/// Screen 1: Today's logged shop visits, sync summary, search, and filters.
class TodayVisitsScreen extends StatefulWidget {
  const TodayVisitsScreen({super.key, required this.controller});

  final VisitSyncController controller;

  @override
  State<TodayVisitsScreen> createState() => _TodayVisitsScreenState();
}

enum _DateScope { today, yesterday, all }

enum _SyncFilter { all, synced, unsynced }

class _TodayVisitsScreenState extends State<TodayVisitsScreen> {
  final TextEditingController _searchController = TextEditingController();
  _DateScope _dateScope = _DateScope.today;
  String _searchQuery = '';
  _SyncFilter _syncFilter = _SyncFilter.all;
  VisitOutcome? _outcomeFilter;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _hasActiveFilters =>
      _searchQuery.trim().isNotEmpty ||
      _syncFilter != _SyncFilter.all ||
      _outcomeFilter != null;

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _syncFilter = _SyncFilter.all;
      _outcomeFilter = null;
    });
  }

  List<Visit> _applyFilters(List<Visit> visits) {
    final query = _searchQuery.trim().toLowerCase();
    return visits
        .where((visit) {
          switch (_syncFilter) {
            case _SyncFilter.all:
              break;
            case _SyncFilter.synced:
              if (visit.syncStatus != SyncStatus.synced) return false;
            case _SyncFilter.unsynced:
              if (!visit.needsSync) return false;
          }

          if (_outcomeFilter != null && visit.outcome != _outcomeFilter) {
            return false;
          }

          if (query.isNotEmpty) {
            final matchesShop = visit.shopName.toLowerCase().contains(query);
            final matchesNote = visit.note.toLowerCase().contains(query);
            final matchesOutcome = visit.outcome.label.toLowerCase().contains(
              query,
            );
            if (!matchesShop && !matchesNote && !matchesOutcome) {
              return false;
            }
          }

          return true;
        })
        .toList(growable: false);
  }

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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final scopedVisits = switch (_dateScope) {
          _DateScope.today => controller.todayVisits,
          _DateScope.yesterday => controller.yesterdayVisits,
          _DateScope.all => controller.allVisits,
        };
        final visibleVisits = _applyFilters(scopedVisits);
        final scopedSyncedCount =
            scopedVisits.where((v) => v.syncStatus == SyncStatus.synced).length;
        final scopedUnsyncedCount =
            scopedVisits.where((v) => v.needsSync).length;

        final nowLocal = controller.currentTime.toLocal();
        final (String title, String subtitle, String countLabel) =
            switch (_dateScope) {
              _DateScope.today => (
                "Today's Visits",
                DateFormat('EEEE, MMM d').format(nowLocal),
                'Logged today',
              ),
              _DateScope.yesterday => (
                "Yesterday's Visits",
                DateFormat(
                  'EEEE, MMM d',
                ).format(nowLocal.subtract(const Duration(days: 1))),
                'Yesterday',
              ),
              _DateScope.all => ('All Visits', 'All recorded days', 'Total'),
            };
        final carryOverUnsynced =
            _dateScope == _DateScope.today
                ? controller.totalUnsyncedCount - controller.unsyncedTodayCount
                : 0;

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  subtitle,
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
                countLabel: countLabel,
                scopedCount: scopedVisits.length,
                syncedCount: scopedSyncedCount,
                unsyncedCount: scopedUnsyncedCount,
                carryOverUnsynced: carryOverUnsynced,
                dateScope: _dateScope,
                onDateScopeChanged: (scope) {
                  setState(() => _dateScope = scope);
                },
              ),
              if (controller.isInitialized && scopedVisits.isNotEmpty)
                _SearchAndFilterBar(
                  searchController: _searchController,
                  searchQuery: _searchQuery,
                  syncFilter: _syncFilter,
                  outcomeFilter: _outcomeFilter,
                  onSearchChanged: (value) {
                    setState(() => _searchQuery = value);
                  },
                  onClearSearch: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                  onSyncFilterChanged: (filter) {
                    setState(() => _syncFilter = filter);
                  },
                  onOutcomeFilterChanged: (outcome) {
                    setState(() {
                      _outcomeFilter =
                          _outcomeFilter == outcome ? null : outcome;
                    });
                  },
                  onResetAll: _clearFilters,
                ),
              Expanded(
                child:
                    !controller.isInitialized
                        ? const Center(child: CircularProgressIndicator())
                        : scopedVisits.isEmpty
                        ? _EmptyState(
                          dateScope: _dateScope,
                          onLogVisit: _openLogVisitForm,
                        )
                        : visibleVisits.isEmpty
                        ? _NoMatchesState(
                          hasActiveFilters: _hasActiveFilters,
                          onClearFilters: _clearFilters,
                        )
                        : RefreshIndicator(
                          onRefresh: () => controller.syncPending(force: true),
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                            itemCount: visibleVisits.length,
                            separatorBuilder:
                                (_, __) => const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final visit = visibleVisits[index];
                              return VisitCard(
                                key: ValueKey<String>(visit.id),
                                visit: visit,
                                showDate: _dateScope != _DateScope.today,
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
    required this.countLabel,
    required this.scopedCount,
    required this.syncedCount,
    required this.unsyncedCount,
    required this.carryOverUnsynced,
    required this.dateScope,
    required this.onDateScopeChanged,
  });

  final String countLabel;
  final int scopedCount;
  final int syncedCount;
  final int unsyncedCount;
  final int carryOverUnsynced;
  final _DateScope dateScope;
  final ValueChanged<_DateScope> onDateScopeChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppTheme.cardBorder)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<_DateScope>(
              key: const Key('date_scope_selector'),
              showSelectedIcon: false,
              style: ButtonStyle(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: WidgetStateProperty.all(
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
              segments: const <ButtonSegment<_DateScope>>[
                ButtonSegment<_DateScope>(
                  value: _DateScope.today,
                  label: Text('Today'),
                ),
                ButtonSegment<_DateScope>(
                  value: _DateScope.yesterday,
                  label: Text('Yesterday'),
                ),
                ButtonSegment<_DateScope>(
                  value: _DateScope.all,
                  label: Text('All'),
                ),
              ],
              selected: <_DateScope>{dateScope},
              onSelectionChanged: (selection) {
                onDateScopeChanged(selection.first);
              },
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: _MetricTile(
                  label: countLabel,
                  value: '$scopedCount',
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
  const _EmptyState({required this.dateScope, required this.onLogVisit});

  final _DateScope dateScope;
  final VoidCallback onLogVisit;

  @override
  Widget build(BuildContext context) {
    final headline = switch (dateScope) {
      _DateScope.today => 'No visits logged today',
      _DateScope.yesterday => 'No visits logged yesterday',
      _DateScope.all => 'No visits logged yet',
    };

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
            Text(
              headline,
              style: const TextStyle(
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

class _SearchAndFilterBar extends StatelessWidget {
  const _SearchAndFilterBar({
    required this.searchController,
    required this.searchQuery,
    required this.syncFilter,
    required this.outcomeFilter,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onSyncFilterChanged,
    required this.onOutcomeFilterChanged,
    required this.onResetAll,
  });

  final TextEditingController searchController;
  final String searchQuery;
  final _SyncFilter syncFilter;
  final VisitOutcome? outcomeFilter;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final ValueChanged<_SyncFilter> onSyncFilterChanged;
  final ValueChanged<VisitOutcome> onOutcomeFilterChanged;
  final VoidCallback onResetAll;

  @override
  Widget build(BuildContext context) {
    final isAllSelected =
        syncFilter == _SyncFilter.all && outcomeFilter == null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      decoration: const BoxDecoration(
        color: AppTheme.canvas,
        border: Border(bottom: BorderSide(color: AppTheme.cardBorder)),
      ),
      child: Column(
        children: <Widget>[
          TextField(
            key: const Key('visits_search_field'),
            controller: searchController,
            onChanged: onSearchChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search shop name or note...',
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon:
                  searchQuery.isNotEmpty
                      ? IconButton(
                        key: const Key('clear_search_button'),
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: onClearSearch,
                      )
                      : null,
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: <Widget>[
                FilterChip(
                  key: const Key('filter_sync_all'),
                  label: const Text('All'),
                  selected: isAllSelected,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => onResetAll(),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  key: const Key('filter_sync_unsynced'),
                  label: const Text('Unsynced'),
                  selected: syncFilter == _SyncFilter.unsynced,
                  visualDensity: VisualDensity.compact,
                  onSelected: (selected) {
                    onSyncFilterChanged(
                      selected ? _SyncFilter.unsynced : _SyncFilter.all,
                    );
                  },
                ),
                const SizedBox(width: 6),
                FilterChip(
                  key: const Key('filter_sync_synced'),
                  label: const Text('Synced'),
                  selected: syncFilter == _SyncFilter.synced,
                  visualDensity: VisualDensity.compact,
                  onSelected: (selected) {
                    onSyncFilterChanged(
                      selected ? _SyncFilter.synced : _SyncFilter.all,
                    );
                  },
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: SizedBox(
                    height: 20,
                    child: VerticalDivider(width: 1, color: AppTheme.cardBorder),
                  ),
                ),
                ...VisitOutcome.values.map((outcome) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      key: Key('filter_outcome_${outcome.key}'),
                      label: Text(outcome.label),
                      selected: outcomeFilter == outcome,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => onOutcomeFilterChanged(outcome),
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NoMatchesState extends StatelessWidget {
  const _NoMatchesState({
    required this.hasActiveFilters,
    required this.onClearFilters,
  });

  final bool hasActiveFilters;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(
              Icons.filter_list_off_rounded,
              size: 36,
              color: AppTheme.inkMuted,
            ),
            const SizedBox(height: 12),
            const Text(
              'No matching visits',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppTheme.inkPrimary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Try a different search term or clear your active filters.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, color: AppTheme.inkMuted),
            ),
            if (hasActiveFilters) ...<Widget>[
              const SizedBox(height: 14),
              OutlinedButton(
                key: const Key('clear_filters_button'),
                onPressed: onClearFilters,
                child: const Text('Clear filters'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
