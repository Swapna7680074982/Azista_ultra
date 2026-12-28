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

  final Set<int> _selectedBeatIds = {};
  final Set<int> _selectedOutletIds = {};
  final Set<int> _visitedLockedOutletIds = {};
  final Map<int, TourPlanBeatOutlet> _mergedOutlets = {};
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
        _selectedBeatIds.add(existing.beatId!);
      }
      for (final o in existing.outlets) {
        _selectedOutletIds.add(o.outletId);
        if (o.isVisited) {
          _visitedLockedOutletIds.add(o.outletId);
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
        await _loadOutletsForSelectedBeats();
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

  Future<void> _loadOutletsForBeat(int beatId) async {
    final provider = context.read<TourPlanProvider>();
    final outlets = await provider.fetchOutletsForBeat(
      beatId: beatId,
      date: _singleDateForOutlets,
      month: widget.month,
      userId: widget.userId,
      force: true,
    );
    if (!mounted) return;

    setState(() {
      for (final o in outlets) {
        _mergedOutlets[o.outletId] = o;
        if (o.inDay || o.visited) {
          _selectedOutletIds.add(o.outletId);
        }
        if (o.visited) {
          _visitedLockedOutletIds.add(o.outletId);
        }
      }
    });
  }

  Future<void> _loadOutletsForSelectedBeats() async {
    await Future.wait(_selectedBeatIds.toList().map(_loadOutletsForBeat));
  }

  void _rebuildMergedOutletsFromCache() {
    final provider = context.read<TourPlanProvider>();
    final nextMap = <int, TourPlanBeatOutlet>{};
    for (final beatId in _selectedBeatIds) {
      for (final o in provider.outletsByBeat[beatId] ?? const <TourPlanBeatOutlet>[]) {
        nextMap[o.outletId] = o;
      }
    }
    _mergedOutlets
      ..clear()
      ..addAll(nextMap);
    _selectedOutletIds.removeWhere(
      (id) => !_mergedOutlets.containsKey(id) && !_visitedLockedOutletIds.contains(id),
    );
  }

  Future<void> _toggleBeat(TourPlanBeat beat) async {
    final selected = _selectedBeatIds.contains(beat.beatId);
    setState(() {
      if (selected) {
        _selectedBeatIds.remove(beat.beatId);
        _rebuildMergedOutletsFromCache();
      } else {
        _selectedBeatIds.add(beat.beatId);
      }
    });
    if (!selected) {
      await _loadOutletsForBeat(beat.beatId);
    }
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
                        _loadOutletsForSelectedBeats();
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

  List<TourPlanBeatOutlet> get _filteredOutlets {
    final q = _outletSearch.trim().toLowerCase();
    final list = _mergedOutlets.values.toList()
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

  int get _effectiveLimit => _mode == 'all'
      ? widget.maxOutletsPerDay
      : widget.maxOutletsPerDay * (_selectedDates.isEmpty ? 1 : _selectedDates.length);

  void _toggleOutlet(TourPlanBeatOutlet outlet) {
    if (outlet.visited) return;
    final selected = _selectedOutletIds.contains(outlet.outletId);
    if (!selected && !outlet.canPlan && !outlet.inDay) return;
    if (!selected && _selectedOutletIds.length >= _effectiveLimit) {
      TourPlanHelpers.showMessage(
        context,
        'Max $_effectiveLimit outlets allowed.',
        isError: true,
      );
      return;
    }
    setState(() {
      if (selected) {
        _selectedOutletIds.remove(outlet.outletId);
      } else {
        _selectedOutletIds.add(outlet.outletId);
      }
    });
  }

  void _selectAllEligible() {
    setState(() {
      for (final o in _filteredOutlets) {
        if (_selectedOutletIds.length >= _effectiveLimit) break;
        if (o.canPlan || o.inDay || o.visited) {
          _selectedOutletIds.add(o.outletId);
        }
      }
    });
  }

  void _clearUnvisited() {
    setState(() {
      _selectedOutletIds.removeWhere((id) => !_visitedLockedOutletIds.contains(id));
    });
  }

  Future<void> _save() async {
    if (_selectedDates.isEmpty) {
      TourPlanHelpers.showMessage(context, 'Select at least one date.', isError: true);
      return;
    }
    if (_workType == 'field') {
      if (_selectedBeatIds.isEmpty) {
        TourPlanHelpers.showMessage(context, 'Select at least one beat.', isError: true);
        return;
      }
      if (_selectedOutletIds.isEmpty) {
        TourPlanHelpers.showMessage(context, 'Select at least one outlet.', isError: true);
        return;
      }
      if (_mode == 'all' && _selectedOutletIds.length > widget.maxOutletsPerDay) {
        TourPlanHelpers.showMessage(
          context,
          'Max ${widget.maxOutletsPerDay} outlets per day.',
          isError: true,
        );
        return;
      }
    }

    final res = await context.read<TourPlanProvider>().saveDays(
          dates: _selectedDates,
          workType: _workType,
          beatIds: _workType == 'field' ? _selectedBeatIds.toList() : null,
          outletIds: _workType == 'field' ? _selectedOutletIds.toList() : null,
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
                      onDeleted: () => setState(() => _selectedDates.remove(d)),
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

    return _card(
      icon: Icons.route_rounded,
      title: 'Beats (${_selectedBeatIds.length} selected)',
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
    final outlets = _filteredOutlets;
    final isLoading = provider.loadingBeatIds.isNotEmpty;
    final maxCap = _mode == 'all' ? widget.maxOutletsPerDay : _effectiveLimit;

    return _card(
      icon: Icons.storefront_rounded,
      title: 'Outlets (${_selectedOutletIds.length}/$maxCap)',
      trailing: _selectedBeatIds.isNotEmpty
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  onPressed: _selectAllEligible,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.green,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Select All', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                ),
                TextButton(
                  onPressed: _clearUnvisited,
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
      child: _selectedBeatIds.isEmpty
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
                    'Select a beat above to view outlets',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
            )
          : Column(
              children: [
                TextField(
                  controller: _outletSearchController,
                  decoration: InputDecoration(
                    hintText: 'Search name, category, or address...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 19),
                    suffixIcon: _outletSearch.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 17),
                            onPressed: () {
                              _outletSearchController.clear();
                              setState(() => _outletSearch = '');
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
                  onChanged: (v) => setState(() => _outletSearch = v),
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
                    child: Text('No outlets found.', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 400),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: outlets.length,
                      itemBuilder: (context, index) => _buildOutletItem(outlets[index]),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _buildOutletItem(TourPlanBeatOutlet o) {
    final checked = _selectedOutletIds.contains(o.outletId);
    final locked = o.visited;
    final limitHit = !o.canPlan && !o.inDay && !o.visited;
    final disabled = locked || limitHit;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: disabled ? null : () => _toggleOutlet(o),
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
              onChanged: disabled ? null : (_) => _toggleOutlet(o),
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
    final outletsCount = _selectedOutletIds.length;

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
                    '$daysCount day${daysCount == 1 ? '' : 's'} selected',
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
