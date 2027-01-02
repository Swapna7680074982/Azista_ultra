int _asInt(dynamic value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is double) return value.toInt();
  if (value != null) return int.tryParse(value.toString()) ?? fallback;
  return fallback;
}

int? _asNullableInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is double) return value.toInt();
  return int.tryParse(value.toString());
}

double? _asNullableDouble(dynamic value) {
  if (value == null) return null;
  if (value is double) return value;
  if (value is int) return value.toDouble();
  return double.tryParse(value.toString());
}

bool _asBool(dynamic value, [bool fallback = false]) {
  if (value is bool) return value;
  if (value is int) return value == 1;
  if (value is String) {
    final s = value.toLowerCase().trim();
    if (s == 'true' || s == '1') return true;
    if (s == 'false' || s == '0') return false;
  }
  return fallback;
}

String? _asNullableString(dynamic value) {
  if (value == null) return null;
  final s = value.toString().trim();
  return s.isEmpty ? null : s;
}

String? _extractReviewerName(Map<String, dynamic> json) {
  const keys = [
    'reviewed_by_name',
    'approved_by_name',
    'reviewer_name',
    'approver_name',
    'reviewed_by',
    'approved_by',
  ];
  for (final key in keys) {
    final raw = json[key];
    if (raw == null) continue;
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      final name = _asNullableString(map['name']) ??
          _asNullableString(map['full_name']) ??
          _asNullableString(map['employee_name']);
      if (name != null) return name;
      continue;
    }
    if (raw is num) continue;
    final s = raw.toString().trim();
    if (s.isEmpty) continue;
    if (int.tryParse(s) != null) continue;
    return s;
  }
  return null;
}

List<String> _asStringList(dynamic value) {
  if (value is List) {
    return value.map((e) => e.toString()).toList();
  }
  return const [];
}

class TourPlanPlanning {
  final String? currentMonth;
  final String? nextMonth;
  final bool nextMonthOpen;
  final String? opensOn;
  final int openDay;
  final int maxOutletsPerDay;

  const TourPlanPlanning({
    this.currentMonth,
    this.nextMonth,
    this.nextMonthOpen = false,
    this.opensOn,
    this.openDay = 20,
    this.maxOutletsPerDay = 100,
  });

  factory TourPlanPlanning.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const TourPlanPlanning();
    return TourPlanPlanning(
      currentMonth: _asNullableString(json['current_month']),
      nextMonth: _asNullableString(json['next_month']),
      nextMonthOpen: _asBool(json['next_month_open']),
      opensOn: _asNullableString(json['opens_on']),
      openDay: _asInt(json['open_day'], 20),
      maxOutletsPerDay: _asInt(json['max_outlets_per_day'], 100),
    );
  }
}

class TourPlanEditRequest {
  final String? status;
  final String? reason;
  final String? requestedAt;
  final String? remarks;

  const TourPlanEditRequest({
    this.status,
    this.reason,
    this.requestedAt,
    this.remarks,
  });

  factory TourPlanEditRequest.fromDynamic(dynamic raw) {
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      return TourPlanEditRequest(
        status: _asNullableString(map['status']),
        reason: _asNullableString(map['reason']),
        requestedAt: _asNullableString(map['requested_at']),
        remarks: _asNullableString(map['remarks']),
      );
    }
    return TourPlanEditRequest(reason: _asNullableString(raw));
  }
}

class TourPlanInfo {
  final int? planId;
  final String status;
  final String? remarks;
  final String? submittedAt;
  final String? approvedAt;
  final String? reviewedAt;
  final String? reviewedBy;
  final String? reviewerRole;
  final String? managers;
  final TourPlanEditRequest? editRequest;

  const TourPlanInfo({
    this.planId,
    required this.status,
    this.remarks,
    this.submittedAt,
    this.approvedAt,
    this.reviewedAt,
    this.reviewedBy,
    this.reviewerRole,
    this.managers,
    this.editRequest,
  });

  factory TourPlanInfo.fromJson(Map<String, dynamic> json) {
    return TourPlanInfo(
      planId: _asNullableInt(json['plan_id']),
      status: _asNullableString(json['status']) ?? 'none',
      remarks: _asNullableString(json['remarks']),
      submittedAt: _asNullableString(json['submitted_at']),
      approvedAt: _asNullableString(json['approved_at']),
      reviewedAt: _asNullableString(json['reviewed_at']),
      reviewedBy: _extractReviewerName(json),
      reviewerRole: _asNullableString(json['reviewer_role']),
      managers: _asNullableString(json['managers']),
      editRequest: json['edit_request'] != null
          ? TourPlanEditRequest.fromDynamic(json['edit_request'])
          : null,
    );
  }
}

class TourPlanPermissions {
  final bool canEdit;
  final String? editMode;
  final bool canSubmit;
  final bool canRequestEdit;
  final bool canReview;
  final bool canReviewEdit;

  const TourPlanPermissions({
    this.canEdit = false,
    this.editMode,
    this.canSubmit = false,
    this.canRequestEdit = false,
    this.canReview = false,
    this.canReviewEdit = false,
  });

  factory TourPlanPermissions.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const TourPlanPermissions();
    return TourPlanPermissions(
      canEdit: _asBool(json['can_edit']),
      editMode: _asNullableString(json['edit_mode']),
      canSubmit: _asBool(json['can_submit']),
      canRequestEdit: _asBool(json['can_request_edit']),
      canReview: _asBool(json['can_review']),
      canReviewEdit: _asBool(json['can_review_edit']),
    );
  }
}

class TourPlanSummary {
  final int days;
  final int fieldDays;
  final int outlets;
  final int visited;

  const TourPlanSummary({
    this.days = 0,
    this.fieldDays = 0,
    this.outlets = 0,
    this.visited = 0,
  });

  factory TourPlanSummary.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const TourPlanSummary();
    return TourPlanSummary(
      days: _asInt(json['days']),
      fieldDays: _asInt(json['field_days']),
      outlets: _asInt(json['outlets']),
      visited: _asInt(json['visited']),
    );
  }
}

class TourPlanDaySummary {
  final String date;
  final String workType;
  final int? beatId;
  final String? beatName;
  final int outletCount;
  final int visitedCount;
  final String? remarks;
  final bool editable;

  const TourPlanDaySummary({
    required this.date,
    required this.workType,
    this.beatId,
    this.beatName,
    this.outletCount = 0,
    this.visitedCount = 0,
    this.remarks,
    this.editable = false,
  });

  factory TourPlanDaySummary.fromJson(Map<String, dynamic> json) {
    return TourPlanDaySummary(
      date: json['date']?.toString() ?? '',
      workType: _asNullableString(json['work_type']) ?? 'field',
      beatId: _asNullableInt(json['beat_id']),
      beatName: _asNullableString(json['beat_name']),
      outletCount: _asInt(json['outlet_count']),
      visitedCount: _asInt(json['visited_count']),
      remarks: _asNullableString(json['remarks']),
      editable: _asBool(json['editable']),
    );
  }
}

class TourPlanMonthResponse {
  final bool status;
  final String month;
  final String viewing;
  final TourPlanPlanning planning;
  final TourPlanInfo? plan;
  final TourPlanPermissions permissions;
  final TourPlanSummary summary;
  final List<TourPlanDaySummary> days;
  final String? errorCode;
  final String? message;

  const TourPlanMonthResponse({
    required this.status,
    required this.month,
    this.viewing = 'owner',
    this.planning = const TourPlanPlanning(),
    this.plan,
    this.permissions = const TourPlanPermissions(),
    this.summary = const TourPlanSummary(),
    this.days = const [],
    this.errorCode,
    this.message,
  });

  String get effectiveStatus => plan?.status ?? 'none';

  Map<String, TourPlanDaySummary> get daysByDate {
    final map = <String, TourPlanDaySummary>{};
    for (final d in days) {
      map[d.date] = d;
    }
    return map;
  }

  factory TourPlanMonthResponse.fromJson(Map<String, dynamic> json) {
    final rawDays = json['days'];
    final daysList = rawDays is List
        ? rawDays
            .whereType<Map>()
            .map((e) => TourPlanDaySummary.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <TourPlanDaySummary>[];

    return TourPlanMonthResponse(
      status: _asBool(json['status']),
      month: json['month']?.toString() ?? '',
      viewing: _asNullableString(json['viewing']) ?? 'owner',
      planning: TourPlanPlanning.fromJson(
        json['planning'] is Map ? Map<String, dynamic>.from(json['planning']) : null,
      ),
      plan: json['plan'] is Map
          ? TourPlanInfo.fromJson(Map<String, dynamic>.from(json['plan']))
          : null,
      permissions: TourPlanPermissions.fromJson(
        json['permissions'] is Map ? Map<String, dynamic>.from(json['permissions']) : null,
      ),
      summary: TourPlanSummary.fromJson(
        json['summary'] is Map ? Map<String, dynamic>.from(json['summary']) : null,
      ),
      days: daysList,
      errorCode: _asNullableString(json['error_code']),
      message: _asNullableString(json['message']),
    );
  }
}

class TourPlanOutletVisit {
  final int? planOutletId;
  final int outletId;
  final String outletName;
  final String? category;
  final String? address;
  final String? region;
  final String? area;
  final String? hq;
  final String? beatName;
  final double? latitude;
  final double? longitude;
  final String result;
  final String? visitedAt;

  const TourPlanOutletVisit({
    this.planOutletId,
    required this.outletId,
    required this.outletName,
    this.category,
    this.address,
    this.region,
    this.area,
    this.hq,
    this.beatName,
    this.latitude,
    this.longitude,
    this.result = 'pending',
    this.visitedAt,
  });

  bool get isVisited => result.toLowerCase() == 'visited' || visitedAt != null;

  bool get hasValidCoordinates =>
      latitude != null && longitude != null && latitude != 0 && longitude != 0;

  factory TourPlanOutletVisit.fromJson(Map<String, dynamic> json) {
    return TourPlanOutletVisit(
      planOutletId: _asNullableInt(json['plan_outlet_id']),
      outletId: _asInt(json['outlet_id']),
      outletName: _asNullableString(json['outlet_name']) ?? 'Outlet',
      category: _asNullableString(json['category']),
      address: _asNullableString(json['address']),
      region: _asNullableString(json['region']),
      area: _asNullableString(json['area']),
      hq: _asNullableString(json['hq']),
      beatName: _asNullableString(json['beat_name']),
      latitude: _asNullableDouble(json['latitude']),
      longitude: _asNullableDouble(json['longitude']),
      result: _asNullableString(json['result']) ?? 'pending',
      visitedAt: _asNullableString(json['visited_at']),
    );
  }
}

class TourPlanDayDetail {
  final String date;
  final String workType;
  final int? beatId;
  final String? beatName;
  final String? remarks;
  final String planStatus;
  final bool editable;
  final List<TourPlanOutletVisit> outlets;

  const TourPlanDayDetail({
    required this.date,
    required this.workType,
    this.beatId,
    this.beatName,
    this.remarks,
    this.planStatus = 'none',
    this.editable = false,
    this.outlets = const [],
  });

  factory TourPlanDayDetail.fromJson(Map<String, dynamic> json) {
    final rawOutlets = json['outlets'];
    final outletsList = rawOutlets is List
        ? rawOutlets
            .whereType<Map>()
            .map((e) => TourPlanOutletVisit.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <TourPlanOutletVisit>[];

    return TourPlanDayDetail(
      date: json['date']?.toString() ?? '',
      workType: _asNullableString(json['work_type']) ?? 'field',
      beatId: _asNullableInt(json['beat_id']),
      beatName: _asNullableString(json['beat_name']),
      remarks: _asNullableString(json['remarks']),
      planStatus: _asNullableString(json['plan_status']) ?? 'none',
      editable: _asBool(json['editable']),
      outlets: outletsList,
    );
  }
}

class TourPlanBeat {
  final int beatId;
  final String beatName;
  final String region;
  final String area;
  final String hq;
  final int? ownerId;
  final String? ownerName;
  final int outletCount;

  const TourPlanBeat({
    required this.beatId,
    required this.beatName,
    this.region = '',
    this.area = '',
    this.hq = '',
    this.ownerId,
    this.ownerName,
    this.outletCount = 0,
  });

  factory TourPlanBeat.fromJson(Map<String, dynamic> json) {
    return TourPlanBeat(
      beatId: _asInt(json['beat_id']),
      beatName: _asNullableString(json['beat_name']) ?? 'Beat #${json['beat_id']}',
      region: _asNullableString(json['region']) ?? '',
      area: _asNullableString(json['area']) ?? '',
      hq: _asNullableString(json['hq']) ?? '',
      ownerId: _asNullableInt(json['owner_id']),
      ownerName: _asNullableString(json['owner_name']),
      outletCount: _asInt(json['outlet_count']),
    );
  }
}

class TourPlanBeatOutlet {
  final int outletId;
  final String outletName;
  final String? category;
  final int beatId;
  final String? address;
  final String? lastVisit;
  final bool inDay;
  final bool visited;
  final List<String> plannedDays;
  final bool canPlan;

  const TourPlanBeatOutlet({
    required this.outletId,
    required this.outletName,
    this.category,
    required this.beatId,
    this.address,
    this.lastVisit,
    this.inDay = false,
    this.visited = false,
    this.plannedDays = const [],
    this.canPlan = true,
  });

  factory TourPlanBeatOutlet.fromJson(Map<String, dynamic> json) {
    final rawPlanned = json['planned_days'];
    final plannedList = rawPlanned is List
        ? rawPlanned.map((e) => e.toString()).toList()
        : <String>[];

    return TourPlanBeatOutlet(
      outletId: _asInt(json['outlet_id']),
      outletName: _asNullableString(json['outlet_name']) ?? 'Outlet',
      category: _asNullableString(json['category']),
      beatId: _asInt(json['beat_id']),
      address: _asNullableString(json['address']),
      lastVisit: _asNullableString(json['last_visit']),
      inDay: _asBool(json['in_day']),
      visited: _asBool(json['visited']),
      plannedDays: plannedList,
      canPlan: _asBool(json['can_plan'], true),
    );
  }
}

class TourPlanTodayResponse {
  final bool status;
  final String date;
  final bool hasPlan;
  final String planStatus;
  final bool countedAsPlanned;
  final String? workType;
  final int? beatId;
  final String? beatName;
  final int total;
  final int visited;
  final List<TourPlanOutletVisit> outlets;
  final String? reviewedBy;
  final String? reviewerRole;
  final String? approvedAt;
  final String? reviewedAt;
  final String? errorCode;
  final String? message;

  const TourPlanTodayResponse({
    required this.status,
    required this.date,
    this.hasPlan = false,
    this.planStatus = 'none',
    this.countedAsPlanned = false,
    this.workType,
    this.beatId,
    this.beatName,
    this.total = 0,
    this.visited = 0,
    this.outlets = const [],
    this.reviewedBy,
    this.reviewerRole,
    this.approvedAt,
    this.reviewedAt,
    this.errorCode,
    this.message,
  });

  factory TourPlanTodayResponse.fromJson(Map<String, dynamic> json) {
    final rawOutlets = json['outlets'];
    final outletsList = rawOutlets is List
        ? rawOutlets
            .whereType<Map>()
            .map((e) => TourPlanOutletVisit.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <TourPlanOutletVisit>[];

    return TourPlanTodayResponse(
      status: _asBool(json['status']),
      date: json['date']?.toString() ?? '',
      hasPlan: _asBool(json['has_plan']),
      planStatus: _asNullableString(json['plan_status']) ?? 'none',
      countedAsPlanned: _asBool(json['counted_as_planned']),
      workType: _asNullableString(json['work_type']),
      beatId: _asNullableInt(json['beat_id']),
      beatName: _asNullableString(json['beat_name']),
      total: _asInt(json['total']),
      visited: _asInt(json['visited']),
      outlets: outletsList,
      reviewedBy: _extractReviewerName(json),
      reviewerRole: _asNullableString(json['reviewer_role']),
      approvedAt: _asNullableString(json['approved_at']),
      reviewedAt: _asNullableString(json['reviewed_at']),
      errorCode: _asNullableString(json['error_code']),
      message: _asNullableString(json['message']),
    );
  }
}

class TourPlanTeamCounts {
  final int submitted;
  final int approved;
  final int rejected;
  final int draft;
  final int editRequests;
  final int notCreated;

  const TourPlanTeamCounts({
    this.submitted = 0,
    this.approved = 0,
    this.rejected = 0,
    this.draft = 0,
    this.editRequests = 0,
    this.notCreated = 0,
  });

  int get totalPlans => submitted + approved + rejected + draft;

  factory TourPlanTeamCounts.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const TourPlanTeamCounts();
    return TourPlanTeamCounts(
      submitted: _asInt(json['submitted']),
      approved: _asInt(json['approved']),
      rejected: _asInt(json['rejected']),
      draft: _asInt(json['draft']),
      editRequests: _asInt(json['edit_requests']),
      notCreated: _asInt(json['not_created']),
    );
  }
}

class TourPlanTeamItem {
  final int planId;
  final int userId;
  final String name;
  final String? employeeId;
  final String role;
  final String status;
  final int fieldDays;
  final int outletCount;
  final int visitedCount;
  final String? submittedAt;
  final String? approvedAt;
  final String? reviewedAt;
  final String? reviewedBy;
  final String? reviewerRole;
  final TourPlanEditRequest? editRequest;
  final List<String> actions;

  const TourPlanTeamItem({
    required this.planId,
    required this.userId,
    required this.name,
    this.employeeId,
    this.role = '',
    required this.status,
    this.fieldDays = 0,
    this.outletCount = 0,
    this.visitedCount = 0,
    this.submittedAt,
    this.approvedAt,
    this.reviewedAt,
    this.reviewedBy,
    this.reviewerRole,
    this.editRequest,
    this.actions = const [],
  });

  factory TourPlanTeamItem.fromJson(Map<String, dynamic> json) {
    return TourPlanTeamItem(
      planId: _asInt(json['plan_id']),
      userId: _asInt(json['user_id']),
      name: _asNullableString(json['name']) ?? 'Employee',
      employeeId: _asNullableString(json['employee_id']),
      role: _asNullableString(json['role']) ?? '',
      status: _asNullableString(json['status']) ?? 'none',
      fieldDays: _asInt(json['field_days']),
      outletCount: _asInt(json['outlet_count']),
      visitedCount: _asInt(json['visited_count']),
      submittedAt: _asNullableString(json['submitted_at']),
      approvedAt: _asNullableString(json['approved_at']),
      reviewedAt: _asNullableString(json['reviewed_at']),
      reviewedBy: _extractReviewerName(json),
      reviewerRole: _asNullableString(json['reviewer_role']),
      editRequest: json['edit_request'] != null
          ? TourPlanEditRequest.fromDynamic(json['edit_request'])
          : null,
      actions: _asStringList(json['actions']),
    );
  }
}

class TourPlanNotCreatedEmployee {
  final int? userId;
  final String name;
  final String? employeeId;
  final String? role;
  final String? hq;

  const TourPlanNotCreatedEmployee({
    this.userId,
    required this.name,
    this.employeeId,
    this.role,
    this.hq,
  });

  factory TourPlanNotCreatedEmployee.fromJson(Map<String, dynamic> json) {
    return TourPlanNotCreatedEmployee(
      userId: _asNullableInt(json['user_id']),
      name: _asNullableString(json['name']) ?? 'Employee',
      employeeId: _asNullableString(json['employee_id']),
      role: _asNullableString(json['role']),
      hq: _asNullableString(json['hq']),
    );
  }
}

class TourPlanTeamResponse {
  final bool status;
  final String month;
  final TourPlanTeamCounts counts;
  final List<TourPlanTeamItem> plans;
  final List<TourPlanNotCreatedEmployee> notCreated;
  final String? errorCode;
  final String? message;

  const TourPlanTeamResponse({
    required this.status,
    required this.month,
    this.counts = const TourPlanTeamCounts(),
    this.plans = const [],
    this.notCreated = const [],
    this.errorCode,
    this.message,
  });

  factory TourPlanTeamResponse.fromJson(Map<String, dynamic> json) {
    final rawPlans = json['plans'];
    final plansList = rawPlans is List
        ? rawPlans
            .whereType<Map>()
            .map((e) => TourPlanTeamItem.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <TourPlanTeamItem>[];

    final rawNotCreated = json['not_created'];
    final notCreatedList = rawNotCreated is List
        ? rawNotCreated
            .whereType<Map>()
            .map((e) => TourPlanNotCreatedEmployee.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <TourPlanNotCreatedEmployee>[];

    return TourPlanTeamResponse(
      status: _asBool(json['status']),
      month: json['month']?.toString() ?? '',
      counts: TourPlanTeamCounts.fromJson(
        json['counts'] is Map ? Map<String, dynamic>.from(json['counts']) : null,
      ),
      plans: plansList,
      notCreated: notCreatedList,
      errorCode: _asNullableString(json['error_code']),
      message: _asNullableString(json['message']),
    );
  }
}

class TourPlanSaveDayResult {
  final String date;
  final bool ok;
  final int? dayId;
  final int outletCount;
  final List<String> warnings;
  final String? errorCode;
  final String? message;

  const TourPlanSaveDayResult({
    required this.date,
    required this.ok,
    this.dayId,
    this.outletCount = 0,
    this.warnings = const [],
    this.errorCode,
    this.message,
  });

  factory TourPlanSaveDayResult.fromJson(Map<String, dynamic> json) {
    return TourPlanSaveDayResult(
      date: json['date']?.toString() ?? '',
      ok: _asBool(json['ok']),
      dayId: _asNullableInt(json['day_id']),
      outletCount: _asInt(json['outlet_count']),
      warnings: _asStringList(json['warnings']),
      errorCode: _asNullableString(json['error_code']),
      message: _asNullableString(json['message']),
    );
  }
}

class TourPlanSaveResponse {
  final bool status;
  final String message;
  final String? errorCode;
  final int saved;
  final int failed;
  final int skipped;
  final String? sourceMonth;
  final String? batchId;
  final List<TourPlanSaveDayResult> results;

  const TourPlanSaveResponse({
    required this.status,
    required this.message,
    this.errorCode,
    this.saved = 0,
    this.failed = 0,
    this.skipped = 0,
    this.sourceMonth,
    this.batchId,
    this.results = const [],
  });

  bool get hasPartialFailure => failed > 0 && saved > 0;

  factory TourPlanSaveResponse.fromJson(Map<String, dynamic> json) {
    final rawResults = json['results'];
    final resultsList = rawResults is List
        ? rawResults
            .whereType<Map>()
            .map((e) => TourPlanSaveDayResult.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <TourPlanSaveDayResult>[];

    return TourPlanSaveResponse(
      status: _asBool(json['status']),
      message: _asNullableString(json['message']) ??
          (_asBool(json['status']) ? 'Saved successfully' : 'Failed to save'),
      errorCode: _asNullableString(json['error_code']),
      saved: _asInt(json['saved']),
      failed: _asInt(json['failed']),
      skipped: _asInt(json['skipped']),
      sourceMonth: _asNullableString(json['source_month']),
      batchId: _asNullableString(json['batch_id']),
      results: resultsList,
    );
  }
}

class TourPlanActionResponse {
  final bool status;
  final String message;
  final String? errorCode;
  final String? planStatus;

  const TourPlanActionResponse({
    required this.status,
    required this.message,
    this.errorCode,
    this.planStatus,
  });

  factory TourPlanActionResponse.fromJson(Map<String, dynamic> json) {
    return TourPlanActionResponse(
      status: _asBool(json['status']),
      message: _asNullableString(json['message']) ??
          (_asBool(json['status']) ? 'Action completed' : 'Action failed'),
      errorCode: _asNullableString(json['error_code']),
      planStatus: _asNullableString(json['plan_status']),
    );
  }
}
