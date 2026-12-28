import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../constants/app_colors.dart';
import '../../permissions/AppStateProvider.dart';
import '../../permissions/SessionManager.dart';
import '../../utilities/wavy_app_bar.dart';
import 'tour_plan_provider.dart';
import 'widgets/tour_plan_calendar_tab.dart';
import 'widgets/tour_plan_team_tab.dart';
import 'widgets/tour_plan_today_tab.dart';

class TourPlanScreen extends StatefulWidget {
  final int initialTabIndex;

  /// When set, opens directly in manager view for this employee's calendar plan.
  final int? viewUserId;
  final String? viewUserName;
  final String? initialMonth;

  const TourPlanScreen({
    super.key,
    this.initialTabIndex = 0,
    this.viewUserId,
    this.viewUserName,
    this.initialMonth,
  });

  @override
  State<TourPlanScreen> createState() => _TourPlanScreenState();
}

class _TourPlanScreenState extends State<TourPlanScreen>
    with SingleTickerProviderStateMixin {
  String _role = '';
  bool _roleLoaded = false;
  TabController? _tabController;

  bool get _isManagerView => widget.viewUserId != null;

  @override
  void initState() {
    super.initState();
    _initRole();
  }

  Future<void> _initRole() async {
    final appState = context.read<AppStateProvider>();
    String role = (appState.userRole ?? '').trim().toUpperCase();
    if (role.isEmpty) {
      final raw = await SessionManager.getUserRole();
      final norm = raw.trim().toUpperCase();
      if (norm == 'ASM' || norm == 'AM') {
        role = 'AM';
      } else if (norm == 'RM') {
        role = 'RM';
      } else {
        role = 'SO';
      }
    }

    if (!mounted) return;
    _role = role;

    if (!_isManagerView) {
      final tabCount = _tabsForRole(role).length;
      if (tabCount > 1) {
        final safeIndex = widget.initialTabIndex.clamp(0, tabCount - 1);
        _tabController = TabController(
          length: tabCount,
          vsync: this,
          initialIndex: safeIndex,
        );
      }
    }

    setState(() => _roleLoaded = true);
  }

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  List<_TourTabDef> _tabsForRole(String role) {
    if (role == 'RM') {
      // RM does not have an own plan.
      return const [_TourTabDef(label: 'Team Plans', icon: Icons.groups_rounded)];
    }
    if (role == 'AM') {
      return const [
        _TourTabDef(label: 'Calendar', icon: Icons.calendar_month_rounded),
        _TourTabDef(label: 'Today', icon: Icons.today_rounded),
        _TourTabDef(label: 'Team Plans', icon: Icons.groups_rounded),
      ];
    }
    return const [
      _TourTabDef(label: 'Calendar', icon: Icons.calendar_month_rounded),
      _TourTabDef(label: 'Today', icon: Icons.today_rounded),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (!_roleLoaded) {
      return const Scaffold(
        appBar: WavyAppBar(title: 'TOUR PLAN'),
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_isManagerView) {
      return ChangeNotifierProvider<TourPlanProvider>(
        create: (_) => TourPlanProvider(),
        child: Scaffold(
          backgroundColor: AppColors.background,
          appBar: WavyAppBar(
            title: widget.viewUserName != null
                ? widget.viewUserName!.toUpperCase()
                : 'TEAM MEMBER PLAN',
            leading: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          body: TourPlanCalendarTab(
            isManagerView: true,
            userId: widget.viewUserId,
            userName: widget.viewUserName,
            initialMonth: widget.initialMonth,
          ),
        ),
      );
    }

    final tabs = _tabsForRole(_role);

    if (_role == 'RM' || tabs.length == 1) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: WavyAppBar(
          title: 'TOUR PLAN APPROVALS',
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        body: const TourPlanTeamTab(),
      );
    }

    final tabViews = <Widget>[
      TourPlanCalendarTab(initialMonth: widget.initialMonth),
      TourPlanTodayTab(
        onGoToCalendar: () => _tabController?.animateTo(0),
      ),
      if (_role == 'AM') const TourPlanTeamTab(),
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: WavyAppBar(
        title: 'TOUR PLAN',
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Column(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppColors.primary, AppColors.button],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: TabBar(
              controller: _tabController,
              indicatorColor: Colors.white,
              indicatorWeight: 3,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white70,
              labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              tabs: tabs
                  .map(
                    (t) => Tab(
                      icon: Icon(t.icon, size: 18),
                      text: t.label,
                      iconMargin: const EdgeInsets.only(bottom: 2),
                    ),
                  )
                  .toList(),
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: tabViews,
            ),
          ),
        ],
      ),
    );
  }
}

class _TourTabDef {
  final String label;
  final IconData icon;

  const _TourTabDef({required this.label, required this.icon});
}
