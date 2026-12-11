import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../constants/app_colors.dart';
import '../../services/api_services.dart';
import '../../utilities/common_widgets.dart';
import '../../utilities/date_formatter.dart';
import '../../utilities/role_helper.dart';
import '../../utilities/wavy_app_bar.dart';
import '../Distribution_networking/outlets/add_focused_brands_screen.dart';
import 'focused_request_widgets.dart';

class MyFocusedRequestsScreen extends StatefulWidget {
  final String? initialStatus;

  const MyFocusedRequestsScreen({
    super.key,
    this.initialStatus,
  });

  @override
  State<MyFocusedRequestsScreen> createState() => _MyFocusedRequestsScreenState();
}

class _MyFocusedRequestsScreenState extends State<MyFocusedRequestsScreen> {
  String _selectedStatus = "all";
  DateTime? _selectedDate;
  bool _isLoading = false;
  bool _hideNotificationBanner = false;
  List<Map<String, dynamic>> _requests = [];
  String _searchQuery = "";
  String? _selectedOutletId;
  final TextEditingController _searchController = TextEditingController();

  final List<String> _statusFilters = ["all", "pending", "approved", "rejected", "cancelled"];

  @override
  void initState() {
    super.initState();
    if (widget.initialStatus != null &&
        _statusFilters.contains(widget.initialStatus!.toLowerCase())) {
      _selectedStatus = widget.initialStatus!.toLowerCase();
    }
    _fetchRequests();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchRequests() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiServices.getFocusedRequests(
        type: "mine",
        status: _selectedStatus == "all" ? null : _selectedStatus,
        page: 1,
        limit: 50,
      );

      if (!mounted) return;
      final data = res != null && res["data"] is Map ? res["data"] as Map : null;
      final rawList = data?["requests"] as List<dynamic>? ??
          (res != null && res["data"] is List ? res["data"] as List<dynamic> : []);

      final rawTyped = rawList
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      setState(() {
        _requests = FocusedEditNotificationStore.applyLocalEditsToRequests(rawTyped);
      });

      _enrichEditedHistoryMetadata(rawTyped);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error fetching focused requests: $e")),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _enrichEditedHistoryMetadata(
    List<Map<String, dynamic>> currentList,
  ) async {
    final updates = await FocusedEditNotificationStore.fetchHistoryEditsForRequests(
      currentList,
    );
    if (updates.isEmpty || !mounted) return;
    setState(() {
      _requests = _requests.map((r) {
        final reqId = int.tryParse(r['request_id']?.toString() ?? '') ?? 0;
        final patch = updates[reqId];
        if (patch == null) return r;
        return {...r, ...patch};
      }).toList();
    });
  }

  DateTime? _parseDate(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty || dateStr == '-' || dateStr == 'N/A') return null;
    final cleaned = dateStr.trim();
    final parsed = DateTime.tryParse(cleaned);
    if (parsed != null) return parsed;
    try {
      return DateFormat("yyyy-MM-dd HH:mm:ss").parse(cleaned);
    } catch (_) {
      try {
        return DateFormat("yyyy-MM-dd").parse(cleaned);
      } catch (_) {
        return null;
      }
    }
  }

  List<Map<String, dynamic>> get _filteredRequests {
    final outlets = FocusedEditNotificationStore.extractUniqueOutlets(_requests);
    final activeOutletId =
        _selectedOutletId != null && outlets.any((o) => o['id'] == _selectedOutletId)
            ? _selectedOutletId
            : null;
    return _requests.where((r) {
      if (activeOutletId != null &&
          !FocusedEditNotificationStore.requestHasOutlet(r, activeOutletId)) {
        return false;
      }

      if (_selectedDate != null) {
        final dt = _parseDate((r["created_at"] ?? r["created_on"])?.toString());
        if (dt == null ||
            dt.year != _selectedDate!.year ||
            dt.month != _selectedDate!.month ||
            dt.day != _selectedDate!.day) {
          return false;
        }
      }

      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.trim().toLowerCase();
        final reqId = (r["request_id"] ?? "").toString().toLowerCase();
        final approver = (r["approver"] is Map ? r["approver"]["name"] ?? "" : "").toString().toLowerCase();
        final items = r["items"] as List<dynamic>? ?? [];
        final itemMatch = items.any((it) {
          if (it is! Map) return false;
          final oName = (it["outlet_name"] ?? "").toString().toLowerCase();
          final oId = (it["outlet_id"] ?? "").toString().toLowerCase();
          final pName = (it["product_name"] ?? "").toString().toLowerCase();
          final sName = (it["sku_name"] ?? "").toString().toLowerCase();
          return oName.contains(q) || oId.contains(q) || pName.contains(q) || sName.contains(q);
        });
        if (!reqId.contains(q) && !approver.contains(q) && !itemMatch) return false;
      }

      return true;
    }).toList();
  }

  Future<void> _selectDate(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.primary,
              onPrimary: Colors.white,
              onSurface: Colors.black87,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _cancelRequest(int requestId) async {
    final res = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CancelFocusedRequestDialog(requestId: requestId),
    );

    if (res == null || !mounted) return;

    if (res["status"] == true || res["status_code"] == 200) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res["message"]?.toString() ?? "Request cancelled successfully"),
          backgroundColor: Colors.green.shade700,
        ),
      );
      _fetchRequests();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res["message"]?.toString() ?? "Failed to cancel request"),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  Future<void> _resubmitRequest(Map<String, dynamic> req) async {
    final requestId = int.tryParse(req["request_id"]?.toString() ?? "") ?? 0;
    final rawRemarks = req["remarks"]?.toString().trim();
    final remarks = (rawRemarks != null && rawRemarks.isNotEmpty && rawRemarks != 'null')
        ? rawRemarks
        : null;
    final items = (req["items"] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    final submitted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AddFocusedBrandsScreen(
          initialRequestItems: items,
          resubmitRequestId: requestId > 0 ? requestId : null,
          rejectionRemarks: remarks,
        ),
      ),
    );

    if (submitted == true && mounted) {
      _fetchRequests();
    }
  }

  List<Map<String, dynamic>> get _editedRequests {
    return _requests
        .where((r) => FocusedEditNotificationStore.extractEditInfo(r) != null)
        .toList();
  }

  void _showNotificationsSheet() {
    final edited = _editedRequests;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.72,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 10, 10),
                child: Row(
                  children: [
                    Icon(Icons.notifications_active, color: Colors.amber.shade900),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        "Focused Brand Edit Notifications",
                        style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (edited.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.notifications_none, size: 42, color: Colors.grey.shade400),
                      const SizedBox(height: 8),
                      Text(
                        "No edits have been made by ASM or RSM yet.",
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(12),
                    itemCount: edited.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, index) {
                      final req = edited[index];
                      final info = FocusedEditNotificationStore.extractEditInfo(req)!;
                      final reqId = req["request_id"]?.toString() ?? "";
                      final roleTag = info.editedByRole.isNotEmpty
                          ? " (${RoleHelper.hierarchyBadge(info.editedByRole)})"
                          : "";
                      return InkWell(
                        onTap: () {
                          Navigator.pop(ctx);
                          final reqIdInt = int.tryParse(reqId) ?? 0;
                          if (reqIdInt > 0) {
                            showFocusedRequestHistorySheet(
                              context,
                              requestId: reqIdInt,
                            );
                          } else {
                            _showRequestEditDetailsDialog(req, info);
                          }
                        },
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.amber.shade300),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "Request $reqId edited by ${info.editedByName.toUpperCase()}$roleTag",
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.amber.shade900,
                                ),
                              ),
                              if (info.editedAt != null && info.editedAt!.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    DateFormatter.formatDateTime(info.editedAt!),
                                    style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                                  ),
                                ),
                              if (info.remarks != null && info.remarks!.trim().isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    "Note: ${info.remarks}",
                                    style: const TextStyle(fontSize: 11.5, color: Colors.black87),
                                  ),
                                ),
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  "Tap to inspect ${info.changedItemCount} updated item(s)",
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF3949AB),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showRequestEditDetailsDialog(Map<String, dynamic> req, FocusedEditInfo info) {
    final reqId = req["request_id"]?.toString() ?? "";
    final roleTag = info.editedByRole.isNotEmpty
        ? " (${RoleHelper.hierarchyBadge(info.editedByRole)})"
        : "";
    final items = (req["items"] as List<dynamic>? ?? []).whereType<Map>().toList();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            Icon(Icons.edit_notifications, color: Colors.amber.shade900),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                "Request $reqId Changes",
                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Edited By: ${info.editedByName.toUpperCase()}$roleTag",
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
              ),
              if (info.editedAt != null && info.editedAt!.isNotEmpty)
                Text(
                  "Edited On: ${DateFormatter.formatDateTime(info.editedAt!)}",
                  style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
                ),
              if (info.remarks != null && info.remarks!.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    "Remarks: ${info.remarks}",
                    style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                  ),
                ),
              const Divider(height: 16),
              ...items.map((it) {
                final outlet = it["outlet_name"]?.toString() ?? "Outlet";
                final sku = it["sku_name"]?.toString() ?? it["product_name"]?.toString() ?? "Product";
                final tQty = (it["target_qty"] ?? 0).toString();
                final rQty = (it["requested_target_qty"] ?? tQty).toString();
                final fDate = formatFocusedDisplayDate(it["from_date"]);
                final toDate = formatFocusedDisplayDate(it["to_date"]);
                final rfDate = formatFocusedDisplayDate(it["requested_from_date"]);
                final rtoDate = formatFocusedDisplayDate(it["requested_to_date"]);
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "$outlet • $sku",
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        rQty != tQty ? "Qty: $rQty → $tQty" : "Qty: $tQty",
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: rQty != tQty ? FontWeight.bold : FontWeight.normal,
                          color: rQty != tQty ? Colors.amber.shade900 : Colors.black87,
                        ),
                      ),
                      Text(
                        (rfDate != '-' && (rfDate != fDate || rtoDate != toDate))
                            ? "Dates: $rfDate - $rtoDate → $fDate - $toDate"
                            : "Dates: $fDate to $toDate",
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("OK"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredRequests;
    final editedList = _editedRequests;

    return Scaffold(
      appBar: WavyAppBar(
        title: "MY FOCUSED REQUESTS",
        actions: [
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                tooltip: "Edit Notifications",
                icon: const Icon(Icons.notifications_outlined, color: Colors.white),
                onPressed: _showNotificationsSheet,
              ),
              if (editedList.isNotEmpty)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Colors.amber,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      "${editedList.length}",
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          IconButton(
            tooltip: "Refresh Requests",
            icon: const Icon(Icons.sync, color: Colors.white),
            onPressed: _fetchRequests,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: true,
        child: Column(
          children: [
            _buildFilterTabs(),
            if (editedList.isNotEmpty && !_hideNotificationBanner)
              _buildNotificationBanner(editedList),
            _buildCalendarFilterBar(),
            FocusedOutletFilterDropdown(
              outlets: FocusedEditNotificationStore.extractUniqueOutlets(_requests),
              selectedOutletId: _selectedOutletId,
              onChanged: (val) => setState(() => _selectedOutletId = val),
            ),
            _buildSearchBar(),
            Expanded(
              child: _isLoading
                  ? const Center(child: LogoProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: _fetchRequests,
                      child: filtered.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  _selectedStatus == "all"
                                      ? "No focused brand requests found."
                                      : "No $_selectedStatus focused brand requests found.",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
                                ),
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
                              itemCount: filtered.length,
                              itemBuilder: (context, index) => _buildRequestCard(filtered[index]),
                            ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationBanner(List<Map<String, dynamic>> editedList) {
    final firstInfo = FocusedEditNotificationStore.extractEditInfo(editedList.first);
    final whoText = firstInfo == null
        ? "a manager"
        : "${firstInfo.editedByName.toUpperCase()}${firstInfo.editedByRole.isNotEmpty ? ' (${RoleHelper.hierarchyBadge(firstInfo.editedByRole)})' : ''}";

    return InkWell(
      onTap: _showNotificationsSheet,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 6, 12, 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.amber.shade50,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.amber.shade400),
        ),
        child: Row(
          children: [
            Icon(Icons.notifications_active, size: 18, color: Colors.amber.shade900),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                editedList.length == 1
                    ? "Your uploaded request was edited by $whoText. Tap to view."
                    : "${editedList.length} requests edited (latest by $whoText). Tap to view.",
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.amber.shade900,
                ),
              ),
            ),
            IconButton(
              constraints: const BoxConstraints(),
              padding: EdgeInsets.zero,
              icon: Icon(Icons.close, size: 16, color: Colors.amber.shade900),
              onPressed: () => setState(() => _hideNotificationBanner = true),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterTabs() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      color: Colors.grey.shade50,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: _statusFilters.map((st) {
            final isSelected = _selectedStatus == st;
            final activeColor = st == "all" ? AppColors.primary : focusedStatusColor(st);
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: ChoiceChip(
                label: Text(
                  st.toUpperCase(),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: isSelected ? Colors.white : Colors.grey.shade700,
                  ),
                ),
                selected: isSelected,
                selectedColor: activeColor,
                checkmarkColor: Colors.white,
                backgroundColor: Colors.white,
                side: BorderSide(color: isSelected ? activeColor : Colors.grey.shade300),
                onSelected: (val) {
                  if (val && _selectedStatus != st) {
                    setState(() => _selectedStatus = st);
                    _fetchRequests();
                  }
                },
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildCalendarFilterBar() {
    final hasDate = _selectedDate != null;
    final dateText = hasDate
        ? DateFormat('EEE, dd MMM yyyy').format(_selectedDate!)
        : "All Dates (Tap to filter by date)";

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: hasDate ? AppColors.primary.withValues(alpha: 0.5) : Colors.grey.shade300,
          ),
        ),
        child: Row(
          children: [
            IconButton(
              constraints: const BoxConstraints(),
              padding: const EdgeInsets.all(4),
              icon: const Icon(Icons.chevron_left, size: 20, color: AppColors.primary),
              tooltip: "Previous Day",
              onPressed: () {
                final base = _selectedDate ?? DateTime.now();
                setState(() => _selectedDate = base.subtract(const Duration(days: 1)));
              },
            ),
            const SizedBox(width: 4),
            Expanded(
              child: InkWell(
                onTap: () => _selectDate(context),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.calendar_today, size: 16, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        dateText,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: hasDate ? FontWeight.bold : FontWeight.w500,
                          color: hasDate ? AppColors.primary : Colors.black87,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (hasDate)
              IconButton(
                constraints: const BoxConstraints(),
                padding: const EdgeInsets.all(4),
                tooltip: "Clear Date Filter",
                icon: const Icon(Icons.close, size: 17, color: Colors.red),
                onPressed: () => setState(() => _selectedDate = null),
              ),
            const SizedBox(width: 2),
            IconButton(
              constraints: const BoxConstraints(),
              padding: const EdgeInsets.all(4),
              icon: const Icon(Icons.chevron_right, size: 20, color: AppColors.primary),
              tooltip: "Next Day",
              onPressed: () {
                final base = _selectedDate ?? DateTime.now();
                setState(() => _selectedDate = base.add(const Duration(days: 1)));
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: TextField(
        controller: _searchController,
        onChanged: (val) => setState(() => _searchQuery = val),
        decoration: InputDecoration(
          hintText: "Search by outlet, product, SKU or request ID...",
          hintStyle: const TextStyle(fontSize: 12.5),
          prefixIcon: const Icon(Icons.search, size: 20),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = "");
                  },
                )
              : null,
          isDense: true,
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
        ),
      ),
    );
  }

  Widget _buildRequestCard(Map<String, dynamic> req) {
    final requestId = int.tryParse(req["request_id"]?.toString() ?? "") ?? 0;
    final status = (req["status"] ?? "pending").toString();
    final createdAt = (req["created_at"] ?? "").toString();
    final approver = req["approver"] is Map ? req["approver"] as Map : null;
    final approverName = approver?["name"]?.toString() ?? "-";
    final reviewedBy = req["reviewed_by"]?.toString();
    final reviewedAt = req["reviewed_at"]?.toString();
    final remarks = req["remarks"]?.toString();
    final items = (req["items"] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    final statusColor = focusedStatusColor(status);
    final statusBg = focusedStatusBgColor(status);
    final isPending = status.toLowerCase() == "pending";
    final isRejected = status.toLowerCase() == "rejected";
    final editInfo = FocusedEditNotificationStore.extractEditInfo(req);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    "Request $requestId  •  ${items.length} Item(s)",
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                ),
                if (requestId > 0)
                  InkWell(
                    onTap: () => showFocusedRequestHistorySheet(
                      context,
                      requestId: requestId,
                    ),
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.history, size: 15, color: Colors.indigo.shade700),
                          const SizedBox(width: 3),
                          Text(
                            "History",
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Colors.indigo.shade700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    status.toUpperCase(),
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              "Approver: $approverName",
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.black87),
            ),
            if (createdAt.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  "Requested: ${DateFormatter.formatDateTime(createdAt)}",
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ),
            if (reviewedBy != null && reviewedBy.isNotEmpty && reviewedBy != 'null')
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  "Reviewed by: $reviewedBy${reviewedAt != null && reviewedAt != 'null' ? ' (${DateFormatter.formatDateTime(reviewedAt)})' : ''}",
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                ),
              ),
            if (remarks != null && remarks.trim().isNotEmpty && remarks != 'null')
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  "Remarks: $remarks",
                  style: TextStyle(
                    fontSize: 11.5,
                    fontStyle: FontStyle.italic,
                    color: Colors.grey.shade800,
                  ),
                ),
              ),
            const Divider(height: 16),
            FocusedRequestOutletGroups(items: items),
            if (editInfo != null)
              FocusedEditedByBanner(
                info: editInfo,
                onTap: () {
                  if (requestId > 0) {
                    showFocusedRequestHistorySheet(
                      context,
                      requestId: requestId,
                    );
                  } else {
                    _showRequestEditDetailsDialog(req, editInfo);
                  }
                },
              ),
            if (isPending && requestId > 0) ...[
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red.shade700,
                    side: BorderSide(color: Colors.red.shade400),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () => _cancelRequest(requestId),
                  icon: const Icon(Icons.cancel_outlined, size: 17),
                  label: const Text(
                    "CANCEL REQUEST",
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
              ),
            ],
            if (isRejected && items.isNotEmpty) ...[
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () => _resubmitRequest(req),
                  icon: const Icon(Icons.refresh, size: 17),
                  label: const Text(
                    "RESUBMIT REQUEST",
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CancelFocusedRequestDialog extends StatefulWidget {
  final int requestId;

  const _CancelFocusedRequestDialog({required this.requestId});

  @override
  State<_CancelFocusedRequestDialog> createState() =>
      _CancelFocusedRequestDialogState();
}

class _CancelFocusedRequestDialogState
    extends State<_CancelFocusedRequestDialog> {
  final TextEditingController _remarksController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _remarksController.dispose();
    super.dispose();
  }

  Future<void> _submitCancel() async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    final res = await ApiServices.reviewFocusedRequest(
      requestId: widget.requestId,
      action: "cancel",
      remarks: _remarksController.text.trim(),
    );
    if (!mounted) return;
    Navigator.pop(context, res);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text("Cancel Request ${widget.requestId}"),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            "Are you sure you want to cancel this pending request?",
            style: TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _remarksController,
            enabled: !_isSubmitting,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: "Remarks (optional)",
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          child: const Text("No"),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red.shade700,
            foregroundColor: Colors.white,
          ),
          onPressed: _isSubmitting ? null : _submitCancel,
          child: _isSubmitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text("Cancel Request"),
        ),
      ],
    );
  }
}
