import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/tour_plan_models.dart';
import '../../services/api_services.dart';

class TourPlanProvider extends ChangeNotifier {
  // Month / Calendar state
  String _selectedMonth = DateFormat('yyyy-MM').format(DateTime.now());
  TourPlanMonthResponse? monthData;
  bool isMonthLoading = false;
  String? monthError;

  // Manager viewing context (null => own plan)
  int? viewingUserId;
  String? viewingUserName;

  // Day detail state
  TourPlanDayDetail? dayDetail;
  bool isDayLoading = false;
  String? dayError;

  // Beats & Outlets state (used in Editor)
  List<TourPlanBeat> beats = [];
  bool isBeatsLoading = false;
  String? beatsError;

  // Outlet cache keyed by beat_id for current editor session
  final Map<int, List<TourPlanBeatOutlet>> outletsByBeat = {};
  final Set<int> loadingBeatIds = {};
  String? outletsError;

  // Today's plan state
  TourPlanTodayResponse? todayPlan;
  bool isTodayLoading = false;
  String? todayError;

  // Team plans state (AM / RM)
  String _teamMonth = DateFormat('yyyy-MM').format(DateTime.now());
  String teamStatusFilter = '';
  TourPlanTeamResponse? teamData;
  bool isTeamLoading = false;
  String? teamError;

  // Action / mutation state
  bool isSubmitting = false;

  String get selectedMonth => _selectedMonth;
  String get teamMonth => _teamMonth;

  static String formatMonth(DateTime dt) => DateFormat('yyyy-MM').format(dt);
  static String formatDate(DateTime dt) => DateFormat('yyyy-MM-dd').format(dt);

  static DateTime parseMonth(String monthStr) {
    final parts = monthStr.split('-');
    if (parts.length == 2) {
      final y = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      if (y != null && m != null && m >= 1 && m <= 12) {
        return DateTime(y, m, 1);
      }
    }
    final now = DateTime.now();
    return DateTime(now.year, now.month, 1);
  }

  static String shiftMonth(String monthStr, int delta) {
    final dt = parseMonth(monthStr);
    return formatMonth(DateTime(dt.year, dt.month + delta, 1));
  }

  // ==================== 1.1 MONTH PLAN ====================
  Future<void> fetchMonthPlan({
    String? month,
    int? userId,
    String? userName,
    bool updateViewingContext = false,
  }) async {
    if (month != null && month.trim().isNotEmpty) {
      _selectedMonth = month.trim();
    }
    if (updateViewingContext) {
      viewingUserId = userId;
      viewingUserName = userName;
    }

    isMonthLoading = true;
    monthError = null;
    notifyListeners();

    try {
      final res = await ApiServices.getTourPlanMonth(
        month: _selectedMonth,
        userId: viewingUserId,
      );
      final parsed = TourPlanMonthResponse.fromJson(res);
      if (parsed.status) {
        monthData = parsed;
        if (parsed.month.isNotEmpty) {
          _selectedMonth = parsed.month;
        }
        monthError = null;
      } else {
        monthError = parsed.message ?? 'Failed to load tour plan.';
      }
    } catch (e) {
      monthError = 'Failed to load tour plan.';
    } finally {
      isMonthLoading = false;
      notifyListeners();
    }
  }

  // ==================== 1.2 ONE DAY ====================
  Future<TourPlanDayDetail?> fetchDayDetail(String date, {int? userId}) async {
    isDayLoading = true;
    dayError = null;
    dayDetail = null;
    notifyListeners();

    try {
      final res = await ApiServices.getTourPlanDay(
        date: date,
        userId: userId ?? viewingUserId,
      );
      if (res['status'] == true) {
        final rawDay = res['day'];
        if (rawDay is Map) {
          dayDetail = TourPlanDayDetail.fromJson(Map<String, dynamic>.from(rawDay));
        } else {
          dayDetail = null;
        }
      } else {
        dayError = res['message']?.toString() ?? 'Failed to load day details.';
      }
    } catch (e) {
      dayError = 'Failed to load day details.';
    } finally {
      isDayLoading = false;
      notifyListeners();
    }
    return dayDetail;
  }

  // ==================== 1.3 BEAT LIST ====================
  Future<void> fetchBeats({int? userId, bool force = false}) async {
    if (!force && beats.isNotEmpty && userId == viewingUserId) return;
    isBeatsLoading = true;
    beatsError = null;
    notifyListeners();

    try {
      final res = await ApiServices.getTourPlanBeats(userId: userId ?? viewingUserId);
      if (res['status'] == true) {
        final rawBeats = res['beats'];
        beats = rawBeats is List
            ? rawBeats
                .whereType<Map>()
                .map((e) => TourPlanBeat.fromJson(Map<String, dynamic>.from(e)))
                .toList()
            : [];
      } else {
        beats = [];
        beatsError = res['message']?.toString() ?? 'Failed to load beats.';
      }
    } catch (e) {
      beats = [];
      beatsError = 'Failed to load beats.';
    } finally {
      isBeatsLoading = false;
      notifyListeners();
    }
  }

  List<String> get beatRegions {
    final set = beats.map((b) => b.region).where((r) => r.isNotEmpty).toSet();
    final list = set.toList()..sort();
    return list;
  }

  List<String> areasForRegion(String? region) {
    final set = beats
        .where((b) => region == null || region.isEmpty || b.region == region)
        .map((b) => b.area)
        .where((a) => a.isNotEmpty)
        .toSet();
    final list = set.toList()..sort();
    return list;
  }

  List<String> hqsForFilter({String? region, String? area}) {
    final set = beats
        .where((b) =>
            (region == null || region.isEmpty || b.region == region) &&
            (area == null || area.isEmpty || b.area == area))
        .map((b) => b.hq)
        .where((h) => h.isNotEmpty)
        .toSet();
    final list = set.toList()..sort();
    return list;
  }

  List<TourPlanBeat> beatsForFilter({String? region, String? area, String? hq}) {
    return beats
        .where((b) =>
            (region == null || region.isEmpty || b.region == region) &&
            (area == null || area.isEmpty || b.area == area) &&
            (hq == null || hq.isEmpty || b.hq == hq))
        .toList();
  }

  // ==================== 1.4 OUTLET LIST ====================
  void clearOutletsCache() {
    outletsByBeat.clear();
    loadingBeatIds.clear();
    outletsError = null;
    notifyListeners();
  }

  Future<List<TourPlanBeatOutlet>> fetchOutletsForBeat({
    required int beatId,
    String? date,
    String? month,
    int? userId,
    bool force = false,
  }) async {
    if (!force && outletsByBeat.containsKey(beatId)) {
      return outletsByBeat[beatId]!;
    }
    loadingBeatIds.add(beatId);
    outletsError = null;
    notifyListeners();

    try {
      final res = await ApiServices.getTourPlanOutlets(
        beatId: beatId,
        date: date,
        month: date == null ? (month ?? _selectedMonth) : null,
        userId: userId ?? viewingUserId,
      );
      if (res['status'] == true) {
        final rawOutlets = res['outlets'];
        final list = rawOutlets is List
            ? rawOutlets
                .whereType<Map>()
                .map((e) => TourPlanBeatOutlet.fromJson(Map<String, dynamic>.from(e)))
                .toList()
            : <TourPlanBeatOutlet>[];
        outletsByBeat[beatId] = list;
        return list;
      } else {
        outletsError = res['message']?.toString() ?? 'Failed to load outlets.';
        outletsByBeat[beatId] = const [];
        return const [];
      }
    } catch (e) {
      outletsError = 'Failed to load outlets.';
      outletsByBeat[beatId] = const [];
      return const [];
    } finally {
      loadingBeatIds.remove(beatId);
      notifyListeners();
    }
  }

  // ==================== 1.5 TODAY'S PLAN ====================
  Future<void> fetchTodayPlan() async {
    isTodayLoading = true;
    todayError = null;
    notifyListeners();

    try {
      final res = await ApiServices.getTourPlanToday();
      final parsed = TourPlanTodayResponse.fromJson(res);
      if (parsed.status) {
        todayPlan = parsed;
        todayError = null;
      } else {
        todayError = parsed.message ?? "Failed to load today's plan.";
      }
    } catch (e) {
      todayError = "Failed to load today's plan.";
    } finally {
      isTodayLoading = false;
      notifyListeners();
    }
  }

  // ==================== 1.6 TEAM PLANS ====================
  Future<void> fetchTeamPlans({
    String? month,
    String? status,
  }) async {
    if (month != null && month.trim().isNotEmpty) {
      _teamMonth = month.trim();
    }
    if (status != null) {
      teamStatusFilter = status;
    }

    isTeamLoading = true;
    teamError = null;
    notifyListeners();

    try {
      final res = await ApiServices.getTourPlanTeam(
        month: _teamMonth,
        status: teamStatusFilter,
      );
      final parsed = TourPlanTeamResponse.fromJson(res);
      if (parsed.status) {
        teamData = parsed;
        if (parsed.month.isNotEmpty) {
          _teamMonth = parsed.month;
        }
        teamError = null;
      } else {
        teamError = parsed.message ?? 'Failed to load team plans.';
      }
    } catch (e) {
      teamError = 'Failed to load team plans.';
    } finally {
      isTeamLoading = false;
      notifyListeners();
    }
  }

  // ==================== 2.1 SAVE DAY(S) ====================
  Future<TourPlanSaveResponse> saveDays({
    required List<String> dates,
    required String workType,
    List<int>? beatIds,
    List<int>? outletIds,
    String mode = 'all',
    String? remarks,
    int? userId,
  }) async {
    isSubmitting = true;
    notifyListeners();

    try {
      final res = await ApiServices.saveTourPlanDays(
        dates: dates,
        workType: workType,
        beatIds: beatIds,
        outletIds: outletIds,
        mode: mode,
        remarks: remarks,
        userId: userId ?? viewingUserId,
      );
      final parsed = TourPlanSaveResponse.fromJson(res);
      if (parsed.saved > 0) {
        await fetchMonthPlan(month: _selectedMonth);
      }
      return parsed;
    } finally {
      isSubmitting = false;
      notifyListeners();
    }
  }

  // ==================== 2.2 REMOVE DAY ====================
  Future<TourPlanActionResponse> removeDay({
    required String date,
    int? userId,
  }) async {
    isSubmitting = true;
    notifyListeners();

    try {
      final res = await ApiServices.removeTourPlanDay(
        date: date,
        userId: userId ?? viewingUserId,
      );
      final parsed = TourPlanActionResponse.fromJson(res);
      if (parsed.status) {
        await fetchMonthPlan(month: _selectedMonth);
      }
      return parsed;
    } finally {
      isSubmitting = false;
      notifyListeners();
    }
  }

  // ==================== 2.3 COPY MONTH ====================
  Future<TourPlanSaveResponse> copyMonth({
    required String targetMonth,
    String? fromMonth,
    int? userId,
  }) async {
    isSubmitting = true;
    notifyListeners();

    try {
      final res = await ApiServices.copyTourPlanMonth(
        month: targetMonth,
        fromMonth: fromMonth,
        userId: userId ?? viewingUserId,
      );
      final parsed = TourPlanSaveResponse.fromJson(res);
      if (parsed.saved > 0) {
        await fetchMonthPlan(month: targetMonth);
      }
      return parsed;
    } finally {
      isSubmitting = false;
      notifyListeners();
    }
  }

  // ==================== 3.1 SUBMIT ====================
  Future<TourPlanActionResponse> submitPlan(String month) async {
    isSubmitting = true;
    notifyListeners();

    try {
      final res = await ApiServices.submitTourPlan(month: month);
      final parsed = TourPlanActionResponse.fromJson(res);
      if (parsed.status) {
        await fetchMonthPlan(month: month);
      }
      return parsed;
    } finally {
      isSubmitting = false;
      notifyListeners();
    }
  }

  // ==================== 3.2 APPROVE ====================
  Future<TourPlanActionResponse> approvePlan(int planId, {bool refreshMonth = false, bool refreshTeam = false}) async {
    isSubmitting = true;
    notifyListeners();

    try {
      final res = await ApiServices.approveTourPlan(planId: planId);
      final parsed = TourPlanActionResponse.fromJson(res);
      if (parsed.status) {
        if (refreshMonth) await fetchMonthPlan(month: _selectedMonth);
        if (refreshTeam) await fetchTeamPlans(month: _teamMonth, status: teamStatusFilter);
      }
      return parsed;
    } finally {
      isSubmitting = false;
      notifyListeners();
    }
  }

  // ==================== 3.3 REJECT ====================
  Future<TourPlanActionResponse> rejectPlan(
    int planId,
    String remarks, {
    bool refreshMonth = false,
    bool refreshTeam = false,
  }) async {
    isSubmitting = true;
    notifyListeners();

    try {
      final res = await ApiServices.rejectTourPlan(planId: planId, remarks: remarks);
      final parsed = TourPlanActionResponse.fromJson(res);
      if (parsed.status) {
        if (refreshMonth) await fetchMonthPlan(month: _selectedMonth);
        if (refreshTeam) await fetchTeamPlans(month: _teamMonth, status: teamStatusFilter);
      }
      return parsed;
    } finally {
      isSubmitting = false;
      notifyListeners();
    }
  }

  // ==================== 3.4 REQUEST EDIT ====================
  Future<TourPlanActionResponse> requestEdit(String month, String reason) async {
    isSubmitting = true;
    notifyListeners();

    try {
      final res = await ApiServices.requestEditTourPlan(month: month, reason: reason);
      final parsed = TourPlanActionResponse.fromJson(res);
      if (parsed.status) {
        await fetchMonthPlan(month: month);
      }
      return parsed;
    } finally {
      isSubmitting = false;
      notifyListeners();
    }
  }

  // ==================== 3.5 ACCEPT EDIT ====================
  Future<TourPlanActionResponse> acceptEdit(
    int planId, {
    bool refreshMonth = false,
    bool refreshTeam = false,
  }) async {
    isSubmitting = true;
    notifyListeners();

    try {
      final res = await ApiServices.acceptEditTourPlan(planId: planId);
      final parsed = TourPlanActionResponse.fromJson(res);
      if (parsed.status) {
        if (refreshMonth) await fetchMonthPlan(month: _selectedMonth);
        if (refreshTeam) await fetchTeamPlans(month: _teamMonth, status: teamStatusFilter);
      }
      return parsed;
    } finally {
      isSubmitting = false;
      notifyListeners();
    }
  }

  // ==================== 3.6 DECLINE EDIT ====================
  Future<TourPlanActionResponse> declineEdit(
    int planId,
    String remarks, {
    bool refreshMonth = false,
    bool refreshTeam = false,
  }) async {
    isSubmitting = true;
    notifyListeners();

    try {
      final res = await ApiServices.declineEditTourPlan(planId: planId, remarks: remarks);
      final parsed = TourPlanActionResponse.fromJson(res);
      if (parsed.status) {
        if (refreshMonth) await fetchMonthPlan(month: _selectedMonth);
        if (refreshTeam) await fetchTeamPlans(month: _teamMonth, status: teamStatusFilter);
      }
      return parsed;
    } finally {
      isSubmitting = false;
      notifyListeners();
    }
  }

  void clearViewingContext() {
    viewingUserId = null;
    viewingUserName = null;
  }

  void reset() {
    _selectedMonth = DateFormat('yyyy-MM').format(DateTime.now());
    _teamMonth = DateFormat('yyyy-MM').format(DateTime.now());
    teamStatusFilter = '';
    monthData = null;
    monthError = null;
    isMonthLoading = false;
    viewingUserId = null;
    viewingUserName = null;
    dayDetail = null;
    dayError = null;
    isDayLoading = false;
    beats = [];
    beatsError = null;
    isBeatsLoading = false;
    outletsByBeat.clear();
    loadingBeatIds.clear();
    outletsError = null;
    todayPlan = null;
    todayError = null;
    isTodayLoading = false;
    teamData = null;
    teamError = null;
    isTeamLoading = false;
    isSubmitting = false;
    notifyListeners();
  }
}
