import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../constants/app_colors.dart';
import '../../../models/tour_plan_models.dart';
import '../../../services/directions_map_screen.dart';
import '../tour_plan_editor_screen.dart';
import '../tour_plan_helpers.dart';
import '../tour_plan_provider.dart';

class TourPlanCalendarTab extends StatefulWidget {
  final bool isManagerView;
  final int? userId;
  final String? userName;
  final String? initialMonth;

  const TourPlanCalendarTab({
    super.key,
    this.isManagerView = false,
    this.userId,
    this.userName,
    this.initialMonth,
  });

  @override
  State<TourPlanCalendarTab> createState() => _TourPlanCalendarTabState();
}

class _TourPlanCalendarTabState extends State<TourPlanCalendarTab> {
  String? _selectedDate;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<TourPlanProvider>();
      provider.fetchMonthPlan(
        month: widget.initialMonth ?? provider.selectedMonth,
        userId: widget.userId,
        userName: widget.userName,
        updateViewingContext: true,
      );
    });
  }

  Future<void> _refresh() async {
    final provider = context.read<TourPlanProvider>();
    await provider.fetchMonthPlan(
      month: provider.selectedMonth,
      userId: widget.userId,
      userName: widget.userName,
      updateViewingContext: true,
    );
  }

  Future<void> _changeMonth(int delta) async {
    final provider = context.read<TourPlanProvider>();
    final nextMonth = TourPlanProvider.shiftMonth(provider.selectedMonth, delta);
    setState(() => _selectedDate = null);
    await provider.fetchMonthPlan(
      month: nextMonth,
      userId: widget.userId,
      userName: widget.userName,
      updateViewingContext: true,
    );
  }

  Future<void> _openEditor({
    String? initialDate,
    TourPlanDayDetail? existingDay,
  }) async {
    final provider = context.read<TourPlanProvider>();
    final maxOutlets = provider.monthData?.planning.maxOutletsPerDay ?? 100;
    final currentMonth = provider.selectedMonth;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider<TourPlanProvider>.value(
          value: provider,
          child: TourPlanEditorScreen(
            month: currentMonth,
            initialDate: initialDate,
            existingDay: existingDay,
            maxOutletsPerDay: maxOutlets,
            userId: widget.userId,
            userName: widget.userName,
          ),
        ),
      ),
    );
    if (saved == true && mounted) {
      await _refresh();
    }
  }

  Future<void> _handleCopyMonth() async {
    final provider = context.read<TourPlanProvider>();
    final targetMonth = provider.selectedMonth;
    final prevMonth = TourPlanProvider.shiftMonth(targetMonth, -1);

    final confirm = await TourPlanHelpers.showConfirmDialog(
      context: context,
      title: 'Copy Previous Month',
      message:
          'Copy ${TourPlanHelpers.formatMonthLabel(prevMonth)} plan into ${TourPlanHelpers.formatMonthLabel(targetMonth)}?',
      confirmText: 'Copy',
    );
    if (!confirm || !mounted) return;

    final res = await provider.copyMonth(
      targetMonth: targetMonth,
      fromMonth: prevMonth,
      userId: widget.userId,
    );
    if (!mounted) return;

    if (res.failed > 0 || res.skipped > 0) {
      await TourPlanHelpers.showSaveResultDialog(context, res, title: 'Copy Summary');
    } else {
      TourPlanHelpers.showMessage(context, res.message, isError: !res.status);
    }
  }

  Future<void> _handleSubmit() async {
    final provider = context.read<TourPlanProvider>();
    final month = provider.selectedMonth;
    final data = provider.monthData;

    final confirm = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _SubmitPlanPreviewSheet(
        month: month,
        summary: data?.summary ?? const TourPlanSummary(),
        days: data?.days ?? const [],
      ),
    );
    if (confirm != true || !mounted) return;

    final res = await provider.submitPlan(month);
    if (!mounted) return;
    TourPlanHelpers.showMessage(context, res.message, isError: !res.status);
  }

  Future<void> _handleRequestEdit() async {
    final provider = context.read<TourPlanProvider>();
    final reason = await TourPlanHelpers.showTextInputDialog(
      context: context,
      title: 'Request Edit',
      label: 'Reason',
      hint: 'Enter reason (min 5 characters)',
      confirmText: 'Send',
      minLength: 5,
    );
    if (reason == null || !mounted) return;

    final res = await provider.requestEdit(provider.selectedMonth, reason);
    if (!mounted) return;
    TourPlanHelpers.showMessage(context, res.message, isError: !res.status);
  }

  Future<void> _handleApprove(int planId) async {
    final confirm = await TourPlanHelpers.showConfirmDialog(
      context: context,
      title: 'Approve Plan',
      message: 'Approve this tour plan?',
      confirmText: 'Approve',
      confirmColor: AppColors.green,
    );
    if (!confirm || !mounted) return;

    final res = await context.read<TourPlanProvider>().approvePlan(
          planId,
          refreshMonth: true,
        );
    if (!mounted) return;
    TourPlanHelpers.showMessage(context, res.message, isError: !res.status);
  }

  Future<void> _handleReject(int planId) async {
    final remarks = await TourPlanHelpers.showTextInputDialog(
      context: context,
      title: 'Reject Plan',
      label: 'Remarks',
      hint: 'Enter reason (min 3 characters)',
      confirmText: 'Reject',
      minLength: 3,
      confirmColor: Colors.red.shade700,
    );
    if (remarks == null || !mounted) return;

    final res = await context.read<TourPlanProvider>().rejectPlan(
          planId,
          remarks,
          refreshMonth: true,
        );
    if (!mounted) return;
    TourPlanHelpers.showMessage(context, res.message, isError: !res.status);
  }

  Future<void> _handleAcceptEdit(int planId) async {
    final confirm = await TourPlanHelpers.showConfirmDialog(
      context: context,
      title: 'Accept Edit Request',
      message: 'Allow the employee to edit and resubmit this plan?',
      confirmText: 'Accept',
      confirmColor: AppColors.green,
    );
    if (!confirm || !mounted) return;

    final res = await context.read<TourPlanProvider>().acceptEdit(
          planId,
          refreshMonth: true,
        );
    if (!mounted) return;
    TourPlanHelpers.showMessage(context, res.message, isError: !res.status);
  }

  Future<void> _handleDeclineEdit(int planId) async {
    final remarks = await TourPlanHelpers.showTextInputDialog(
      context: context,
      title: 'Decline Edit Request',
      label: 'Remarks',
      hint: 'Enter reason (min 3 characters)',
      confirmText: 'Decline',
      minLength: 3,
      confirmColor: Colors.red.shade700,
    );
    if (remarks == null || !mounted) return;

    final res = await context.read<TourPlanProvider>().declineEdit(
          planId,
          remarks,
          refreshMonth: true,
        );
    if (!mounted) return;
    TourPlanHelpers.showMessage(context, res.message, isError: !res.status);
  }

  bool _isBeforeToday(DateTime date) {
    final now = DateTime.now();
    return DateTime(date.year, date.month, date.day)
        .isBefore(DateTime(now.year, now.month, now.day));
  }

  Future<void> _onDateTapped(DateTime date, TourPlanDaySummary? summary) async {
    final dateStr = TourPlanProvider.formatDate(date);
    setState(() => _selectedDate = dateStr);

    final provider = context.read<TourPlanProvider>();
    final perms = provider.monthData?.permissions ?? const TourPlanPermissions();

    if (summary == null) {
      if (perms.canEdit && !_isBeforeToday(date)) {
        _openEditor(initialDate: dateStr);
      } else {
        TourPlanHelpers.showMessage(context, 'No plan for this date.');
      }
      return;
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => ChangeNotifierProvider<TourPlanProvider>.value(
        value: provider,
        child: _DayDetailSheet(
          dateStr: dateStr,
          userId: widget.userId,
          canEditMonth: perms.canEdit,
          onEdit: (detail) {
            Navigator.pop(sheetContext);
            _openEditor(initialDate: dateStr, existingDay: detail);
          },
          onRemove: () async {
            Navigator.pop(sheetContext);
            final confirm = await TourPlanHelpers.showConfirmDialog(
              context: context,
              title: 'Remove Day',
              message: 'Remove plan for ${TourPlanHelpers.formatDayHeader(dateStr)}?',
              confirmText: 'Remove',
              confirmColor: Colors.red.shade700,
            );
            if (!confirm || !mounted) return;
            final res = await provider.removeDay(date: dateStr, userId: widget.userId);
            if (!mounted) return;
            TourPlanHelpers.showMessage(context, res.message, isError: !res.status);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<TourPlanProvider>(
      builder: (context, provider, _) {
        final data = provider.monthData;
        final perms = data?.permissions ?? const TourPlanPermissions();
        final plan = data?.plan;
        final summary = data?.summary ?? const TourPlanSummary();
        final planId = plan?.planId;
        final status = data?.effectiveStatus ?? 'none';

        return Stack(
          children: [
            RefreshIndicator(
              onRefresh: _refresh,
              color: AppColors.button,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
                children: [
                  _buildTopHeaderCard(
                    provider.selectedMonth,
                    status,
                    perms,
                    planId,
                  ),
                  if (provider.isMonthLoading && data == null)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 80),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (provider.monthError != null && data == null)
                    _buildErrorCard(provider.monthError!)
                  else ...[
                    if (data != null &&
                        !data.planning.nextMonthOpen &&
                        provider.selectedMonth == data.planning.nextMonth)
                      _buildInfoBanner(
                        text: data.planning.opensOn != null
                            ? 'Opens on ${TourPlanHelpers.formatShortDate(data.planning.opensOn!)}'
                            : 'Opens on the ${data.planning.openDay}th',
                        color: Colors.orange.shade800,
                        icon: Icons.schedule_rounded,
                      ),
                    if (plan != null)
                      Builder(
                        builder: (_) {
                          final line = TourPlanHelpers.formatReviewedLine(
                            status: status,
                            reviewedBy: plan.reviewedBy,
                            reviewerRole: plan.reviewerRole,
                            reviewedAt: plan.reviewedAt ?? plan.approvedAt,
                          );
                          if (line == null) return const SizedBox.shrink();
                          final lower = status.toLowerCase();
                          final color = lower == 'approved'
                              ? AppColors.green
                              : lower == 'rejected'
                                  ? Colors.red.shade700
                                  : Colors.blueGrey.shade700;
                          final icon = lower == 'approved'
                              ? Icons.verified_user_rounded
                              : lower == 'rejected'
                                  ? Icons.cancel_outlined
                                  : Icons.person_outline_rounded;
                          return _buildInfoBanner(
                            text: line,
                            color: color,
                            icon: icon,
                          );
                        },
                      ),
                    if (plan?.remarks != null && status.toLowerCase() == 'rejected')
                      _buildInfoBanner(
                        text: 'Rejected: ${plan!.remarks}',
                        color: Colors.red.shade700,
                        icon: Icons.error_outline_rounded,
                      ),
                    if (plan?.editRequest?.reason != null)
                      _buildInfoBanner(
                        text: 'Edit request: ${plan!.editRequest!.reason}',
                        color: const Color(0xFF6A1B9A),
                        icon: Icons.edit_note_rounded,
                      ),
                    const SizedBox(height: 12),
                    _buildStatsStrip(summary),
                    const SizedBox(height: 12),
                    _buildCalendarCard(provider.selectedMonth, data),
                    const SizedBox(height: 12),
                    _buildLegend(),
                  ],
                ],
              ),
            ),
            if (provider.isSubmitting)
              Container(
                color: Colors.black26,
                child: const Center(child: CircularProgressIndicator()),
              ),
          ],
        );
      },
    );
  }

  bool _hasActions(TourPlanPermissions perms, int? planId) {
    return perms.canEdit ||
        perms.canSubmit ||
        perms.canRequestEdit ||
        (perms.canReview && planId != null) ||
        (perms.canReviewEdit && planId != null);
  }

  Widget _buildTopHeaderCard(
    String monthStr,
    String status,
    TourPlanPermissions perms,
    int? planId,
  ) {
    final showActions = _hasActions(perms, planId);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: AppColors.button.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
            child: Row(
              children: [
                _circleNavButton(
                  icon: Icons.chevron_left_rounded,
                  onTap: () => _changeMonth(-1),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        TourPlanHelpers.formatMonthLabel(monthStr),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.black,
                        ),
                      ),
                      const SizedBox(height: 4),
                      TourPlanHelpers.statusBadge(status, compact: true),
                    ],
                  ),
                ),
                _circleNavButton(
                  icon: Icons.chevron_right_rounded,
                  onTap: () => _changeMonth(1),
                ),
              ],
            ),
          ),
          if (showActions) ...[
            Divider(height: 1, color: Colors.grey.shade200),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: _buildTopActionButtons(perms, planId),
            ),
          ],
        ],
      ),
    );
  }

  Widget _circleNavButton({required IconData icon, required VoidCallback onTap}) {
    return Material(
      color: AppColors.button.withValues(alpha: 0.08),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icon, color: AppColors.button, size: 22),
        ),
      ),
    );
  }

  Widget _buildTopActionButtons(TourPlanPermissions perms, int? planId) {
    final actions = <Widget>[];

    // Primary Add Plan button placed right at the top!
    if (perms.canEdit) {
      actions.add(
        Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.primary, AppColors.button],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: AppColors.button.withValues(alpha: 0.28),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: ElevatedButton.icon(
            onPressed: () => _openEditor(),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Add Plan'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
      );
      actions.add(
        OutlinedButton.icon(
          onPressed: _handleCopyMonth,
          icon: const Icon(Icons.copy_rounded, size: 16),
          label: const Text('Copy Prev'),
          style: _outlined(AppColors.button),
        ),
      );
    }

    if (perms.canSubmit) {
      actions.add(
        ElevatedButton.icon(
          onPressed: _handleSubmit,
          icon: const Icon(Icons.send_rounded, size: 15),
          label: const Text('Submit'),
          style: _solid(AppColors.green),
        ),
      );
    }

    if (perms.canRequestEdit) {
      actions.add(
        ElevatedButton.icon(
          onPressed: _handleRequestEdit,
          icon: const Icon(Icons.edit_note_rounded, size: 18),
          label: const Text('Request Edit'),
          style: _solid(const Color(0xFF6A1B9A)),
        ),
      );
    }

    if (perms.canReview && planId != null) {
      actions.add(
        ElevatedButton.icon(
          onPressed: () => _handleApprove(planId),
          icon: const Icon(Icons.check_rounded, size: 16),
          label: const Text('Approve'),
          style: _solid(AppColors.green),
        ),
      );
      actions.add(
        OutlinedButton.icon(
          onPressed: () => _handleReject(planId),
          icon: const Icon(Icons.close_rounded, size: 16),
          label: const Text('Reject'),
          style: _outlined(Colors.red.shade700),
        ),
      );
    }

    if (perms.canReviewEdit && planId != null) {
      actions.add(
        ElevatedButton.icon(
          onPressed: () => _handleAcceptEdit(planId),
          icon: const Icon(Icons.check_rounded, size: 16),
          label: const Text('Accept Edit'),
          style: _solid(AppColors.green),
        ),
      );
      actions.add(
        OutlinedButton.icon(
          onPressed: () => _handleDeclineEdit(planId),
          icon: const Icon(Icons.close_rounded, size: 16),
          label: const Text('Decline'),
          style: _outlined(Colors.red.shade700),
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: actions,
      ),
    );
  }

  Widget _buildInfoBanner({
    required String text,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsStrip(TourPlanSummary summary) {
    return Row(
      children: [
        Expanded(
          child: _statCard(
            label: 'Planned Days',
            value: '${summary.days}',
            icon: Icons.event_available_rounded,
            color: const Color(0xFF1565C0),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _statCard(
            label: 'Outlets',
            value: '${summary.outlets}',
            icon: Icons.storefront_rounded,
            color: AppColors.button,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _statCard(
            label: 'Visited',
            value: '${summary.visited}',
            icon: Icons.check_circle_rounded,
            color: AppColors.green,
          ),
        ),
      ],
    );
  }

  Widget _statCard({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.18)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 15, color: color),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }

  Widget _buildCalendarCard(String monthStr, TourPlanMonthResponse? data) {
    final firstDay = TourPlanProvider.parseMonth(monthStr);
    final daysInMonth = DateTime(firstDay.year, firstDay.month + 1, 0).day;
    final startOffset = firstDay.weekday % 7;
    final daysByDate = data?.daysByDate ?? const <String, TourPlanDaySummary>{};
    final todayStr = TourPlanProvider.formatDate(DateTime.now());
    const weekdays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    final rows = ((startOffset + daysInMonth) / 7).ceil();

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: List.generate(7, (i) {
              return Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      weekdays[i],
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.3,
                        color: i == 0 ? AppColors.primary : Colors.grey.shade600,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
          for (int r = 0; r < rows; r++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: List.generate(7, (c) {
                  final dayNum = r * 7 + c - startOffset + 1;
                  if (dayNum < 1 || dayNum > daysInMonth) {
                    return const Expanded(child: SizedBox(height: 52));
                  }
                  final date = DateTime(firstDay.year, firstDay.month, dayNum);
                  final dateStr = TourPlanProvider.formatDate(date);
                  final summary = daysByDate[dateStr];
                  final isToday = dateStr == todayStr;
                  final isSunday = date.weekday == DateTime.sunday;
                  final isSelected = _selectedDate == dateStr;
                  final wtColor = summary != null
                      ? TourPlanHelpers.workTypeColor(summary.workType)
                      : null;

                  return Expanded(
                    child: GestureDetector(
                      onTap: () => _onDateTapped(date, summary),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        height: 52,
                        margin: const EdgeInsets.symmetric(horizontal: 2.5),
                        decoration: BoxDecoration(
                          color: wtColor != null
                              ? wtColor.withValues(alpha: 0.11)
                              : isToday
                                  ? AppColors.primary.withValues(alpha: 0.05)
                                  : isSunday
                                      ? Colors.red.shade50.withValues(alpha: 0.45)
                                      : Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected
                                ? AppColors.button
                                : isToday
                                    ? AppColors.primary
                                    : (wtColor?.withValues(alpha: 0.38) ?? Colors.transparent),
                            width: isSelected || isToday ? 1.8 : 1,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '$dayNum',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: isToday || summary != null
                                    ? FontWeight.bold
                                    : FontWeight.w500,
                                color: isSunday
                                    ? AppColors.primary
                                    : (wtColor ?? AppColors.black),
                              ),
                            ),
                            if (summary != null) ...[
                              const SizedBox(height: 3),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: wtColor,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  summary.workType == 'field'
                                      ? '${summary.outletCount}'
                                      : summary.workType[0].toUpperCase(),
                                  style: const TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLegend() {
    const items = [
      ('field', 'Field'),
      ('meeting', 'Meeting'),
      ('training', 'Training'),
      ('leave', 'Leave'),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Wrap(
        spacing: 14,
        runSpacing: 4,
        alignment: WrapAlignment.center,
        children: items
            .map(
              (e) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: TourPlanHelpers.workTypeColor(e.$1),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    e.$2,
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade700, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            )
            .toList(),
      ),
    );
  }

  ButtonStyle _solid(Color bg) => ElevatedButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      );

  ButtonStyle _outlined(Color color) => OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withValues(alpha: 0.55)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      );

  Widget _buildErrorCard(String error) {
    return Container(
      margin: const EdgeInsets.only(top: 32),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Column(
        children: [
          Icon(Icons.cloud_off_rounded, size: 38, color: Colors.red.shade400),
          const SizedBox(height: 10),
          Text(error, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade800)),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: _refresh,
            style: _solid(AppColors.button),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class _DayDetailSheet extends StatefulWidget {
  final String dateStr;
  final int? userId;
  final bool canEditMonth;
  final void Function(TourPlanDayDetail detail) onEdit;
  final VoidCallback onRemove;

  const _DayDetailSheet({
    required this.dateStr,
    this.userId,
    required this.canEditMonth,
    required this.onEdit,
    required this.onRemove,
  });

  @override
  State<_DayDetailSheet> createState() => _DayDetailSheetState();
}

class _DayDetailSheetState extends State<_DayDetailSheet> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<TourPlanProvider>().fetchDayDetail(
            widget.dateStr,
            userId: widget.userId,
          );
    });
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.62,
      minChildSize: 0.38,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Consumer<TourPlanProvider>(
            builder: (context, provider, _) {
              final detail = provider.dayDetail;
              final canEditDay = widget.canEditMonth && (detail?.editable ?? false);
              final wtColor = detail != null
                  ? TourPlanHelpers.workTypeColor(detail.workType)
                  : AppColors.button;

              return Column(
                children: [
                  Container(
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
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: wtColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                detail != null
                                    ? TourPlanHelpers.workTypeIcon(detail.workType)
                                    : Icons.event_note_rounded,
                                color: wtColor,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    TourPlanHelpers.formatDayHeader(widget.dateStr),
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.black,
                                    ),
                                  ),
                                  if (detail != null)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        [
                                          TourPlanHelpers.workTypeLabel(detail.workType),
                                          if (detail.beatName != null) detail.beatName!,
                                        ].join(' • '),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (detail != null)
                              TourPlanHelpers.statusBadge(detail.planStatus, compact: true),
                            IconButton(
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () => Navigator.pop(context),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: provider.isDayLoading
                        ? const Center(child: CircularProgressIndicator())
                        : detail == null
                            ? Center(child: Text(provider.dayError ?? 'No plan for this day.'))
                            : ListView(
                                controller: scrollController,
                                padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
                                children: [
                                  if (detail.remarks != null) ...[
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: Colors.grey.shade200),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(Icons.notes_rounded, size: 16, color: Colors.grey.shade600),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              detail.remarks!,
                                              style: TextStyle(fontSize: 13, color: Colors.grey.shade800),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                  ],
                                  if (detail.workType == 'field') ...[
                                    Padding(
                                      padding: const EdgeInsets.only(left: 2, bottom: 8),
                                      child: Text(
                                        'OUTLETS (${detail.outlets.length})',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0.7,
                                          color: Colors.grey.shade700,
                                        ),
                                      ),
                                    ),
                                    if (detail.outlets.isEmpty)
                                      const Center(child: Text('No outlets assigned.'))
                                    else
                                      ...detail.outlets.map(
                                        (outlet) => _buildOutletInfoCard(context, outlet),
                                      ),
                                  ],
                                ],
                              ),
                  ),
                  if (canEditDay && detail != null)
                    SafeArea(
                      top: false,
                      child: Container(
                        color: Colors.white,
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: widget.onRemove,
                                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                                label: const Text('Remove'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.red.shade700,
                                  side: BorderSide(color: Colors.red.shade300),
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () => widget.onEdit(detail),
                                icon: const Icon(Icons.edit_rounded, size: 18),
                                label: const Text('Edit Day'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.button,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 12),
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
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildOutletInfoCard(BuildContext context, TourPlanOutletVisit outlet) {
    final visited = outlet.isVisited;
    final locationParts = [outlet.hq, outlet.area].whereType<String>().where((s) => s.isNotEmpty).toList();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: visited ? AppColors.green.withValues(alpha: 0.35) : Colors.grey.shade200,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: visited
                  ? AppColors.green.withValues(alpha: 0.12)
                  : AppColors.button.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              visited ? Icons.check_circle_rounded : Icons.storefront_rounded,
              color: visited ? AppColors.green : AppColors.button,
              size: 20,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  outlet.outletName,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.black,
                  ),
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (outlet.category != null)
                      _infoTag(outlet.category!, AppColors.button, Icons.local_offer_outlined),
                    if (outlet.beatName != null)
                      _infoTag(outlet.beatName!, const Color(0xFF1565C0), Icons.route_rounded),
                    _infoTag(
                      visited ? 'Visit: Visited' : 'Visit: Not Visited',
                      visited ? AppColors.green : Colors.blueGrey.shade600,
                      visited ? Icons.verified_outlined : Icons.radio_button_unchecked_rounded,
                    ),
                  ],
                ),
                if (locationParts.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.location_city_rounded, size: 13, color: Colors.grey.shade500),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          locationParts.join(' • '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
                        ),
                      ),
                    ],
                  ),
                ],
                if (outlet.address != null) ...[
                  const SizedBox(height: 3),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.place_outlined, size: 13, color: Colors.grey.shade500),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          outlet.address!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                        ),
                      ),
                    ],
                  ),
                ],
                if (outlet.visitedAt != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Visited at ${_formatTime(outlet.visitedAt!)}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.green,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (outlet.hasValidCoordinates) ...[
            const SizedBox(width: 6),
            Material(
              color: AppColors.button.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DirectionsMapScreen(
                        outletLat: outlet.latitude!,
                        outletLng: outlet.longitude!,
                        outletName: outlet.outletName,
                      ),
                    ),
                  );
                },
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(Icons.directions_rounded, color: AppColors.button, size: 20),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _infoTag(String text, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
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

  String _formatTime(String raw) {
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    return DateFormat('d MMM, h:mm a').format(dt.toLocal());
  }
}

class _SubmitPlanPreviewSheet extends StatelessWidget {
  final String month;
  final TourPlanSummary summary;
  final List<TourPlanDaySummary> days;

  const _SubmitPlanPreviewSheet({
    required this.month,
    required this.summary,
    required this.days,
  });

  @override
  Widget build(BuildContext context) {
    final sortedDays = List<TourPlanDaySummary>.from(days)
      ..sort((a, b) => a.date.compareTo(b.date));

    return DraggableScrollableSheet(
      initialChildSize: sortedDays.isEmpty ? 0.36 : 0.62,
      minChildSize: 0.32,
      maxChildSize: 0.9,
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
                          color: AppColors.green.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.preview_rounded,
                          color: AppColors.green,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Submit ${TourPlanHelpers.formatMonthLabel(month)}',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppColors.black,
                              ),
                            ),
                            Text(
                              'Review planned days before submitting',
                              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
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
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
              child: Row(
                children: [
                  Expanded(child: _miniStat('Days', '${summary.days}', const Color(0xFF1565C0))),
                  const SizedBox(width: 8),
                  Expanded(child: _miniStat('Field Days', '${summary.fieldDays}', AppColors.button)),
                  const SizedBox(width: 8),
                  Expanded(child: _miniStat('Outlets', '${summary.outlets}', AppColors.green)),
                ],
              ),
            ),
            Expanded(
              child: sortedDays.isEmpty
                  ? Center(
                      child: Text(
                        'No planned days found.',
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    )
                  : ListView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 16),
                      itemCount: sortedDays.length,
                      itemBuilder: (context, index) {
                        final day = sortedDays[index];
                        final wtColor = TourPlanHelpers.workTypeColor(day.workType);
                        return Container(
                          margin: const EdgeInsets.only(bottom: 7),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: wtColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Icon(
                                  TourPlanHelpers.workTypeIcon(day.workType),
                                  color: wtColor,
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      TourPlanHelpers.formatDayHeader(day.date),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.black,
                                      ),
                                    ),
                                    Text(
                                      [
                                        TourPlanHelpers.workTypeLabel(day.workType),
                                        if (day.beatName != null) day.beatName!,
                                      ].join(' • '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                                    ),
                                  ],
                                ),
                              ),
                              if (day.workType == 'field')
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: AppColors.button.withValues(alpha: 0.09),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '${day.outletCount} outlet${day.outletCount == 1 ? '' : 's'}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.button,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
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
                        child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        onPressed: () => Navigator.pop(ctx, true),
                        icon: const Icon(Icons.send_rounded, size: 17),
                        label: const Text(
                          'CONFIRM & SUBMIT',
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
  }

  Widget _miniStat(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color),
          ),
          Text(
            label,
            style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }
}
