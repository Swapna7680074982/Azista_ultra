import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../constants/app_colors.dart';
import '../../../models/tour_plan_models.dart';
import '../tour_plan_helpers.dart';
import '../tour_plan_provider.dart';
import '../tour_plan_screen.dart';

class TourPlanTeamTab extends StatefulWidget {
  const TourPlanTeamTab({super.key});

  @override
  State<TourPlanTeamTab> createState() => _TourPlanTeamTabState();
}

class _TourPlanTeamTabState extends State<TourPlanTeamTab> {
  static const List<({String value, String label})> _filters = [
    (value: '', label: 'All'),
    (value: 'submitted', label: 'Submitted'),
    (value: 'edit_requested', label: 'Edit Req.'),
    (value: 'approved', label: 'Approved'),
    (value: 'rejected', label: 'Rejected'),
    (value: 'draft', label: 'Draft'),
    (value: 'not_created', label: 'Not Created'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<TourPlanProvider>();
      provider.fetchTeamPlans(
        month: provider.teamMonth,
        status: provider.teamStatusFilter,
      );
    });
  }

  Future<void> _changeMonth(int delta) async {
    final provider = context.read<TourPlanProvider>();
    final next = TourPlanProvider.shiftMonth(provider.teamMonth, delta);
    await provider.fetchTeamPlans(month: next, status: provider.teamStatusFilter);
  }

  Future<void> _openMemberPlan(int userId, String name, String month) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TourPlanScreen(
          viewUserId: userId,
          viewUserName: name,
          initialMonth: month,
        ),
      ),
    );
    if (!mounted) return;
    final provider = context.read<TourPlanProvider>();
    await provider.fetchTeamPlans(
      month: provider.teamMonth,
      status: provider.teamStatusFilter,
    );
  }

  Future<void> _handleAction(TourPlanTeamItem item, String action, String month) async {
    final provider = context.read<TourPlanProvider>();
    switch (action) {
      case 'modify':
        await _openMemberPlan(item.userId, item.name, month);
        break;
      case 'approve':
        final confirm = await TourPlanHelpers.showConfirmDialog(
          context: context,
          title: 'Approve Plan',
          message: 'Approve ${item.name}\'s tour plan?',
          confirmText: 'Approve',
          confirmColor: AppColors.green,
        );
        if (!confirm || !mounted) return;
        final res = await provider.approvePlan(item.planId, refreshTeam: true);
        if (!mounted) return;
        TourPlanHelpers.showMessage(context, res.message, isError: !res.status);
        break;
      case 'reject':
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
        final res = await provider.rejectPlan(item.planId, remarks, refreshTeam: true);
        if (!mounted) return;
        TourPlanHelpers.showMessage(context, res.message, isError: !res.status);
        break;
      case 'accept_edit':
        final confirm = await TourPlanHelpers.showConfirmDialog(
          context: context,
          title: 'Accept Edit Request',
          message: 'Allow ${item.name} to edit and resubmit?',
          confirmText: 'Accept',
          confirmColor: AppColors.green,
        );
        if (!confirm || !mounted) return;
        final res = await provider.acceptEdit(item.planId, refreshTeam: true);
        if (!mounted) return;
        TourPlanHelpers.showMessage(context, res.message, isError: !res.status);
        break;
      case 'decline_edit':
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
        final res = await provider.declineEdit(item.planId, remarks, refreshTeam: true);
        if (!mounted) return;
        TourPlanHelpers.showMessage(context, res.message, isError: !res.status);
        break;
    }
  }

  int _countForFilter(String filter, TourPlanTeamCounts counts) {
    switch (filter) {
      case 'submitted':
        return counts.submitted;
      case 'edit_requested':
        return counts.editRequests;
      case 'approved':
        return counts.approved;
      case 'rejected':
        return counts.rejected;
      case 'draft':
        return counts.draft;
      case 'not_created':
        return counts.notCreated;
      case '':
      default:
        return counts.totalPlans;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<TourPlanProvider>(
      builder: (context, provider, _) {
        final data = provider.teamData;
        final counts = data?.counts ?? const TourPlanTeamCounts();
        final isNotCreated = provider.teamStatusFilter == 'not_created';

        return Stack(
          children: [
            RefreshIndicator(
              onRefresh: () => provider.fetchTeamPlans(
                month: provider.teamMonth,
                status: provider.teamStatusFilter,
              ),
              color: AppColors.button,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                children: [
                  _buildMonthHeader(provider.teamMonth),
                  const SizedBox(height: 12),
                  _buildFilterChips(provider, counts),
                  const SizedBox(height: 12),
                  if (provider.isTeamLoading && data == null)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 80),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (provider.teamError != null && data == null)
                    _buildErrorCard(provider)
                  else if (isNotCreated)
                    ..._buildNotCreatedList(data?.notCreated ?? const [], provider.teamMonth)
                  else if ((data?.plans ?? const []).isEmpty)
                    _buildEmpty('No team plans found.')
                  else
                    ...data!.plans.map((item) => _buildPlanCard(item, provider.teamMonth)),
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

  Widget _buildMonthHeader(String monthStr) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: AppColors.button.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          _navBtn(Icons.chevron_left_rounded, () => _changeMonth(-1)),
          Expanded(
            child: Center(
              child: Text(
                TourPlanHelpers.formatMonthLabel(monthStr),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.black),
              ),
            ),
          ),
          _navBtn(Icons.chevron_right_rounded, () => _changeMonth(1)),
        ],
      ),
    );
  }

  Widget _navBtn(IconData icon, VoidCallback onTap) {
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

  Widget _buildFilterChips(TourPlanProvider provider, TourPlanTeamCounts counts) {
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _filters.length,
        separatorBuilder: (_, _) => const SizedBox(width: 7),
        itemBuilder: (context, index) {
          final f = _filters[index];
          final selected = provider.teamStatusFilter == f.value;
          final count = _countForFilter(f.value, counts);
          return ChoiceChip(
            label: Text('${f.label} ($count)'),
            selected: selected,
            selectedColor: AppColors.button,
            backgroundColor: Colors.white,
            visualDensity: VisualDensity.compact,
            side: BorderSide(
              color: selected ? AppColors.button : Colors.grey.shade300,
            ),
            labelStyle: TextStyle(
              color: selected ? Colors.white : AppColors.black,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
            onSelected: (_) => provider.fetchTeamPlans(
              month: provider.teamMonth,
              status: f.value,
            ),
          );
        },
      ),
    );
  }

  Widget _buildPlanCard(TourPlanTeamItem item, String month) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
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
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openMemberPlan(item.userId, item.name, month),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(colors: [AppColors.primary, AppColors.button]),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        item.name.isNotEmpty ? item.name[0].toUpperCase() : '?',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: AppColors.black,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (item.role.isNotEmpty) item.role,
                            '${item.fieldDays} days',
                            '${item.outletCount} outlets',
                            '${item.visitedCount} visited',
                          ].join(' • '),
                          style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  TourPlanHelpers.statusBadge(item.status, compact: true),
                ],
              ),
              Builder(
                builder: (_) {
                  final line = TourPlanHelpers.formatReviewedLine(
                    status: item.status,
                    reviewedBy: item.reviewedBy,
                    reviewerRole: item.reviewerRole,
                    reviewedAt: item.reviewedAt ?? item.approvedAt,
                  );
                  if (line == null) return const SizedBox.shrink();
                  final lower = item.status.toLowerCase();
                  final color = lower == 'approved'
                      ? AppColors.green
                      : lower == 'rejected'
                          ? Colors.red.shade700
                          : Colors.blueGrey.shade700;
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Icon(
                          lower == 'approved'
                              ? Icons.verified_user_rounded
                              : Icons.person_outline_rounded,
                          size: 14,
                          color: color,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            line,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: color,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              if (item.editRequest?.reason != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.purple.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'Edit reason: ${item.editRequest!.reason}',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.purple.shade800,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
              if (item.actions.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: item.actions
                      .map((action) => _buildActionButton(item, action, month))
                      .toList(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton(TourPlanTeamItem item, String action, String month) {
    switch (action) {
      case 'approve':
        return ElevatedButton.icon(
          onPressed: () => _handleAction(item, action, month),
          icon: const Icon(Icons.check_rounded, size: 15),
          label: const Text('Approve'),
          style: _solidStyle(AppColors.green),
        );
      case 'reject':
        return OutlinedButton.icon(
          onPressed: () => _handleAction(item, action, month),
          icon: const Icon(Icons.close_rounded, size: 15),
          label: const Text('Reject'),
          style: _outlinedStyle(Colors.red.shade700),
        );
      case 'accept_edit':
        return ElevatedButton.icon(
          onPressed: () => _handleAction(item, action, month),
          icon: const Icon(Icons.check_rounded, size: 15),
          label: const Text('Accept Edit'),
          style: _solidStyle(AppColors.green),
        );
      case 'decline_edit':
        return OutlinedButton.icon(
          onPressed: () => _handleAction(item, action, month),
          icon: const Icon(Icons.close_rounded, size: 15),
          label: const Text('Decline'),
          style: _outlinedStyle(Colors.red.shade700),
        );
      case 'modify':
        return OutlinedButton.icon(
          onPressed: () => _handleAction(item, action, month),
          icon: const Icon(Icons.edit_rounded, size: 15),
          label: const Text('Modify'),
          style: _outlinedStyle(AppColors.button),
        );
      default:
        return OutlinedButton(
          onPressed: () => _handleAction(item, action, month),
          style: _outlinedStyle(AppColors.button),
          child: Text(action.replaceAll('_', ' ')),
        );
    }
  }

  ButtonStyle _solidStyle(Color bg) => ElevatedButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      );

  ButtonStyle _outlinedStyle(Color color) => OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withValues(alpha: 0.55)),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      );

  List<Widget> _buildNotCreatedList(
    List<TourPlanNotCreatedEmployee> employees,
    String month,
  ) {
    if (employees.isEmpty) {
      return [_buildEmpty('All team members have created plans.')];
    }
    return [
      Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: employees.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final emp = employees[index];
            return ListTile(
              onTap: emp.userId != null
                  ? () => _openMemberPlan(emp.userId!, emp.name, month)
                  : null,
              leading: CircleAvatar(
                radius: 17,
                backgroundColor: Colors.grey.shade200,
                child: Text(
                  emp.name.isNotEmpty ? emp.name[0].toUpperCase() : '?',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade800, fontWeight: FontWeight.bold),
                ),
              ),
              title: Text(
                emp.name,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
              ),
              subtitle: emp.role != null ? Text(emp.role!, style: const TextStyle(fontSize: 11.5)) : null,
              trailing: TourPlanHelpers.statusBadge('not_created', compact: true),
            );
          },
        ),
      ),
    ];
  }

  Widget _buildEmpty(String msg) {
    return Container(
      margin: const EdgeInsets.only(top: 36),
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          Icon(Icons.groups_outlined, size: 40, color: Colors.grey.shade400),
          const SizedBox(height: 8),
          Text(msg, style: TextStyle(color: Colors.grey.shade600)),
        ],
      ),
    );
  }

  Widget _buildErrorCard(TourPlanProvider provider) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 20),
      child: Column(
        children: [
          Text(provider.teamError!, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: () => provider.fetchTeamPlans(
              month: provider.teamMonth,
              status: provider.teamStatusFilter,
            ),
            style: _solidStyle(AppColors.button),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}
