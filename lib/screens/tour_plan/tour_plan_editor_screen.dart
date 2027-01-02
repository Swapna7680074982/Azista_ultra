import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../constants/app_colors.dart';
import '../../models/tour_plan_models.dart';
import '../../utilities/wavy_app_bar.dart';
import 'tour_plan_helpers.dart';
import 'tour_plan_provider.dart';

class TourPlanEditorScreen extends StatefulWidget {
  final String month;
  final String? initialDate;
  final TourPlanDayDetail? existingDay;
  final int maxOutletsPerDay;
  final int? userId;
  final String? userName;

  const TourPlanEditorScreen({
    super.key,
    required this.month,
    this.initialDate,
    this.existingDay,
    this.maxOutletsPerDay = 100,
    this.userId,
    this.userName,
  });

  @override
  State<TourPlanEditorScreen> createState() => _TourPlanEditorScreenState();
}

class _TourPlanEditorScreenState extends State<TourPlanEditorScreen> {
  static const int _maxDaysPerRequest = 62;
  static const List<String> _workTypes = ['field', 'meeting', 'training', 'leave'];

  late List<String> _selectedDates;
  late String _workType;
  String _mode = 'all';
  final TextEditingController _remarksController = TextEditingController();
  final TextEditingController _outletSearchController = TextEditingController();

  String? _selectedRegion;
  String? _selectedArea;
  String? _selectedHq;

  final List<int> _selectedBeatIds = [];
  int? _activeBeatTabId;
  bool _showBeatPicker = true;
  final Map<int, Map<int, TourPlanBeatOutlet>> _outletsByBeat = {};
  final Map<int, Set<int>> _selectedOutletIdsByBeat = {};
  final Map<int, Set<int>> _visitedLockedIdsByBeat = {};
  final Map<int, String> _searchByBeat = {};
  String _outletSearch = '';

  @override
  void initState() {
    super.initState();

    final existing = widget.existingDay;
    _workType = existing?.workType ?? 'field';
    _remarksController.text = existing?.remarks ?? '';

    if (widget.initialDate != null) {
      _selectedDates = [widget.initialDate!];
    } else if (existing != null && existing.date.isNotEmpty) {
      _selectedDates = [existing.date];
    } else {
      _selectedDates = [];
    }

    if (existing != null) {
      if (existing.beatId != null) {
        final beatId = existing.beatId!;
        _selectedBeatIds.add(beatId);
        _activeBeatTabId = beatId;
        _showBeatPicker = false;
        final selectedSet = _selectedOutletIdsByBeat.putIfAbsent(beatId, () => <int>{});
        final lockedSet = _visitedLockedIdsByBeat.putIfAbsent(beatId, () => <int>{});
        for (final o in existing.outlets) {
          selectedSet.add(o.outletId);
          if (o.isVisited) {
            lockedSet.add(o.outletId);
          }
        }
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final provider = context.read<TourPlanProvider>();
      provider.clearOutletsCache();
      await provider.fetchBeats(userId: widget.userId, force: true);
      if (!mounted) return;
      if (_selectedBeatIds.isNotEmpty && _workType == 'field') {
        await _loadOutletsForSelectedBeats(preserveSelection: true);
      }
    });
  }

  @override
  void dispose() {
    _remarksController.dispose();
    _outletSearchController.dispose();
    super.dispose();
  }

  String? get _singleDateForOutlets =>
      _selectedDates.length == 1 ? _selectedDates.first : null;

  int? get _effectiveActiveBeatId {
    if (_selectedBeatIds.isEmpty) return null;
    if (_activeBeatTabId != null && _selectedBeatIds.contains(_activeBeatTabId)) {
      return _activeBeatTabId;
    }
    return _selectedBeatIds.first;
  }

  TourPlanBeat? _beatById(TourPlanProvider provider, int beatId) {
    for (final b in provider.beats) {
      if (b.beatId == beatId) return b;
    }
    return null;
  }

  String _beatLabel(TourPlanProvider provider, int beatId) {
    final beat = _beatById(provider, beatId);
    if (beat != null) return beat.beatName;
    if (widget.existingDay?.beatId == beatId && widget.existingDay?.beatName != null) {
      return widget.existingDay!.beatName!;
    }
    return 'Beat #$beatId';
  }

  Set<int> _selectedIdsForBeat(int beatId) =>
      _selectedOutletIdsByBeat[beatId] ?? const <int>{};

  Set<int> _visitedIdsForBeat(int beatId) =>
      _visitedLockedIdsByBeat[beatId] ?? const <int>{};

  bool _isBeatLocked(int beatId) => _visitedIdsForBeat(beatId).isNotEmpty;

  Set<int> get _allSelectedOutletIds {
    final all = <int>{};
    for (final beatId in _selectedBeatIds) {
      all.addAll(_selectedIdsForBeat(beatId));
    }
    return all;
  }

  List<int> get _beatIdsWithSelections =>
      _selectedBeatIds.where((id) => _selectedIdsForBeat(id).isNotEmpty).toList();

  Future<void> _loadOutletsForBeat(
    int beatId, {
    bool preserveSelection = false,
  }) async {
    final provider = context.read<TourPlanProvider>();
    final outlets = await provider.fetchOutletsForBeat(
      beatId: beatId,
      date: _singleDateForOutlets,
      month: widget.month,
      userId: widget.userId,
      force: true,
    );
    if (!mounted || !_selectedBeatIds.contains(beatId)) return;

    setState(() {
      final previousSelected = Set<int>.from(_selectedIdsForBeat(beatId));
      final outletMap = <int, TourPlanBeatOutlet>{};
      final nextSelected = <int>{};
      final nextLocked = <int>{};

      for (final o in outlets) {
        outletMap[o.outletId] = o;
        final keepPrevious = preserveSelection &&
            previousSelected.contains(o.outletId) &&
            (o.canPlan || o.inDay || o.visited);
        if (keepPrevious || o.inDay || o.visited) {
          nextSelected.add(o.outletId);
        }
        if (o.visited) {
          nextLocked.add(o.outletId);
        }
      }

      _outletsByBeat[beatId] = outletMap;
      _selectedOutletIdsByBeat[beatId] = nextSelected;
      _visitedLockedIdsByBeat[beatId] = nextLocked;
    });
  }

  Future<void> _loadOutletsForSelectedBeats({bool preserveSelection = false}) async {
    await Future.wait(
      _selectedBeatIds
          .toList()
          .map((id) => _loadOutletsForBeat(id, preserveSelection: preserveSelection)),
    );
  }

  void _setActiveBeatTab(int beatId) {
    if (!_selectedBeatIds.contains(beatId)) return;
    final current = _effectiveActiveBeatId;
    if (current != null) {
      _searchByBeat[current] = _outletSearch;
    }
    final nextSearch = _searchByBeat[beatId] ?? '';
    _outletSearchController.value = TextEditingValue(
      text: nextSearch,
      selection: TextSelection.collapsed(offset: nextSearch.length),
    );
    setState(() {
      _activeBeatTabId = beatId;
      _outletSearch = nextSearch;
    });
  }

  Future<void> _toggleBeat(TourPlanBeat beat) async {
    final beatId = beat.beatId;
    final isSelected = _selectedBeatIds.contains(beatId);

    if (isSelected) {
      _removeBeat(beatId);
      return;
    }

    final current = _effectiveActiveBeatId;
    if (current != null) {
      _searchByBeat[current] = _outletSearch;
    }
    _outletSearchController.clear();
    setState(() {
      _selectedBeatIds.add(beatId);
      _activeBeatTabId = beatId;
      _outletSearch = '';
      _searchByBeat[beatId] = '';
    });
    await _loadOutletsForBeat(beatId);
  }

  void _removeBeat(int beatId) {
    if (_isBeatLocked(beatId)) {
      TourPlanHelpers.showMessage(
        context,
        'Cannot remove route because visited outlets exist for this day.',
        isError: true,
      );
      return;
    }

    setState(() {
      _selectedBeatIds.remove(beatId);
      _outletsByBeat.remove(beatId);
      _selectedOutletIdsByBeat.remove(beatId);
      _visitedLockedIdsByBeat.remove(beatId);
      _searchByBeat.remove(beatId);

      if (_selectedBeatIds.isEmpty) {
        _activeBeatTabId = null;
        _showBeatPicker = true;
        _outletSearch = '';
        _outletSearchController.clear();
      } else if (_activeBeatTabId == beatId) {
        final nextId = _selectedBeatIds.first;
        _activeBeatTabId = nextId;
        final nextSearch = _searchByBeat[nextId] ?? '';
        _outletSearch = nextSearch;
        _outletSearchController.value = TextEditingValue(
          text: nextSearch,
          selection: TextSelection.collapsed(offset: nextSearch.length),
        );
      }
    });
  }

  Future<void> _openMultiDatePicker() async {
    final monthStart = TourPlanProvider.parseMonth(widget.month);
    final daysInMonth = DateTime(monthStart.year, monthStart.month + 1, 0).day;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tempSelected = Set<String>.from(_selectedDates);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final startOffset = monthStart.weekday % 7;
          final rows = ((startOffset + daysInMonth) / 7).ceil();
          const weekdays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

          return Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            TourPlanHelpers.formatMonthLabel(widget.month),
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          if (_workType == 'field')
                            Text(
                              'Sundays & past dates disabled',
                              style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                            ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => setSheetState(tempSelected.clear),
                      child: const Text('Clear'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: List.generate(7, (i) {
                    return Expanded(
                      child: Center(
                        child: Text(
                          weekdays[i],
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: i == 0 ? AppColors.primary : Colors.grey.shade600,
                          ),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 8),
                for (int r = 0; r < rows; r++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: List.generate(7, (c) {
                        final dayNum = r * 7 + c - startOffset + 1;
                        if (dayNum < 1 || dayNum > daysInMonth) {
                          return const Expanded(child: SizedBox(height: 42));
                        }
                        final date = DateTime(monthStart.year, monthStart.month, dayNum);
                        final dateStr = TourPlanProvider.formatDate(date);
                        final isPast = date.isBefore(today);
                        final isSunday = date.weekday == DateTime.sunday;
                        final disabled = isPast || (_workType == 'field' && isSunday);
                        final selected = tempSelected.contains(dateStr);

                        return Expanded(
                          child: GestureDetector(
                            onTap: disabled
                                ? null
                                : () {
                                    setSheetState(() {
                                      if (selected) {
                                        tempSelected.remove(dateStr);
                                      } else if (tempSelected.length < _maxDaysPerRequest) {
                                        tempSelected.add(dateStr);
                                      }
                                    });
                                  },
                            child: Container(
                              height: 40,
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              decoration: BoxDecoration(
                                gradient: selected
                                    ? const LinearGradient(
                                        colors: [AppColors.primary, AppColors.button],
                                      )
                                    : null,
                                color: selected
                                    ? null
                                    : disabled
                                        ? Colors.grey.shade100
                                        : Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: selected
                                      ? AppColors.button
                                      : disabled
                                          ? Colors.grey.shade200
                                          : Colors.grey.shade300,
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  '$dayNum',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                                    color: selected
                                        ? Colors.white
                                        : disabled
                                            ? Colors.grey.shade400
                                            : (isSunday ? AppColors.primary : AppColors.black),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      final sorted = tempSelected.toList()..sort();
                      Navigator.pop(ctx);
                      final prevSingle = _singleDateForOutlets;
                      setState(() => _selectedDates = sorted);
                      if (_workType == 'field' &&
                          _selectedBeatIds.isNotEmpty &&
                          prevSingle != _singleDateForOutlets) {
                        _loadOutletsForSelectedBeats(preserveSelection: true);
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.button,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(
                      'Confirm (${tempSelected.length} day${tempSelected.length == 1 ? '' : 's'})',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  List<TourPlanBeatOutlet> _filteredOutletsForBeat(int beatId) {
    final q = _outletSearch.trim().toLowerCase();
    final map = _outletsByBeat[beatId] ?? const <int, TourPlanBeatOutlet>{};
    final list = map.values.toList()
      ..sort((a, b) {
        if (a.visited != b.visited) return a.visited ? -1 : 1;
        if (a.inDay != b.inDay) return a.inDay ? -1 : 1;
        return a.outletName.toLowerCase().compareTo(b.outletName.toLowerCase());
      });
    if (q.isEmpty) return list;
    return list.where((o) {
      return o.outletName.toLowerCase().contains(q) ||
          (o.category?.toLowerCase().contains(q) ?? false) ||
          (o.address?.toLowerCase().contains(q) ?? false);
    }).toList();
  }

  List<TourPlanBeatOutlet> _selectedOutletsForBeat(int beatId) {
    final map = _outletsByBeat[beatId] ?? const <int, TourPlanBeatOutlet>{};
    final selected = _selectedIdsForBeat(beatId);
    final list = selected
        .map((id) => map[id])
        .whereType<TourPlanBeatOutlet>()
        .toList()
      ..sort((a, b) => a.outletName.toLowerCase().compareTo(b.outletName.toLowerCase()));
    return list;
  }

  int get _effectiveLimit => _mode == 'all'
      ? widget.maxOutletsPerDay
      : widget.maxOutletsPerDay * (_selectedDates.isEmpty ? 1 : _selectedDates.length);

  void _toggleOutlet(int beatId, TourPlanBeatOutlet outlet) {
    if (outlet.visited) return;
    final beatSelected = _selectedOutletIdsByBeat.putIfAbsent(beatId, () => <int>{});
    final selected = beatSelected.contains(outlet.outletId);
    if (!selected && !outlet.canPlan && !outlet.inDay) return;

    final alreadySelectedGlobally = _allSelectedOutletIds.contains(outlet.outletId);
    if (!selected && !alreadySelectedGlobally && _allSelectedOutletIds.length >= _effectiveLimit) {
      TourPlanHelpers.showMessage(
        context,
        'Max $_effectiveLimit outlets allowed.',
        isError: true,
      );
      return;
    }

    setState(() {
      if (selected) {
        beatSelected.remove(outlet.outletId);
      } else {
        beatSelected.add(outlet.outletId);
      }
    });
  }

  void _selectAllEligibleForActiveBeat() {
    final activeBeatId = _effectiveActiveBeatId;
    if (activeBeatId == null) return;
    final beatSelected = _selectedOutletIdsByBeat.putIfAbsent(activeBeatId, () => <int>{});
    final allSelected = _allSelectedOutletIds;
    setState(() {
      for (final o in _filteredOutletsForBeat(activeBeatId)) {
        if (!o.canPlan && !o.inDay && !o.visited) continue;
        final isNewGlobal = !allSelected.contains(o.outletId);
        if (isNewGlobal && allSelected.length >= _effectiveLimit) break;
        beatSelected.add(o.outletId);
        allSelected.add(o.outletId);
      }
    });
  }

  void _clearUnvisitedForActiveBeat() {
    final activeBeatId = _effectiveActiveBeatId;
    if (activeBeatId == null) return;
    final beatSelected = _selectedOutletIdsByBeat[activeBeatId];
    if (beatSelected == null) return;
    final locked = _visitedIdsForBeat(activeBeatId);
    setState(() {
      beatSelected.removeWhere((id) => !locked.contains(id));
    });
  }

  Future<bool> _showSavePreviewSheet() async {
    final provider = context.read<TourPlanProvider>();
    final previewBeatIds = _beatIdsWithSelections;
    final emptyBeatIds =
        _selectedBeatIds.where((id) => _selectedIdsForBeat(id).isEmpty).toList();
    int activePreviewBeatId =
        previewBeatIds.isNotEmpty ? previewBeatIds.first : 0;
    final remarks = _remarksController.text.trim();
    final wtColor = TourPlanHelpers.workTypeColor(_workType);
    final totalUniqueOutlets = _allSelectedOutletIds.length;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final activeBeat =
              previewBeatIds.isNotEmpty ? _beatById(provider, activePreviewBeatId) : null;
          final activeBeatName =
              previewBeatIds.isNotEmpty ? _beatLabel(provider, activePreviewBeatId) : '';
          final activeBeatMeta = [
            if (activeBeat != null && activeBeat.region.isNotEmpty) activeBeat.region,
            if (activeBeat != null && activeBeat.area.isNotEmpty) activeBeat.area,
            if (activeBeat != null && activeBeat.hq.isNotEmpty) activeBeat.hq,
          ].join(' • ');
          final activeOutlets = previewBeatIds.isNotEmpty
              ? _selectedOutletsForBeat(activePreviewBeatId)
              : const <TourPlanBeatOutlet>[];

          return DraggableScrollableSheet(
            initialChildSize: _workType == 'field' ? 0.72 : 0.45,
            minChildSize: 0.35,
            maxChildSize: 0.92,
            expand: false,
            builder: (ctx, scrollController) => Container(
              decoration: const BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                children: [
                  Container(
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                    ),
                    padding: const EdgeInsets.fromLTRB(16, 10, 8, 12),
                    child: Column(
                      children: [
                        Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade300,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppColors.button.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.preview_rounded,
                                color: AppColors.button,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Plan Preview',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.black,
                                    ),
                                  ),
                                  Text(
                                    'Review each route tab before saving',
                                    style: TextStyle(fontSize: 11.5, color: Colors.grey),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () => Navigator.pop(ctx, false),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
                      children: [
                        Container(
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  _miniChip(
                                    TourPlanHelpers.workTypeLabel(_workType),
                                    wtColor,
                                    TourPlanHelpers.workTypeIcon(_workType),
                                  ),
                                  _miniChip(
                                    '${_selectedDates.length} day${_selectedDates.length == 1 ? '' : 's'}',
                                    const Color(0xFF1565C0),
                                    Icons.calendar_today_rounded,
                                  ),
                                  if (_workType == 'field')
                                    _miniChip(
                                      '${previewBeatIds.length} route${previewBeatIds.length == 1 ? '' : 's'} • $totalUniqueOutlets outlet${totalUniqueOutlets == 1 ? '' : 's'}',
                                      AppColors.green,
                                      Icons.storefront_rounded,
                                    ),
                                  if (_selectedDates.length > 1 && _workType == 'field')
                                    _miniChip(
                                      _mode == 'all' ? 'Same/day' : 'Split',
                                      Colors.deepPurple,
                                      Icons.alt_route_rounded,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: _selectedDates
                                    .map(
                                      (d) => Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.button.withValues(alpha: 0.08),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          TourPlanHelpers.formatShortDate(d),
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.button,
                                          ),
                                        ),
                                      ),
                                    )
                                    .toList(),
                              ),
                              if (remarks.isNotEmpty) ...[
                                const Divider(height: 20),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(Icons.notes_rounded, size: 16, color: Colors.grey.shade600),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        remarks,
                                        style: TextStyle(fontSize: 12.5, color: Colors.grey.shade800),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (_workType == 'field' && emptyBeatIds.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.amber.shade50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.amber.shade300),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.info_outline_rounded, size: 16, color: Colors.orange.shade800),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Skipped (0 outlets): ${emptyBeatIds.map((id) => _beatLabel(provider, id)).join(', ')}',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: Colors.orange.shade900,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (_workType == 'field' && previewBeatIds.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          _buildBeatTabStrip(
                            provider: provider,
                            beatIds: previewBeatIds,
                            activeBeatId: activePreviewBeatId,
                            countLabelBuilder: (id) => '${_selectedOutletsForBeat(id).length}',
                            onTabSelected: (id) => setSheetState(() => activePreviewBeatId = id),
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                            decoration: BoxDecoration(
                              color: AppColors.button.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppColors.button.withValues(alpha: 0.2)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.route_rounded, size: 16, color: AppColors.button),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        activeBeatName,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.black,
                                        ),
                                      ),
                                      if (activeBeatMeta.isNotEmpty)
                                        Text(
                                          activeBeatMeta,
                                          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                        ),
                                    ],
                                  ),
                                ),
                                Text(
                                  '${activeOutlets.length} outlet${activeOutlets.length == 1 ? '' : 's'}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.button,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          ...activeOutlets.asMap().entries.map((entry) {
                            final idx = entry.key + 1;
                            final o = entry.value;
                            return Container(
                              margin: const EdgeInsets.only(bottom: 7),
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.grey.shade200),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 24,
                                    height: 24,
                                    decoration: BoxDecoration(
                                      color: AppColors.button.withValues(alpha: 0.1),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Center(
                                      child: Text(
                                        '$idx',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.button,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          o.outletName,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.black,
                                          ),
                                        ),
                                        if (o.category != null) ...[
                                          const SizedBox(height: 3),
                                          Text(
                                            o.category!,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: AppColors.button,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                        if (o.address != null) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            o.address!,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                      ],
                    ),
                  ),
                  SafeArea(
                    top: false,
                    child: Container(
                      color: Colors.white,
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.grey.shade800,
                                side: BorderSide(color: Colors.grey.shade300),
                                padding: const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text('Edit', style: TextStyle(fontWeight: FontWeight.bold)),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton.icon(
                              onPressed: () => Navigator.pop(ctx, true),
                              icon: const Icon(Icons.check_rounded, size: 18),
                              label: const Text(
                                'CONFIRM & SAVE',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.green,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    return confirmed == true;
  }

  Future<void> _save() async {
    if (_selectedDates.isEmpty) {
      TourPlanHelpers.showMessage(context, 'Select at least one date.', isError: true);
      return;
    }
    final allSelected = _allSelectedOutletIds;
    final beatIdsToSave = _beatIdsWithSelections;

    if (_workType == 'field') {
      if (_selectedBeatIds.isEmpty) {
        TourPlanHelpers.showMessage(context, 'Select at least one route / beat.', isError: true);
        return;
      }
      if (allSelected.isEmpty || beatIdsToSave.isEmpty) {
        TourPlanHelpers.showMessage(context, 'Select at least one outlet.', isError: true);
        return;
      }
      if (_mode == 'all' && allSelected.length > widget.maxOutletsPerDay) {
        TourPlanHelpers.showMessage(
          context,
          'Max ${widget.maxOutletsPerDay} outlets per day.',
          isError: true,
        );
        return;
      }
    }

    final confirmed = await _showSavePreviewSheet();
    if (!confirmed || !mounted) return;

    final outletIdsToSave = _workType == 'field' ? allSelected.toList() : null;

    final res = await context.read<TourPlanProvider>().saveDays(
          dates: _selectedDates,
          workType: _workType,
          beatIds: _workType == 'field' ? beatIdsToSave : null,
          outletIds: outletIdsToSave,
          mode: _selectedDates.length > 1 ? _mode : 'all',
          remarks: _remarksController.text.trim(),
          userId: widget.userId,
        );

    if (!mounted) return;

    if (res.status && res.failed == 0 && res.results.every((r) => r.warnings.isEmpty)) {
      TourPlanHelpers.showMessage(context, res.message);
      Navigator.pop(context, true);
      return;
    }

    if (res.failed > 0 || res.results.any((r) => r.warnings.isNotEmpty)) {
      await TourPlanHelpers.showSaveResultDialog(context, res);
      if (!mounted) return;
      if (res.saved > 0) Navigator.pop(context, true);
    } else {
      TourPlanHelpers.showMessage(context, res.message, isError: !res.status);
      if (res.status) Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.existingDay != null ? 'EDIT PLAN' : 'ADD PLAN';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: WavyAppBar(
        title: title,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Consumer<TourPlanProvider>(
        builder: (context, provider, _) {
          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
                  children: [
                    _buildDatesCard(),
                    const SizedBox(height: 12),
                    _buildWorkTypeCard(),
                    if (_selectedDates.length > 1 && _workType == 'field') ...[
                      const SizedBox(height: 12),
                      _buildModeCard(),
                    ],
                    if (_workType == 'field') ...[
                      const SizedBox(height: 12),
                      _buildBeatsCard(provider),
                      const SizedBox(height: 12),
                      _buildOutletsCard(provider),
                    ],
                    const SizedBox(height: 12),
                    _card(
                      icon: Icons.notes_rounded,
                      title: 'Remarks',
                      child: TextField(
                        controller: _remarksController,
                        decoration: InputDecoration(
                          hintText: 'Optional note',
                          filled: true,
                          fillColor: Colors.grey.shade50,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: Colors.grey.shade300),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: Colors.grey.shade200),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _buildSaveFooter(provider.isSubmitting),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDatesCard() {
    return _card(
      icon: Icons.calendar_month_rounded,
      title: 'Dates (${_selectedDates.length}/$_maxDaysPerRequest)',
      trailing: TextButton.icon(
        onPressed: _openMultiDatePicker,
        icon: const Icon(Icons.edit_calendar_rounded, size: 16),
        label: Text(_selectedDates.isEmpty ? 'Select' : 'Change'),
        style: TextButton.styleFrom(
          foregroundColor: AppColors.button,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      child: _selectedDates.isEmpty
          ? InkWell(
              onTap: _openMultiDatePicker,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                decoration: BoxDecoration(
                  color: AppColors.button.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.button.withValues(alpha: 0.22)),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add_circle_outline_rounded, size: 18, color: AppColors.button),
                    SizedBox(width: 6),
                    Text(
                      'Pick one or more dates',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.button,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _selectedDates
                  .map(
                    (d) => Chip(
                      label: Text(
                        TourPlanHelpers.formatShortDate(d),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.button,
                        ),
                      ),
                      deleteIcon: const Icon(Icons.close_rounded, size: 14, color: AppColors.button),
                      onDeleted: () {
                        final prevSingle = _singleDateForOutlets;
                        setState(() => _selectedDates.remove(d));
                        if (_workType == 'field' &&
                            _selectedBeatIds.isNotEmpty &&
                            prevSingle != _singleDateForOutlets) {
                          _loadOutletsForSelectedBeats(preserveSelection: true);
                        }
                      },
                      visualDensity: VisualDensity.compact,
                      backgroundColor: AppColors.button.withValues(alpha: 0.09),
                      side: BorderSide(color: AppColors.button.withValues(alpha: 0.2)),
                    ),
                  )
                  .toList(),
            ),
    );
  }

  Widget _buildWorkTypeCard() {
    return _card(
      icon: Icons.work_outline_rounded,
      title: 'Work Type',
      child: Row(
        children: _workTypes.map((wt) {
          final selected = _workType == wt;
          final color = TourPlanHelpers.workTypeColor(wt);
          final label = TourPlanHelpers.workTypeLabel(wt).replaceAll(' Work', '');
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: wt == _workTypes.last ? 0 : 6),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  setState(() {
                    _workType = wt;
                    if (wt == 'field') {
                      _selectedDates.removeWhere((d) {
                        final dt = DateTime.tryParse(d);
                        return dt != null && dt.weekday == DateTime.sunday;
                      });
                    }
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: selected ? color : color.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: selected ? color : color.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        TourPlanHelpers.workTypeIcon(wt),
                        size: 18,
                        color: selected ? Colors.white : color,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: selected ? Colors.white : color,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildModeCard() {
    return _card(
      icon: Icons.alt_route_rounded,
      title: 'Distribution',
      child: Row(
        children: [
          Expanded(child: _modeTile('all', 'Same for all dates')),
          const SizedBox(width: 8),
          Expanded(child: _modeTile('split', 'Split across dates')),
        ],
      ),
    );
  }

  Widget _modeTile(String value, String label) {
    final selected = _mode == value;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => setState(() => _mode = value),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.button.withValues(alpha: 0.12) : Colors.grey.shade50,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.button : Colors.grey.shade300,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: selected ? AppColors.button : Colors.grey.shade700,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBeatsCard(TourPlanProvider provider) {
    final regions = provider.beatRegions;
    final areas = provider.areasForRegion(_selectedRegion);
    final hqs = provider.hqsForFilter(region: _selectedRegion, area: _selectedArea);
    final beats = provider.beatsForFilter(
      region: _selectedRegion,
      area: _selectedArea,
      hq: _selectedHq,
    );
    final showFilters = regions.length > 1 || areas.length > 1 || hqs.length > 1;
    final hasSelection = _selectedBeatIds.isNotEmpty;
    final showPicker = !hasSelection || _showBeatPicker;

    return _card(
      icon: Icons.route_rounded,
      title: 'Routes / Beats (${_selectedBeatIds.length} selected)',
      trailing: hasSelection
          ? TextButton(
              onPressed: () => setState(() => _showBeatPicker = !_showBeatPicker),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.button,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                _showBeatPicker ? 'Done' : 'Add / Edit',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
            )
          : null,
      child: provider.isBeatsLoading
          ? const Center(child: Padding(padding: EdgeInsets.all(14), child: CircularProgressIndicator()))
          : provider.beatsError != null
              ? Row(
                  children: [
                    Expanded(child: Text(provider.beatsError!, style: const TextStyle(fontSize: 12))),
                    TextButton(
                      onPressed: () => provider.fetchBeats(userId: widget.userId, force: true),
                      child: const Text('Retry'),
                    ),
                  ],
                )
              : !showPicker
                  ? Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: _selectedBeatIds.map((beatId) {
                        final locked = _isBeatLocked(beatId);
                        final selectedCount = _selectedIdsForBeat(beatId).length;
                        final totalCount = _outletsByBeat[beatId]?.length ??
                            (_beatById(provider, beatId)?.outletCount ?? 0);
                        return InputChip(
                          label: Text('${_beatLabel(provider, beatId)} ($selectedCount/$totalCount)'),
                          selected: _effectiveActiveBeatId == beatId,
                          selectedColor: AppColors.button,
                          backgroundColor: AppColors.button.withValues(alpha: 0.08),
                          checkmarkColor: Colors.white,
                          deleteIconColor: _effectiveActiveBeatId == beatId
                              ? Colors.white
                              : Colors.grey.shade700,
                          onDeleted: locked ? null : () => _removeBeat(beatId),
                          onPressed: () => _setActiveBeatTab(beatId),
                          side: BorderSide(
                            color: _effectiveActiveBeatId == beatId
                                ? AppColors.button
                                : AppColors.button.withValues(alpha: 0.25),
                          ),
                          visualDensity: VisualDensity.compact,
                          labelStyle: TextStyle(
                            fontSize: 12,
                            color: _effectiveActiveBeatId == beatId
                                ? Colors.white
                                : AppColors.button,
                            fontWeight: FontWeight.bold,
                          ),
                        );
                      }).toList(),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (showFilters) ...[
                          Row(
                            children: [
                              if (regions.length > 1)
                                Expanded(
                                  child: _dropdown('Region', _selectedRegion, regions, (v) {
                                    setState(() {
                                      _selectedRegion = v;
                                      _selectedArea = null;
                                      _selectedHq = null;
                                    });
                                  }),
                                ),
                              if (regions.length > 1 && areas.length > 1) const SizedBox(width: 8),
                              if (areas.length > 1)
                                Expanded(
                                  child: _dropdown('Area', _selectedArea, areas, (v) {
                                    setState(() {
                                      _selectedArea = v;
                                      _selectedHq = null;
                                    });
                                  }),
                                ),
                            ],
                          ),
                          if (hqs.length > 1) ...[
                            const SizedBox(height: 8),
                            _dropdown('HQ', _selectedHq, hqs, (v) => setState(() => _selectedHq = v)),
                          ],
                          const SizedBox(height: 10),
                        ],
                        if (beats.isEmpty)
                          Text('No beats found.', style: TextStyle(fontSize: 12, color: Colors.grey.shade600))
                        else
                          Wrap(
                            spacing: 7,
                            runSpacing: 7,
                            children: beats.map((b) {
                              final selected = _selectedBeatIds.contains(b.beatId);
                              return FilterChip(
                                label: Text('${b.beatName} • ${b.outletCount}'),
                                selected: selected,
                                selectedColor: AppColors.button,
                                checkmarkColor: Colors.white,
                                backgroundColor: Colors.grey.shade100,
                                side: BorderSide(
                                  color: selected ? AppColors.button : Colors.grey.shade200,
                                ),
                                visualDensity: VisualDensity.compact,
                                labelStyle: TextStyle(
                                  fontSize: 12,
                                  color: selected ? Colors.white : AppColors.black,
                                  fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                                ),
                                onSelected: (_) => _toggleBeat(b),
                              );
                            }).toList(),
                          ),
                      ],
                    ),
    );
  }

  Widget _buildBeatTabStrip({
    required TourPlanProvider provider,
    required List<int> beatIds,
    required int activeBeatId,
    required String Function(int beatId) countLabelBuilder,
    required ValueChanged<int> onTabSelected,
  }) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: beatIds.map((beatId) {
            final isActive = beatId == activeBeatId;
            return Padding(
              padding: const EdgeInsets.only(right: 6),
              child: InkWell(
                borderRadius: BorderRadius.circular(9),
                onTap: () => onTabSelected(beatId),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: isActive ? AppColors.button : Colors.white,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: isActive ? AppColors.button : Colors.grey.shade300,
                    ),
                    boxShadow: isActive
                        ? [
                            BoxShadow(
                              color: AppColors.button.withValues(alpha: 0.25),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _beatLabel(provider, beatId),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isActive ? Colors.white : AppColors.black,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: isActive
                              ? Colors.white.withValues(alpha: 0.22)
                              : AppColors.button.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          countLabelBuilder(beatId),
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: isActive ? Colors.white : AppColors.button,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _dropdown(
    String label,
    String? value,
    List<String> items,
    ValueChanged<String?> onChanged,
  ) {
    final safeValue = (value != null && items.contains(value)) ? value : null;
    return DropdownButtonFormField<String>(
      key: ValueKey('$label:${safeValue ?? ''}'),
      initialValue: safeValue,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        filled: true,
        fillColor: Colors.grey.shade50,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
      items: [
        DropdownMenuItem<String>(value: null, child: Text('All $label', style: const TextStyle(fontSize: 12))),
        ...items.map(
          (i) => DropdownMenuItem<String>(
            value: i,
            child: Text(i, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
          ),
        ),
      ],
      onChanged: onChanged,
    );
  }

  Widget _buildOutletsCard(TourPlanProvider provider) {
    final activeBeatId = _effectiveActiveBeatId;
    final outlets = activeBeatId != null
        ? _filteredOutletsForBeat(activeBeatId)
        : const <TourPlanBeatOutlet>[];
    final isLoading =
        activeBeatId != null && provider.loadingBeatIds.contains(activeBeatId);
    final totalSelected = _allSelectedOutletIds.length;
    final maxCap = _mode == 'all' ? widget.maxOutletsPerDay : _effectiveLimit;

    return _card(
      icon: Icons.storefront_rounded,
      title: 'Outlets ($totalSelected/$maxCap)',
      trailing: activeBeatId != null
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  onPressed: _selectAllEligibleForActiveBeat,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.green,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Select All', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                ),
                TextButton(
                  onPressed: _clearUnvisitedForActiveBeat,
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.red.shade700,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Clear', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                ),
              ],
            )
          : null,
      child: activeBeatId == null
          ? Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 20),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Icon(Icons.store_mall_directory_outlined, size: 28, color: Colors.grey.shade400),
                  const SizedBox(height: 6),
                  Text(
                    'Select one or more routes / beats above to view outlets',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildBeatTabStrip(
                  provider: provider,
                  beatIds: _selectedBeatIds,
                  activeBeatId: activeBeatId,
                  countLabelBuilder: (id) {
                    final sel = _selectedIdsForBeat(id).length;
                    final tot = _outletsByBeat[id]?.length ??
                        (_beatById(provider, id)?.outletCount ?? 0);
                    return '$sel/$tot';
                  },
                  onTabSelected: _setActiveBeatTab,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _outletSearchController,
                  decoration: InputDecoration(
                    hintText: 'Search in ${_beatLabel(provider, activeBeatId)}...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 19),
                    suffixIcon: _outletSearch.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 17),
                            onPressed: () {
                              _outletSearchController.clear();
                              setState(() {
                                _outletSearch = '';
                                _searchByBeat[activeBeatId] = '';
                              });
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: Colors.grey.shade50,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade200),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade200),
                    ),
                  ),
                  onChanged: (v) => setState(() {
                    _outletSearch = v;
                    _searchByBeat[activeBeatId] = v;
                  }),
                ),
                const SizedBox(height: 10),
                if (isLoading)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (outlets.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: Text(
                        'No outlets found for ${_beatLabel(provider, activeBeatId)}.',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                      ),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 400),
                    child: ListView.builder(
                      key: ValueKey('outlets_tab_$activeBeatId'),
                      shrinkWrap: true,
                      itemCount: outlets.length,
                      itemBuilder: (context, index) =>
                          _buildOutletItem(activeBeatId, outlets[index]),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _buildOutletItem(int beatId, TourPlanBeatOutlet o) {
    final checked = _selectedIdsForBeat(beatId).contains(o.outletId);
    final locked = o.visited;
    final limitHit = !o.canPlan && !o.inDay && !o.visited;
    final disabled = locked || limitHit;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: disabled ? null : () => _toggleOutlet(beatId, o),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(6, 10, 10, 10),
        decoration: BoxDecoration(
          color: checked
              ? (locked
                  ? AppColors.green.withValues(alpha: 0.06)
                  : AppColors.button.withValues(alpha: 0.05))
              : (limitHit ? Colors.grey.shade100 : Colors.grey.shade50),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: checked
                ? (locked
                    ? AppColors.green.withValues(alpha: 0.4)
                    : AppColors.button.withValues(alpha: 0.35))
                : Colors.grey.shade200,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: checked,
              onChanged: disabled ? null : (_) => _toggleOutlet(beatId, o),
              activeColor: locked ? AppColors.green : AppColors.button,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          o.outletName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            color: limitHit ? Colors.grey.shade500 : AppColors.black,
                          ),
                        ),
                      ),
                      if (locked)
                        _miniChip('Visited', AppColors.green, Icons.check_circle_outline)
                      else if (limitHit)
                        _miniChip('2/mo limit', Colors.red.shade700, Icons.block_rounded),
                    ],
                  ),
                  if (o.category != null) ...[
                    const SizedBox(height: 4),
                    _miniChip(o.category!, AppColors.button, Icons.local_offer_outlined),
                  ],
                  if (o.address != null) ...[
                    const SizedBox(height: 5),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.place_outlined, size: 13, color: Colors.grey.shade500),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            o.address!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (o.plannedDays.isNotEmpty || o.lastVisit != null) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (o.plannedDays.isNotEmpty)
                          _miniChip(
                            'Already planned: ${o.plannedDays.map(TourPlanHelpers.formatDayNumber).join(', ')}',
                            Colors.orange.shade800,
                            Icons.event_repeat_rounded,
                          ),
                        if (o.lastVisit != null)
                          _miniChip(
                            'Last visit: ${_formatLastVisit(o.lastVisit!)}',
                            const Color(0xFF1565C0),
                            Icons.history_rounded,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniChip(String text, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 3),
          Text(
            text,
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color),
          ),
        ],
      ),
    );
  }

  Widget _buildSaveFooter(bool isSubmitting) {
    final daysCount = _selectedDates.length;
    final outletsCount = _allSelectedOutletIds.length;
    final routesCount = _beatIdsWithSelections.length;

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: AppColors.black.withValues(alpha: 0.07),
              blurRadius: 10,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: Row(
          children: [
            if (_workType == 'field' && daysCount > 0) ...[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$outletsCount outlet${outletsCount == 1 ? '' : 's'}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppColors.black,
                    ),
                  ),
                  Text(
                    '$daysCount day${daysCount == 1 ? '' : 's'} • $routesCount route${routesCount == 1 ? '' : 's'}',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  ),
                ],
              ),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Container(
                height: 46,
                decoration: BoxDecoration(
                  gradient: isSubmitting
                      ? null
                      : const LinearGradient(colors: [AppColors.primary, AppColors.button]),
                  color: isSubmitting ? Colors.grey.shade400 : null,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ElevatedButton.icon(
                  onPressed: isSubmitting ? null : _save,
                  icon: isSubmitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.check_rounded, size: 19),
                  label: Text(
                    isSubmitting ? 'SAVING...' : 'SAVE PLAN',
                    style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.4),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card({
    required IconData icon,
    required String title,
    Widget? trailing,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: AppColors.button.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 15, color: AppColors.button),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.black,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  String _formatLastVisit(String raw) {
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    return DateFormat('d MMM').format(dt.toLocal());
  }
}
