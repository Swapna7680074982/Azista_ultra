import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../constants/app_colors.dart';
import '../../../models/tour_plan_models.dart';
import '../../../permissions/AccessValidator.dart';
import '../../../permissions/AppStateProvider.dart';
import '../../../services/directions_map_screen.dart';
import '../../Distribution_networking/outlets/PosBaseScreen.dart';
import '../../Distribution_networking/outlets/outlet_provider.dart';
import '../tour_plan_helpers.dart';
import '../tour_plan_provider.dart';

class TourPlanTodayTab extends StatefulWidget {
  final VoidCallback? onGoToCalendar;

  const TourPlanTodayTab({super.key, this.onGoToCalendar});

  @override
  State<TourPlanTodayTab> createState() => _TourPlanTodayTabState();
}

class _TourPlanTodayTabState extends State<TourPlanTodayTab> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<TourPlanProvider>().fetchTodayPlan();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<TourPlanProvider>(
      builder: (context, provider, _) {
        final today = provider.todayPlan;

        return RefreshIndicator(
          onRefresh: () => provider.fetchTodayPlan(),
          color: AppColors.button,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
            children: [
              if (provider.isTodayLoading && today == null)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 80),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (provider.todayError != null && today == null)
                _buildErrorState(provider)
              else if (today == null || !today.hasPlan)
                _buildEmptyState()
              else ...[
                _buildHeroCard(today),
                if (!today.countedAsPlanned) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.amber.shade300),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.warning_amber_rounded, color: Colors.orange.shade800, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Not approved yet — visits won\'t count as planned.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.orange.shade900,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                if (today.workType != null && today.workType != 'field')
                  _buildNonFieldCard(today)
                else if (today.outlets.isEmpty)
                  _buildSimpleMessage('No outlets scheduled for today.')
                else ...[
                  Padding(
                    padding: const EdgeInsets.only(left: 2, bottom: 8),
                    child: Text(
                      'OUTLETS (${today.visited}/${today.total})',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.7,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ),
                  ...today.outlets.map((o) => _buildOutletCard(context, o)),
                ],
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeroCard(TourPlanTodayResponse today) {
    final isField = (today.workType ?? 'field') == 'field';
    final progress = today.total > 0 ? (today.visited / today.total).clamp(0.0, 1.0) : 0.0;
    final pct = (progress * 100).round();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: AppColors.button.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [AppColors.primary, AppColors.button]),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  TourPlanHelpers.workTypeIcon(today.workType ?? 'field'),
                  color: Colors.white,
                  size: 19,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      today.beatName ?? TourPlanHelpers.workTypeLabel(today.workType ?? 'field'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppColors.black,
                      ),
                    ),
                    Text(
                      TourPlanHelpers.formatDayHeader(today.date),
                      style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
              TourPlanHelpers.statusBadge(today.planStatus, compact: true),
            ],
          ),
          Builder(
            builder: (_) {
              final line = TourPlanHelpers.formatReviewedLine(
                status: today.planStatus,
                reviewedBy: today.reviewedBy,
                reviewerRole: today.reviewerRole,
                reviewedAt: today.reviewedAt ?? today.approvedAt,
              );
              if (line == null) return const SizedBox.shrink();
              final lower = today.planStatus.toLowerCase();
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
          if (isField) ...[
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Visit Progress',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700, fontWeight: FontWeight.w500),
                ),
                Text(
                  '${today.visited} of ${today.total} ($pct%)',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.button,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: Colors.grey.shade200,
                valueColor: const AlwaysStoppedAnimation<Color>(AppColors.green),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openOutletVisit(BuildContext context, TourPlanOutletVisit visit) async {
    final appState = context.read<AppStateProvider>();
    if (!AccessValidator.validate(
      context: context,
      isOnline: appState.isOnline,
      hasDistributor: appState.selectedDistributor != null,
      checkDistributor: false,
      isLeave: false,
    )) {
      return;
    }

    final outlet = Outlet(
      id: visit.outletId.toString(),
      name: visit.outletName,
      owner: 'Outlet',
      phone: '',
      type: visit.category ?? '',
      latitude: visit.latitude ?? 0.0,
      longitude: visit.longitude ?? 0.0,
      address: visit.address ?? '',
      area: visit.area ?? '',
    );

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PosBaseScreen(outlet: outlet)),
    );
    if (!mounted) return;
    await this.context.read<TourPlanProvider>().fetchTodayPlan();
  }

  Widget _buildOutletCard(BuildContext context, TourPlanOutletVisit outlet) {
    final visited = outlet.isVisited;
    final locationParts = [outlet.hq, outlet.area].whereType<String>().where((s) => s.isNotEmpty).toList();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: visited ? AppColors.green.withValues(alpha: 0.35) : Colors.grey.shade200,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openOutletVisit(context, outlet),
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: visited
                      ? AppColors.green.withValues(alpha: 0.12)
                      : AppColors.button.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  visited ? Icons.check_circle_rounded : Icons.storefront_rounded,
                  color: visited ? AppColors.green : AppColors.button,
                  size: 21,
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
                          _tag(outlet.category!, AppColors.button, Icons.local_offer_outlined),
                        if (outlet.beatName != null)
                          _tag(outlet.beatName!, const Color(0xFF1565C0), Icons.route_rounded),
                        _tag(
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
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        if (outlet.visitedAt != null)
                          Expanded(
                            child: Text(
                              'Visited at ${_formatTime(outlet.visitedAt!)}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.green,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          )
                        else
                          Expanded(
                            child: Text(
                              'Tap to open & check in',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.button,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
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
        ),
      ),
    );
  }

  Widget _tag(String text, Color color, IconData icon) {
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

  Widget _buildNonFieldCard(TourPlanTodayResponse today) {
    final wt = today.workType ?? 'meeting';
    final color = TourPlanHelpers.workTypeColor(wt);
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        children: [
          Icon(TourPlanHelpers.workTypeIcon(wt), size: 42, color: color),
          const SizedBox(height: 10),
          Text(
            TourPlanHelpers.workTypeLabel(wt),
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: color),
          ),
        ],
      ),
    );
  }

  Widget _buildSimpleMessage(String msg) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Center(child: Text(msg, style: TextStyle(color: Colors.grey.shade600))),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      margin: const EdgeInsets.only(top: 40),
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.button.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.event_available_rounded, size: 36, color: AppColors.button),
          ),
          const SizedBox(height: 12),
          const Text(
            'No plan for today',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          if (widget.onGoToCalendar != null) ...[
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: widget.onGoToCalendar,
              icon: const Icon(Icons.calendar_month_rounded, size: 17),
              label: const Text('Open Calendar'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.button,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildErrorState(TourPlanProvider provider) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 20),
      child: Column(
        children: [
          Text(provider.todayError!, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: () => provider.fetchTodayPlan(),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.button,
              foregroundColor: Colors.white,
            ),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  String _formatTime(String raw) {
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    return DateFormat('h:mm a').format(dt.toLocal());
  }
}
