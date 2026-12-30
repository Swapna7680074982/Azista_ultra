import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../User_transactions/UserTransactionScreen.dart';
import '../../constants/app_colors.dart';
import '../../utilities/wavy_app_bar.dart';
import '../../utilities/common_widgets.dart';
import '../../permissions/AccessValidator.dart';
import '../../permissions/AppStateProvider.dart';
import '../../profile.dart';
import '../attendance/Attendancescreen.dart';
import '../distribution_list/DistributorStockScreen.dart';
import '../productivity/ProductivityScreen.dart';
import 'HomeProvider.dart';
import 'main_tab_provider.dart';
import 'widgets/DonutChart.dart';
import '../../permissions/SessionManager.dart';
import '../../utilities/date_formatter.dart';
import '../attendance/TeamAttendanceScreen.dart';
import '../geo_requests/outlet_geo_requests_screen.dart';
import '../focused_requests/focused_brand_requests_screen.dart';
import '../leave_management/sales_portal_screen.dart';
import '../team_progress/my_team_progress_screen.dart';
import '../../utilities/role_helper.dart';


class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late MainTabProvider _tabProvider;
  String _selectedSummaryType = "Monthly";
  int _lastTabIndex = 0;
  bool _isRefreshing = false;

  void _onTabChanged() {
    if (_tabProvider.currentIndex == 0 && _lastTabIndex != 0) {
      _lastTabIndex = 0;
      _refreshData();
    } else {
      _lastTabIndex = _tabProvider.currentIndex;
    }
  }

  Future<void> _refreshData() async {
    if (!mounted || _isRefreshing) return;
    _isRefreshing = true;
    try {
      final homeProvider = Provider.of<HomeProvider>(context, listen: false);
      final appState = Provider.of<AppStateProvider>(context, listen: false);

      // PRIORITY 1: Fetch Call summaries, Performance Overview & Targets FIRST
      await Future.wait([
        homeProvider.fetchDailyCallSummary(),
        homeProvider.fetchMonthlyCallSummary(),
        homeProvider.fetchDashboardCounts(),
        homeProvider.fetchTargets(),
      ]);

      if (!mounted) return;

      // PRIORITY 2: Attendance & Distributors load in the background
      await Future.wait([
        homeProvider.fetchTodayAttendance(),
        homeProvider.loadDistributors(appState),
      ]);
    } finally {
      _isRefreshing = false;
    }
  }

  @override
  void initState() {
    super.initState();

    Future.microtask(() async {
      if (!mounted) return;
      final homeProvider = Provider.of<HomeProvider>(context, listen: false);
      final appState = Provider.of<AppStateProvider>(context, listen: false);

      _tabProvider = Provider.of<MainTabProvider>(context, listen: false);
      _lastTabIndex = _tabProvider.currentIndex;
      _tabProvider.addListener(_onTabChanged);

      // PRIORITY 1: Fetch Call summaries & Performance Overview IMMEDIATELY on launch
      _refreshData();

      // PRIORITY 2: Initialize attendance & user role in background
      homeProvider.initializeAttendance(appState);
      SessionManager.getUserRole().then((role) {
        if (mounted) appState.setUserRole(role);
      });
    });
  }

  @override
  void dispose() {
    _tabProvider.removeListener(_onTabChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppStateProvider>(context);
    return Scaffold(
      drawer: const ProfileDrawer(selectedMenu: "Attendance"),
      appBar: WavyAppBar(
        title: "DASHBOARD",
        leading: Builder(
          builder: (context) => Padding(
            padding: const EdgeInsets.only(left: 12),
            child: GestureDetector(
              onTap: () {
                Scaffold.of(context).openDrawer();
              },
              child: const Icon(Icons.menu, color: AppColors.white, size: 26),
            ),
          ),
        ),
        actions: [
          Consumer<HomeProvider>(
            builder: (context, homeProvider, _) {
              final appState = Provider.of<AppStateProvider>(context);

              return Transform.scale(
                scale: 0.75,
                child: homeProvider.isLoading
                    ? const Padding(
                  padding: EdgeInsets.all(8),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                )
                    : Switch(
                  value: appState.isOnline,

                  onChanged: (val) async {
                    bool success = false;

                    if (val) {
                      success = await homeProvider.handleCheckInWithPhotoIfNeeded(context);

                      if (success) {
                        appState.setOnline(true);

                        await homeProvider.fetchTodayAttendance();
                      }
                    } else {
                      success = await homeProvider.checkOut();

                      if (success) {
                        appState.setOnline(false);

                        await homeProvider.fetchTodayAttendance();
                      }
                    }

                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(homeProvider.message ?? "")),
                      );
                    }
                  },
                  activeThumbColor: Colors.green,
                  activeTrackColor: Colors.green.withValues(
                    alpha: 0.35,
                  ),
                  inactiveThumbColor: AppColors.white,
                  inactiveTrackColor: AppColors.white.withValues(
                    alpha: 0.4,
                  ),

                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              );
            },
          ),

          IconButton(
            tooltip: "Refresh Dashboard",
            icon: const Icon(Icons.sync, color: AppColors.white),
            onPressed: () async {
              ScaffoldMessenger.of(context).hideCurrentSnackBar();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text("Refreshing dashboard..."),
                  duration: Duration(milliseconds: 900),
                ),
              );
              await _refreshData();
            },
          ),
          const SizedBox(width: 4),
        ],
      ),

      body: RefreshIndicator(
        onRefresh: () => _refreshData(),
        color: AppColors.primary,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
          children: [
            const SizedBox(height: 10),

            // Distributor Selection & Stock Navigation Card
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade300, width: 1.0),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.black.withOpacity(0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Consumer<HomeProvider>(
                builder: (context, homeProvider, _) {
                  final distributors = homeProvider.distributors;
                  final currentSelected = appState.selectedDistributor;
                  final isValidSelection = currentSelected != null &&
                      distributors.any((d) => d["distributor_name"] == currentSelected);

                  return Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.storefront, color: AppColors.primary, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              "DISTRIBUTOR",
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.grey,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: distributors.isEmpty
                                  ? () {
                                      ScaffoldMessenger.of(context).hideCurrentSnackBar();
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: const Text("No distributors found for your account."),
                                          action: SnackBarAction(
                                            label: "REFRESH",
                                            textColor: Colors.amberAccent,
                                            onPressed: () async {
                                              ScaffoldMessenger.of(context).hideCurrentSnackBar();
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                const SnackBar(
                                                  content: Text("Refreshing distributors..."),
                                                  duration: Duration(seconds: 2),
                                                ),
                                              );
                                              await homeProvider.loadDistributors(appState);
                                            },
                                          ),
                                          duration: const Duration(seconds: 3),
                                        ),
                                      );
                                    }
                                  : null,
                              child: IgnorePointer(
                                ignoring: distributors.isEmpty,
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    isExpanded: true,
                                    isDense: true,
                                    value: isValidSelection ? currentSelected : null,
                                    hint: Text(
                                      distributors.isEmpty ? "No Distributors Available" : "Select Distributor",
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: distributors.isEmpty ? Colors.red.shade400 : Colors.grey,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    icon: const Icon(Icons.keyboard_arrow_down, color: AppColors.primary, size: 20),
                                    items: distributors.map((d) {
                                      final name = d["distributor_name"]?.toString() ?? "";
                                      return DropdownMenuItem<String>(
                                        value: name,
                                        child: Text(
                                          name,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.black87,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      );
                                    }).toList(),
                                    onChanged: (val) {
                                      if (val != null) {
                                        final found = distributors.firstWhere(
                                          (d) => d["distributor_name"] == val,
                                          orElse: () => <String, dynamic>{},
                                        );
                                        final distId = int.tryParse(found["distributor_id"]?.toString() ?? "");
                                        appState.setSelectedDistributor(val, distId);
                                      } else {
                                        appState.setSelectedDistributor(null, null);
                                      }
                                    },
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.button,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          elevation: 1,
                        ),
                        onPressed: () {
                          if (distributors.isEmpty) {
                            ScaffoldMessenger.of(context).hideCurrentSnackBar();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: const Text("No distributors available. Please refresh or contact admin."),
                                action: SnackBarAction(
                                  label: "REFRESH",
                                  textColor: Colors.amberAccent,
                                  onPressed: () async {
                                    ScaffoldMessenger.of(context).hideCurrentSnackBar();
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text("Refreshing distributors..."),
                                        duration: Duration(seconds: 2),
                                      ),
                                    );
                                    await homeProvider.loadDistributors(appState);
                                  },
                                ),
                                duration: const Duration(seconds: 3),
                              ),
                            );
                            return;
                          }
                          if (appState.selectedDistributor == null) {
                            ScaffoldMessenger.of(context).hideCurrentSnackBar();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text("Please select a distributor first."),
                                duration: Duration(seconds: 3),
                              ),
                            );
                            return;
                          }
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => SecondaryStockUpdateScreen(
                                initialDistributorId: appState.selectedDistributorId,
                                initialDistributorName: appState.selectedDistributor,
                              ),
                            ),
                          );
                        },
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              "GO",
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            SizedBox(width: 4),
                            Icon(Icons.arrow_forward_ios, size: 12),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),

            const SizedBox(height: 10),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.grey.shade200,
                  width: 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.black.withOpacity(0.06),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Column(
                  children: [
                    // Header container with neat styling
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      color: Colors.grey.shade50,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 4,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Text(
                                "CALL SUMMARY",
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.black,
                                  letterSpacing: 1.0,
                                ),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                            height: 32,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.grey.shade300),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.04),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: _selectedSummaryType,
                                icon: const Icon(Icons.arrow_drop_down, color: AppColors.primary),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.black,
                                ),
                                onChanged: (String? newValue) {
                                  if (newValue != null) {
                                    setState(() {
                                      _selectedSummaryType = newValue;
                                    });
                                  }
                                },
                                items: const [
                                  DropdownMenuItem(
                                    value: "Daily",
                                    child: Text("DAILY"),
                                  ),
                                  DropdownMenuItem(
                                    value: "Monthly",
                                    child: Text("MONTHLY"),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, thickness: 1, color: Color(0xFFEEEEEE)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
                      child: Consumer<HomeProvider>(
                        builder: (context, provider, _) {
                          final hasDistributor = appState.selectedDistributor != null;

                          if (provider.isSummaryLoading || provider.isMonthlySummaryLoading) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 20),
                              child: LogoProgressIndicator(size: 45),
                            );
                          }

                          if (!hasDistributor) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 24),
                              child: Center(
                                child: Text(
                                  "Please select a distributor to view call summary",
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.grey,
                                  ),
                                ),
                              ),
                            );
                          }

                          // Daily Call Summary
                          final dailySummary = provider.dailyCallSummary;
                          final dailyTarget = (dailySummary?["target_calls"] ?? 0).toDouble();
                          final dailyProductive = (dailySummary?["productive_calls"] ?? 0).toDouble();

                          // Monthly Call Summary
                          final monthlySummary = provider.monthlyCallSummary;
                          final monthlyTarget = (monthlySummary?["target_calls"] ?? 0).toDouble();
                          final monthlyProductive = (monthlySummary?["productive_calls"] ?? 0).toDouble();

                          // Target values from API
                          final targets = provider.targetsData;
                          
                          // Daily targets from API (daily_target map)
                          final dailyTargetMap = targets?["daily_target"] as Map<String, dynamic>?;
                          final dailyTcTarget = double.tryParse(dailyTargetMap?["tc_target"]?.toString() ?? "25") ?? 25.0;
                          final dailyPcTarget = double.tryParse(dailyTargetMap?["pc_target"]?.toString() ?? "12") ?? 12.0;

                          // Monthly targets from API (monthly_target map)
                          final monthlyTargetMap = targets?["monthly_target"] as Map<String, dynamic>?;
                          final monthlyTcTarget = double.tryParse(monthlyTargetMap?["tc_target"]?.toString() ?? "600") ?? 600.0;
                          final monthlyPcTarget = double.tryParse(monthlyTargetMap?["pc_target"]?.toString() ?? "300") ?? 300.0;

                          // Dynamic total targets (removing static/assumed values)
                          final dailyTotalTarget = dailyTarget > dailyTcTarget ? dailyTarget : dailyTcTarget;
                          final dailyProductiveTotalTarget = dailyProductive > dailyPcTarget ? dailyProductive : dailyPcTarget;

                          final monthlyTotalTarget = monthlyTarget > monthlyTcTarget ? monthlyTarget : monthlyTcTarget;
                          final monthlyProductiveTotalTarget = monthlyProductive > monthlyPcTarget ? monthlyProductive : monthlyPcTarget;

                          if (_selectedSummaryType == "Daily") {
                            return Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: DonutChart(
                                      value: dailyTarget,
                                      total: dailyTotalTarget,
                                      label: "Total Calls",
                                      color: Colors.green,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: DonutChart(
                                      value: dailyProductive,
                                      total: dailyProductiveTotalTarget,
                                      label: "Target Productive",
                                      color: Colors.green,
                                    ),
                                  ),
                                ),
                              ],
                            );
                          } else {
                            return Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: DonutChart(
                                      value: monthlyTarget,
                                      total: monthlyTotalTarget,
                                      label: "Total Calls",
                                      color: Colors.green,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: DonutChart(
                                      value: monthlyProductive,
                                      total: monthlyProductiveTotalTarget,
                                      label: "Target Productive",
                                      color: Colors.green,
                                    ),
                                  ),
                                ),
                              ],
                            );
                          }
                        },
                      ),
                    ),
                    const Divider(height: 1, thickness: 0.5, color: Color(0xFFE0E0E0), indent: 16, endIndent: 16),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: GestureDetector(
                          onTap: () {
                            if (AccessValidator.validate(
                              context: context,
                              isOnline: appState.isOnline,
                              hasDistributor: appState.selectedDistributor != null,
                              checkDistributor: true,
                              isLeave: false,
                            )) {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => const ProductivityScreen(),
                                ),
                              );
                            }
                          },
                          child: Text(
                            "VIEW DETAILS >>",
                            style: TextStyle(
                              color: (appState.isOnline && appState.selectedDistributor != null)
                                  ? AppColors.primary
                                  : Colors.grey,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),

            Container(
              margin: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.grey.shade200,
                  width: 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.black.withOpacity(0.06),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Consumer<HomeProvider>(
                  builder: (context, provider, _) {
                    return Column(
                      children: [
                        // Header container with neat styling
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          color: Colors.grey.shade50,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 4,
                                    height: 16,
                                    decoration: BoxDecoration(
                                      color: AppColors.primary,
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    "PERFORMANCE OVERVIEW",
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.black,
                                      letterSpacing: 1.2,
                                    ),
                                  ),
                                ],
                              ),
                              if (provider.selectedCountsFilter == "custom" && provider.customCountsRange != null)
                                Text(
                                  "${DateFormat('dd/MM').format(provider.customCountsRange!.start)} - ${DateFormat('dd/MM').format(provider.customCountsRange!.end)}",
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.grey,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const Divider(height: 1, thickness: 1, color: Color(0xFFEEEEEE)),
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  _buildFilterChip(context, provider, appState, "today", "TODAY"),
                                  const SizedBox(width: 8),
                                  _buildFilterChip(context, provider, appState, "month", "THIS MONTH"),
                                  const SizedBox(width: 8),
                                  _buildFilterChip(context, provider, appState, "custom", "CUSTOM"),
                                ],
                              ),
                              const SizedBox(height: 16),
                              if (provider.isCountsLoading)
                                const SizedBox(
                                  height: 120,
                                  child: LogoProgressIndicator(size: 45),
                                )
                              else if (appState.selectedDistributor == null)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 24),
                                  child: Center(
                                    child: Text(
                                      "Please select a distributor to view performance overview",
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ),
                                )
                              else ...[
                                (() {
                                  final counts = provider.dashboardCounts ?? {};
                                  final newOutlets = counts["new_outlets"] ?? 0;
                                  final outletVisits = counts["outlet_visits"] ?? 0;
                                  final pobsDone = counts["pobs_done"] ?? 0;
                                  final pobSaleValue = counts["pob_sale_value"] ?? 0.0;

                                  final targets = provider.targetsData ?? {};
                                  Map<String, dynamic>? selectedTargetMap;
                                  if (provider.selectedCountsFilter == "today") {
                                    selectedTargetMap = targets["daily_target"] as Map<String, dynamic>?;
                                  } else if (provider.selectedCountsFilter == "month") {
                                    selectedTargetMap = targets["monthly_target"] as Map<String, dynamic>?;
                                  }

                                  final newOutletsTarget = selectedTargetMap?["new_outlets_target"]?.toString();
                                  final outletVisitsTarget = selectedTargetMap?["outlet_visits_target"]?.toString();
                                  final saleValueTarget = selectedTargetMap?["sale_value_target"];
                                  
                                  String? saleValueTargetStr;
                                  if (saleValueTarget != null) {
                                    final val = double.tryParse(saleValueTarget.toString()) ?? 0.0;
                                    saleValueTargetStr = "₹ ${val.toStringAsFixed(2)}";
                                  }

                                  return GridView.count(
                                    crossAxisCount: 2,
                                    shrinkWrap: true,
                                    physics: const NeverScrollableScrollPhysics(),
                                    crossAxisSpacing: 12,
                                    mainAxisSpacing: 12,
                                    childAspectRatio: 1.2,
                                    children: [
                                      _buildMetricTile(
                                        "NEW OUTLETS",
                                        newOutlets.toString(),
                                        Icons.storefront,
                                        Colors.blue.shade700,
                                        targetValue: newOutletsTarget,
                                      ),
                                      _buildMetricTile(
                                        "OUTLET VISITS",
                                        outletVisits.toString(),
                                        Icons.pin_drop_outlined,
                                        Colors.orange.shade800,
                                        targetValue: outletVisitsTarget,
                                      ),
                                      _buildMetricTile(
                                        "POBS DONE",
                                        pobsDone.toString(),
                                        Icons.description_outlined,
                                        Colors.purple.shade700,
                                      ),
                                      _buildMetricTile(
                                        "SALE VALUE",
                                        "₹ ${double.tryParse(pobSaleValue.toString())?.toStringAsFixed(2) ?? "0.00"}",
                                        Icons.currency_rupee,
                                        AppColors.green,
                                        targetValue: saleValueTargetStr,
                                      ),
                                    ],
                                  );
                                })(),
                              ],
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),

            const SizedBox(height: 20),

            Consumer<HomeProvider>(
              builder: (context, provider, _) {
                if (provider.isAttendanceLoading) {
                  return const LogoProgressIndicator(size: 40);
                }

                if (provider.todayAttendance == null) {
                  if (appState.isOnline && provider.localCheckInTime != null) {
                    final checkInTime = provider.localCheckInTime!;
                    final diff = DateTime.now().difference(checkInTime);
                    final totalHours = diff.inMinutes / 60.0;
                    final workingHours = totalHours.toStringAsFixed(1);
                    return Column(
                      children: [
                        Text(
                          "CHECK-IN: ${DateFormatter.formatDateTime(checkInTime.toIso8601String())}",
                          style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          "WORKING HOURS: $workingHours hrs",
                          style: const TextStyle(fontSize: 13),
                        ),
                      ],
                    );
                  }
                  return const Text("NO ATTENDANCE DATA");
                }

                final data = provider.todayAttendance!;
                final sessions = data["sessions"] ?? [];

                double totalHours = 0.0;
                String checkIn = "-";
                bool hasActiveSession = false;

                final today = DateTime.now();

                // Separate completed sessions and find the single latest active session
                Map<String, dynamic>? latestActiveSession;

                for (var session in sessions) {
                  final sCheckIn = session["check_in"];
                  // Only count sessions from today
                  if (sCheckIn != null) {
                    try {
                      final sessionDate = DateTime.parse(sCheckIn.toString()).toLocal();
                      if (sessionDate.year != today.year ||
                          sessionDate.month != today.month ||
                          sessionDate.day != today.day) {
                        continue;
                      }
                    } catch (_) {}
                  }

                  final sCheckOut = session["check_out"];
                  final sHours = double.tryParse(session["working_hours"]?.toString() ?? "0") ?? 0.0;

                  if (sCheckOut != null) {
                    // Completed session — add its recorded working hours
                    totalHours += sHours;
                  } else {
                    // Active (no check-out) — keep only the latest one
                    if (sCheckIn != null) {
                      latestActiveSession = session;
                    }
                  }
                }

                // Add elapsed time for the active session only when online
                if (appState.isOnline && latestActiveSession != null) {
                  final sCheckIn = latestActiveSession["check_in"];
                  checkIn = sCheckIn;
                  hasActiveSession = true;
                  try {
                    final checkInTime = DateTime.parse(sCheckIn.toString()).toLocal();
                    final diff = DateTime.now().difference(checkInTime);
                    totalHours += diff.inMinutes / 60.0;
                  } catch (e) {
                    totalHours += double.tryParse(latestActiveSession["working_hours"]?.toString() ?? "0") ?? 0.0;
                  }
                }

                if (appState.isOnline && !hasActiveSession && provider.localCheckInTime != null) {
                  final checkInTime = provider.localCheckInTime!;
                  final diff = DateTime.now().difference(checkInTime);
                  totalHours += diff.inMinutes / 60.0;
                  if (checkIn == "-") {
                    checkIn = checkInTime.toIso8601String();
                  }
                }

                if (sessions.isNotEmpty && checkIn == "-") {
                  checkIn = sessions.last["check_in"] ?? "-";
                }

                String workingHours = totalHours.toStringAsFixed(1);

                return Column(
                  children: [
                    Text(
                      "CHECK-IN: ${checkIn != "-" ? DateFormatter.formatDateTime(checkIn) : "-"}",
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "WORKING HOURS: $workingHours hrs",
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                );
              },
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: ActionBox(
                      Icons.access_time,
                      "ATTENDANCE",
                      enabled: appState.isOnline && appState.selectedDistributor != null,
                      onTap: () {
                        if (AccessValidator.validate(
                          context: context,
                          isOnline: appState.isOnline,
                          hasDistributor: appState.selectedDistributor != null,
                          checkDistributor: true,
                          isLeave: false,
                        )) {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const AttendanceScreen(),
                            ),
                          );
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ActionBox(
                      Icons.receipt,
                      "USER\nTRANSACTIONS",
                      enabled: appState.isOnline && appState.selectedDistributor != null,
                      onTap: () {
                        if (AccessValidator.validate(
                          context: context,
                          isOnline: appState.isOnline,
                          hasDistributor: appState.selectedDistributor != null,
                          checkDistributor: true,
                          isLeave: false,
                        )) {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const UserTransactionScreen(),
                            ),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Row(
                children: [
                  const Spacer(flex: 1),
                  Expanded(
                    flex: 2,
                    child: ActionBox(
                      Icons.event_available_outlined,
                      "LEAVE\nMANAGEMENT",
                      enabled: appState.canShowLeaveManagement,
                      onTap: () {
                        if (!appState.canShowLeaveManagement) {
                          AccessValidator.showLeaveManagementBlockedDialog(context);
                          return;
                        }
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const SalesPortalScreen(),
                          ),
                        );
                      },
                    ),
                  ),
                  const Spacer(flex: 1),
                ],
              ),
            ),
            if (appState.userRole == 'AM' || appState.userRole == 'ASM' || appState.userRole == 'RM' || appState.userRole == 'RSM') ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: [
                    Container(
                      width: 4,
                      height: 18,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      "TEAM & MANAGEMENT",
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: (appState.userRole == 'RM' || appState.userRole == 'RSM' ? Colors.purple : Colors.orange).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: (appState.userRole == 'RM' || appState.userRole == 'RSM' ? Colors.purple : Colors.orange).withValues(alpha: 0.3),
                        ),
                      ),
                      child: Text(
                        RoleHelper.formatRole(appState.userRole ?? "ASM"),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: appState.userRole == 'RM' || appState.userRole == 'RSM' ? Colors.purple.shade700 : Colors.orange.shade800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: ActionBox(
                        Icons.trending_up,
                        "MY TEAM\nPROGRESS",
                        enabled: appState.isOnline,
                        onTap: () {
                          if (!appState.isOnline) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text("Please turn on attendance first.")),
                            );
                            return;
                          }
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const MyTeamProgressScreen()),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ActionBox(
                        Icons.people_outline,
                        "TEAM\nATTENDANCE",
                        enabled: appState.isOnline,
                        onTap: () {
                          if (!appState.isOnline) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text("Please turn on attendance first.")),
                            );
                            return;
                          }
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const TeamAttendanceScreen()),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: ActionBox(
                        Icons.edit_location_alt_outlined,
                        "OUTLET GEO\nREQUESTS",
                        enabled: appState.isOnline,
                        onTap: () {
                          if (!appState.isOnline) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text("Please turn on attendance first.")),
                            );
                            return;
                          }
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const OutletGeoRequestsScreen()),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ActionBox(
                        Icons.stars_rounded,
                        "FOCUSED BRAND\nREQUESTS",
                        enabled: appState.isOnline,
                        onTap: () {
                          if (!appState.isOnline) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text("Please turn on attendance first.")),
                            );
                            return;
                          }
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const FocusedBrandRequestsScreen()),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
          ],
        ),
      ),
    ),
    );
  }

  Widget _buildFilterChip(
    BuildContext context,
    HomeProvider provider,
    AppStateProvider appState,
    String filterCode,
    String label,
  ) {
    final isSelected = provider.selectedCountsFilter == filterCode;
    return Expanded(
      child: GestureDetector(
        onTap: () async {
          if (filterCode == "custom") {
            final picked = await showDateRangePicker(
              context: context,
              firstDate: DateTime(2020),
              lastDate: DateTime.now().add(const Duration(days: 365)),
              initialDateRange: provider.customCountsRange ??
                  DateTimeRange(
                    start: DateTime.now().subtract(const Duration(days: 7)),
                    end: DateTime.now(),
                  ),
              builder: (context, child) {
                return Theme(
                  data: Theme.of(context).copyWith(
                    colorScheme: const ColorScheme.light(
                      primary: AppColors.button,
                      onPrimary: Colors.white,
                      onSurface: AppColors.black,
                    ),
                  ),
                  child: child!,
                );
              },
            );
            if (picked != null) {
              provider.setCountsFilter("custom", range: picked);
            }
          } else {
            provider.setCountsFilter(filterCode);
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.button : Colors.grey.shade200,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isSelected ? AppColors.button : Colors.grey.shade400,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : Colors.grey.shade800,
                fontWeight: FontWeight.bold,
                fontSize: 11,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMetricTile(
    String title,
    String value,
    IconData icon,
    Color color, {
    String? targetValue,
  }) {
    final isPrice = value.contains('₹');
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: color.withValues(alpha: 0.45),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.22),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 18,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: isPrice ? 16 : 20,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ),
          if (targetValue != null && targetValue.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              "Target: $targetValue",
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey.shade600,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }
}