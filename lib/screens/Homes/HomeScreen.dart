import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../User_transactions/UserTransactionScreen.dart';
import '../../constants/app_colors.dart';
import '../../utilities/wavy_app_bar.dart';
import '../../permissions/AccessValidator.dart';
import '../../permissions/AppStateProvider.dart';
import '../../profile.dart';
import '../attendance/Attendancescreen.dart';
import '../distribution_list/DistributorStockScreen.dart';
import '../productivity/ProductivityScreen.dart';
import 'HomeProvider.dart';
import 'main_tab_provider.dart';
import 'widgets/DonutChart.dart';
import '../../utilities/date_formatter.dart';
import '../../permissions/SessionManager.dart';
import '../attendance/TeamAttendanceScreen.dart';
import '../distribution_list/VisitsScreen.dart';
import '../tour_plan/tour_plan_helpers.dart';
import '../tour_plan/tour_plan_provider.dart';
import '../tour_plan/tour_plan_screen.dart';
import '../../services/offline_sync_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  MainTabProvider? _tabProvider;
  String _selectedSummaryType = "Monthly";
  int _pendingOfflineCount = 0;
  bool _isSyncing = false;
  late AnimationController _syncAnimController;

  void _onTabChanged() {
    if (_tabProvider?.currentIndex == 0) {
      _refreshData();
    }
  }

  Future<void> _checkPendingOffline() async {
    final count = await OfflineSyncService.getPendingCount();
    if (mounted) {
      setState(() {
        _pendingOfflineCount = count;
      });
    }
  }

  Future<void> _refreshData() async {
    if (!mounted) return;
    _checkPendingOffline();
    final homeProvider = Provider.of<HomeProvider>(context, listen: false);
    final appState = Provider.of<AppStateProvider>(context, listen: false);

    // Batch 1: Attendance & Targets (2 parallel calls)
    await Future.wait([
      homeProvider.fetchTodayAttendance(),
      homeProvider.fetchTargets(),
    ]);

    if (!mounted) return;
    // Batch 2: Calls Info & Dashboard Counts (3 parallel calls)
    await Future.wait([
      homeProvider.fetchDailyCallSummary(appState.selectedDistributorId),
      homeProvider.fetchMonthlyCallSummary(appState.selectedDistributorId),
      homeProvider.fetchDashboardCounts(distributorId: appState.selectedDistributorId),
      if (appState.userRole != 'RM') context.read<TourPlanProvider>().fetchTodayPlan(),
    ]);
  }

  @override
  void initState() {
    super.initState();
    _syncAnimController = AnimationController(
      duration: const Duration(milliseconds: 900),
      vsync: this,
    );

    Future.microtask(() async {
      if (!mounted) return;
      _checkPendingOffline();
      final homeProvider = Provider.of<HomeProvider>(context, listen: false);
      final appState = Provider.of<AppStateProvider>(context, listen: false);

      await homeProvider.loadDistributors(appState);
      await homeProvider.initializeAttendance(appState);

      if (!mounted) return;
      // Batch 1: Attendance & Targets (2 parallel calls)
      await Future.wait([
        homeProvider.fetchTodayAttendance(),
        homeProvider.fetchTargets(),
      ]);

      if (!mounted) return;
      // Batch 2: Calls Info & Dashboard Counts (3 parallel calls)
      await Future.wait([
        homeProvider.fetchDailyCallSummary(appState.selectedDistributorId),
        homeProvider.fetchMonthlyCallSummary(appState.selectedDistributorId),
        homeProvider.fetchDashboardCounts(distributorId: appState.selectedDistributorId),
      ]);

      final role = await SessionManager.getUserRole();
      if (!mounted) return;
      appState.setUserRole(role);

      if (appState.userRole != 'RM') {
        context.read<TourPlanProvider>().fetchTodayPlan();
      }

      _tabProvider = Provider.of<MainTabProvider>(context, listen: false);
      _tabProvider?.addListener(_onTabChanged);
    });
  }

  @override
  void dispose() {
    _tabProvider?.removeListener(_onTabChanged);
    _syncAnimController.dispose();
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
                      success = await homeProvider.checkIn();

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

                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(homeProvider.message ?? "")),
                    );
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

          const SizedBox(width: 12),
        ],
      ),

      body: SingleChildScrollView(
        child: Column(
          children: [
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
                          if (provider.isSummaryLoading || provider.isMonthlySummaryLoading) {
                            return const Center(
                              child: Padding(
                                padding: EdgeInsets.symmetric(vertical: 20),
                                child: CircularProgressIndicator(),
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
                            if (!appState.isOnline) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text("Please turn on attendance first"),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                              return;
                            }
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const ProductivityScreen(),
                              ),
                            );
                          },
                          child: Text(
                            "VIEW DETAILS >>",
                            style: TextStyle(
                              color: appState.isOnline ? AppColors.primary : Colors.grey,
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

            // Server Data Sync Section
            _buildSyncCard(),

            const SizedBox(height: 20),

            // Today's Tour Plan Card (SO / AM)
            if (appState.userRole != 'RM') ...[
              _buildTodayTourPlanCard(),
              const SizedBox(height: 20),
            ],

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
                                  child: Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                )
                              else if (provider.dashboardCounts == null)
                                const SizedBox(
                                  height: 120,
                                  child: Center(
                                    child: Text(
                                      "NO DATA AVAILABLE",
                                      style: TextStyle(color: Colors.grey, fontSize: 12, fontWeight: FontWeight.bold),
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
                                        onTap: () {
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) => const VisitsScreen(),
                                            ),
                                          );
                                        },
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
                  return const CircularProgressIndicator();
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

                // Add elapsed time for the single latest active session only
                if (latestActiveSession != null) {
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
                      enabled: appState.isOnline,
                      onTap: () {
                        if (AccessValidator.validate(
                          context: context,
                          isOnline: appState.isOnline,
                          hasDistributor: appState.selectedDistributor != null,
                          checkDistributor: false,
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
                      enabled: appState.isOnline,
                      onTap: () {
                        if (AccessValidator.validate(
                          context: context,
                          isOnline: appState.isOnline,
                          hasDistributor: appState.selectedDistributor != null,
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
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: ActionBox(
                      Icons.inventory_2_outlined,
                      "SECONDARY\nSTOCK UPDATE",
                      enabled: appState.isOnline,
                      onTap: () {
                        if (AccessValidator.validate(
                          context: context,
                          isOnline: appState.isOnline,
                          hasDistributor: appState.selectedDistributor != null,
                          checkDistributor: false,
                          isLeave: false,
                        )) {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const SecondaryStockUpdateScreen(),
                            ),
                          );
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: (appState.userRole == 'AM' || appState.userRole == 'RM')
                        ? ActionBox(
                            Icons.group,
                            "TEAM\nATTENDANCE",
                            enabled: appState.isOnline,
                            onTap: () {
                              if (AccessValidator.validate(
                                context: context,
                                isOnline: appState.isOnline,
                                hasDistributor: appState.selectedDistributor != null,
                                checkDistributor: false,
                                isLeave: false,
                              )) {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const TeamAttendanceScreen(),
                                  ),
                                );
                              }
                            },
                          )
                        : ActionBox(
                            Icons.calendar_month_rounded,
                            "TOUR\nPLAN",
                            enabled: true,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const TourPlanScreen(),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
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
              provider.setCountsFilter("custom", range: picked, distributorId: appState.selectedDistributorId);
            }
          } else {
            provider.setCountsFilter(filterCode, distributorId: appState.selectedDistributorId);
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
    VoidCallback? onTap,
  }) {
    final isPrice = value.contains('₹');
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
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
      ),
    );
  }

  Widget _buildTodayTourPlanCard() {
    return Consumer<TourPlanProvider>(
      builder: (context, provider, _) {
        final today = provider.todayPlan;
        final isField = (today?.workType ?? 'field') == 'field';

        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => TourPlanScreen(
                  initialTabIndex: (today != null && today.hasPlan) ? 1 : 0,
                ),
              ),
            );
          },
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 12),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.grey.shade200),
              boxShadow: [
                BoxShadow(
                  color: AppColors.black.withValues(alpha: 0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppColors.button.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.calendar_month_rounded,
                    color: AppColors.button,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "TODAY'S TOUR PLAN",
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.black,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        provider.isTodayLoading && today == null
                            ? "Loading..."
                            : today == null || !today.hasPlan
                                ? "No plan scheduled"
                                : isField
                                    ? "${today.beatName ?? 'Field Work'} • ${today.visited}/${today.total}"
                                    : TourPlanHelpers.workTypeLabel(today.workType ?? 'field'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                      ),
                    ],
                  ),
                ),
                if (today != null && today.hasPlan) ...[
                  const SizedBox(width: 6),
                  TourPlanHelpers.statusBadge(today.planStatus, compact: true),
                ],
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right_rounded, color: Colors.grey),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSyncCard() {
    final hasPending = _pendingOfflineCount > 0;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasPending ? Colors.amber.shade400 : Colors.grey.shade200,
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: hasPending
                ? Colors.amber.withValues(alpha: 0.12)
                : AppColors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          children: [
            // Header Bar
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
                          color: hasPending ? Colors.deepOrange : AppColors.primary,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        "ONLINE SYNC",
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppColors.black,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _isSyncing
                          ? AppColors.primary.withValues(alpha: 0.1)
                          : hasPending
                              ? Colors.amber.shade50
                              : Colors.green.shade50,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: _isSyncing
                            ? AppColors.primary.withValues(alpha: 0.3)
                            : hasPending
                                ? Colors.amber.shade400
                                : Colors.green.shade300,
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_isSyncing) ...[
                          const SizedBox(
                            width: 10,
                            height: 10,
                            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            "SAVING...",
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                          ),
                        ] else if (hasPending) ...[
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: Colors.deepOrange,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            "$_pendingOfflineCount NOT SAVED",
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Colors.deepOrange,
                            ),
                          ),
                        ] else ...[
                          const Icon(Icons.check_circle_rounded, size: 12, color: Colors.green),
                          const SizedBox(width: 4),
                          Text(
                            "ALL SAVED",
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Colors.green.shade700,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, thickness: 1, color: Color(0xFFEEEEEE)),

            // Card Body
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  // Status Info Container
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: hasPending
                            ? [
                                const Color(0xFFFFF8E1),
                                const Color(0xFFFFF3E0),
                              ]
                            : [
                                const Color(0xFFE8F5E9),
                                const Color(0xFFF1F8E9),
                              ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: hasPending ? Colors.amber.shade300 : Colors.green.shade200,
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: _isSyncing
                                  ? [AppColors.primary, AppColors.button]
                                  : hasPending
                                      ? [Colors.orange.shade700, Colors.deepOrange.shade600]
                                      : [Colors.green.shade600, Colors.teal.shade700],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: (hasPending ? Colors.deepOrange : Colors.green).withValues(alpha: 0.2),
                                blurRadius: 4,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Center(
                            child: _isSyncing
                                ? RotationTransition(
                                    turns: _syncAnimController,
                                    child: const Icon(Icons.sync, color: Colors.white, size: 20),
                                  )
                                : Icon(
                                    hasPending ? Icons.cloud_upload_outlined : Icons.cloud_done_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _isSyncing
                                ? "Saving your entries online..."
                                : hasPending
                                    ? "$_pendingOfflineCount entries not yet saved online"
                                    : "All your data is saved",
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Actions
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 42,
                          decoration: BoxDecoration(
                            gradient: _isSyncing
                                ? LinearGradient(colors: [Colors.grey.shade400, Colors.grey.shade400])
                                : const LinearGradient(
                                    colors: [AppColors.primary, AppColors.button],
                                    begin: Alignment.centerLeft,
                                    end: Alignment.centerRight,
                                  ),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: _isSyncing
                                ? []
                                : [
                                    BoxShadow(
                                      color: AppColors.primary.withValues(alpha: 0.3),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                          ),
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                            ),
                            onPressed: _isSyncing
                                ? null
                                : () async {
                                    setState(() => _isSyncing = true);
                                    _syncAnimController.repeat();
                                    try {
                                      await OfflineSyncService.syncAll(context: context);
                                      await _refreshData();
                                      await _checkPendingOffline();
                                    } finally {
                                      if (mounted) {
                                        _syncAnimController.stop();
                                        _syncAnimController.reset();
                                        setState(() => _isSyncing = false);
                                      }
                                    }
                                  },
                            icon: _isSyncing
                                ? RotationTransition(
                                    turns: _syncAnimController,
                                    child: const Icon(Icons.sync, color: Colors.white, size: 18),
                                  )
                                : const Icon(Icons.cloud_sync_outlined, color: Colors.white, size: 18),
                            label: Text(
                              _isSyncing ? "SAVING..." : "SYNC NOW",
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (hasPending) ...[
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 42,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              backgroundColor: Colors.red.shade50.withValues(alpha: 0.5),
                              side: BorderSide(color: Colors.red.shade200),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                            ),
                            onPressed: () {
                              showDialog(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text("Remove Unsaved Records?"),
                                  content: Text(
                                    "Are you sure you want to remove the $_pendingOfflineCount records that could not be saved online?",
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(ctx),
                                      child: const Text("CANCEL"),
                                    ),
                                    TextButton(
                                      onPressed: () async {
                                        Navigator.pop(ctx);
                                        await OfflineSyncService.clearAllPending();
                                        await _checkPendingOffline();
                                        if (mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            const SnackBar(content: Text("Unsaved records removed.")),
                                          );
                                        }
                                      },
                                      child: const Text("REMOVE", style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                                    ),
                                  ],
                                ),
                              );
                            },
                            icon: const Icon(Icons.delete_outline, color: Colors.red, size: 16),
                            label: const Text(
                              "REMOVE",
                              style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 11),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}