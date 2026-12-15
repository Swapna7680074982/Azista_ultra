import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../constants/app_colors.dart';
import '../../permissions/AppStateProvider.dart';
import '../../permissions/SessionManager.dart';
import '../../services/api_services.dart';
import '../../utilities/common_widgets.dart';
import '../../utilities/date_formatter.dart';
import '../../utilities/role_helper.dart';
import '../../utilities/wavy_app_bar.dart';
import '../Distribution_networking/outlets/add_focused_brands_screen.dart';
import 'focused_request_widgets.dart';

class FocusedBrandRequestsScreen extends StatefulWidget {
  final String? initialStatus;

  const FocusedBrandRequestsScreen({
    super.key,
    this.initialStatus,
  });

  @override
  State<FocusedBrandRequestsScreen> createState() => _FocusedBrandRequestsScreenState();
}

class _FocusedBrandRequestsScreenState extends State<FocusedBrandRequestsScreen> {
  String _selectedStatus = "pending";
  bool _isLoading = false;
  List<Map<String, dynamic>> _requests = [];
  String _searchQuery = "";
  String? _selectedOutletId;
  String? _resolvedType;
  String _currentUserName = "";
  String _currentUserRole = "";
  int _currentUserId = 0;
  final TextEditingController _searchController = TextEditingController();

  final List<String> _statusFilters = [
    "pending",
    "direct",
    "approved",
    "rejected",
    "cancelled",
  ];
  final List<String> _candidateManagerTypes = const [
    "approvals",
    "team",
    "assigned",
    "review",
    "all",
    "incoming",
    "pending",
  ];
  final DateFormat _apiDateFormat = DateFormat('yyyy-MM-dd');
  final DateFormat _displayDateFormat = DateFormat('dd MMM yyyy');

  @override
  void initState() {
    super.initState();
    if (widget.initialStatus != null &&
        _statusFilters.contains(widget.initialStatus!.toLowerCase())) {
      _selectedStatus = widget.initialStatus!.toLowerCase();
    }
    _loadUserMeta();
    _fetchRequests();
  }

  Future<void> _loadUserMeta() async {
    final name = await SessionManager.getUserName();
    final role = await SessionManager.getUserRole();
    final info = await SessionManager.getUserInfo();
    final uid = int.tryParse(info?['user_id']?.toString() ?? '') ?? 0;
    if (!mounted) return;
    setState(() {
      _currentUserName = name;
      _currentUserRole = role;
      _currentUserId = uid;
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _extractRequests(Map<String, dynamic>? res) {
    if (res == null) return [];
    final data = res["data"] is Map ? res["data"] as Map : null;
    final rawList = data?["requests"] as List<dynamic>? ??
        res["requests"] as List<dynamic>? ??
        (res["data"] is List ? res["data"] as List<dynamic> : []);
    return rawList
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> _fetchRequests() async {
    setState(() => _isLoading = true);
    try {
      var res = _selectedStatus == "direct"
          ? await ApiServices.getFocusedRequests(
              type: "direct",
              page: 1,
              limit: 50,
            )
          : await ApiServices.getFocusedRequests(
              type: _resolvedType,
              status: _selectedStatus,
              page: 1,
              limit: 50,
            );

      var list = _extractRequests(res);

      // Fallback if backend defaults omitted 'type' to 'mine' instead of manager approvals
      if (_selectedStatus != "direct" && list.isEmpty && _resolvedType == null) {
        for (final candidateType in _candidateManagerTypes) {
          if (!mounted) return;
          final probeRes = await ApiServices.getFocusedRequests(
            type: candidateType,
            status: _selectedStatus,
            page: 1,
            limit: 50,
          );
          final probeList = _extractRequests(probeRes);
          if (probeRes != null &&
              (probeRes["status"] == true || probeRes["status_code"] == 200) &&
              probeList.isNotEmpty) {
            _resolvedType = candidateType;
            list = probeList;
            break;
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _requests = FocusedEditNotificationStore.applyLocalEditsToRequests(list);
      });

      _enrichHistoryEdits(list);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error loading focused requests: $e")),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<Map<String, dynamic>> get _filteredRequests {
    final outlets = FocusedEditNotificationStore.extractUniqueOutlets(_requests);
    final activeOutletId =
        _selectedOutletId != null && outlets.any((o) => o['id'] == _selectedOutletId)
            ? _selectedOutletId
            : null;
    final q = _searchQuery.trim().toLowerCase();
    return _requests.where((r) {
      if (activeOutletId != null &&
          !FocusedEditNotificationStore.requestHasOutlet(r, activeOutletId)) {
        return false;
      }

      if (q.isEmpty) return true;
      final reqId = (r["request_id"] ?? "").toString().toLowerCase();
      final reqBy = (r["requested_by"] is Map ? r["requested_by"]["name"] ?? "" : "")
          .toString()
          .toLowerCase();
      final items = r["items"] as List<dynamic>? ?? [];
      final itemMatch = items.any((it) {
        if (it is! Map) return false;
        final oName = (it["outlet_name"] ?? "").toString().toLowerCase();
        final oId = (it["outlet_id"] ?? "").toString().toLowerCase();
        final pName = (it["product_name"] ?? "").toString().toLowerCase();
        final sName = (it["sku_name"] ?? "").toString().toLowerCase();
        final assignId = (it["assign_id"] ?? "").toString().toLowerCase();
        final desc = (it["description"] ?? "").toString().toLowerCase();
        return oName.contains(q) ||
            oId.contains(q) ||
            pName.contains(q) ||
            sName.contains(q) ||
            assignId.contains(q) ||
            desc.contains(q);
      });
      return reqId.contains(q) || reqBy.contains(q) || itemMatch;
    }).toList();
  }

  Future<void> _openFullEditForRequest(Map<String, dynamic> req) async {
    final requestId = int.tryParse(req["request_id"]?.toString() ?? "") ?? 0;
    if (requestId <= 0) return;

    final reqBy = req["requested_by"] is Map ? req["requested_by"] as Map : null;
    final fseUserId = int.tryParse(reqBy?["user_id"]?.toString() ?? "");
    final fseName = reqBy?["name"]?.toString() ?? "FSE";
    final items = (req["items"] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AddFocusedBrandsScreen(
          initialRequestItems: items,
          managerEditRequestId: requestId,
          managerEditRequestStatus: (req["status"] ?? "").toString().toLowerCase(),
          targetFseUserId: fseUserId,
          targetFseName: fseName,
          editorName: _currentUserName,
          editorRole: _currentUserRole,
        ),
      ),
    );

    if (saved == true && mounted) {
      _fetchRequests();
    }
  }

  void _showReviewDialog(Map<String, dynamic> req, String action) async {
    final res = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ReviewFocusedRequestDialog(
        req: req,
        action: action,
        editorName: _currentUserName,
        editorRole: _currentUserRole,
        apiDateFormat: _apiDateFormat,
        displayDateFormat: _displayDateFormat,
      ),
    );

    if (res == null || !mounted) return;

    final isApprove = action == "approve";
    final isEdit = action == "edit";
    if (res["status"] == true || res["status_code"] == 200) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res["message"]?.toString() ??
                (isEdit
                    ? "Focused data updated successfully"
                    : "Request ${action}d successfully"),
          ),
          backgroundColor: isEdit
              ? const Color(0xFF3949AB)
              : (isApprove ? Colors.green.shade700 : Colors.red.shade700),
        ),
      );
      if (res["local_edit"] == true) {
        setState(() {
          _requests = FocusedEditNotificationStore.applyLocalEditsToRequests(_requests);
        });
      } else {
        _fetchRequests();
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res["message"]?.toString() ?? "Failed to review request",
          ),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  Future<void> _enrichHistoryEdits(List<Map<String, dynamic>> currentList) async {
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

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredRequests;
    final availableOutlets = FocusedEditNotificationStore.extractUniqueOutlets(_requests);
    final providerRole = (context.watch<AppStateProvider>().userRole ?? '').trim();
    final effectiveRole = providerRole.isNotEmpty ? providerRole : _currentUserRole;

    return Scaffold(
      appBar: WavyAppBar(
        title: "FOCUSED BRAND REQUESTS",
        actions: [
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
            FocusedHierarchyStrip(currentRole: effectiveRole),
            _buildFilterTabs(),
            FocusedOutletFilterDropdown(
              outlets: availableOutlets,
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
                                  "No $_selectedStatus focused brand requests found.",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
                                ),
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
                              itemCount: filtered.length,
                              itemBuilder: (context, index) =>
                                  _buildManagerRequestCard(filtered[index], effectiveRole),
                            ),
                    ),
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
            final activeColor = focusedStatusColor(st);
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

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: TextField(
        controller: _searchController,
        onChanged: (val) => setState(() => _searchQuery = val),
        decoration: InputDecoration(
          hintText: "Search by SO name, outlet, product, SKU or ID...",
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

  Widget _buildManagerRequestCard(Map<String, dynamic> req, String effectiveRole) {
    final requestId = int.tryParse(req["request_id"]?.toString() ?? "") ?? 0;
    final status = (req["status"] ?? "pending").toString();
    final isDirect =
        (req["type"] ?? "").toString().toLowerCase() == "direct" || requestId <= 0;
    final createdAt = (req["created_at"] ?? "").toString();
    final reqBy = req["requested_by"] is Map ? req["requested_by"] as Map : null;
    final reqByUserId = int.tryParse(reqBy?["user_id"]?.toString() ?? "") ?? 0;
    final reqByName = reqBy?["name"]?.toString() ?? "Unknown SO";
    final reqByRole = reqBy?["role"]?.toString() ?? "";
    final approver = req["approver"] is Map ? req["approver"] as Map : null;
    final approverName = approver?["name"]?.toString() ?? "";
    final reviewedBy = req["reviewed_by"]?.toString();
    final reviewedAt = req["reviewed_at"]?.toString();
    final remarks = req["remarks"]?.toString();
    final items = (req["items"] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    final statusColor = focusedStatusColor(status);
    final statusBg = focusedStatusBgColor(status);
    final isPending = !isDirect && status.toLowerCase() == "pending";
    final canEditHierarchy = RoleHelper.canEditFocusedBrands(effectiveRole);
    final isOwnRequest =
        _currentUserId > 0 && reqByUserId > 0 && _currentUserId == reqByUserId;
    final canReviewThisRequest = canEditHierarchy &&
        !isOwnRequest &&
        RoleHelper.hierarchyLevel(effectiveRole) >
            RoleHelper.hierarchyLevel(reqByRole);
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
                    isDirect
                        ? "Direct Approval  •  ${items.length} Item(s)"
                        : "Request $requestId  •  ${items.length} Item(s)",
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                ),
                if (!isDirect && requestId > 0) ...[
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
                ],
                if (isDirect) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: focusedStatusBgColor('direct'),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: focusedStatusColor('direct').withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      "DIRECT",
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: focusedStatusColor('direct'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                ],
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
              isDirect
                  ? "Direct by: $reqByName${reqByRole.isNotEmpty ? ' ($reqByRole)' : ''}"
                  : "Requested by: $reqByName${reqByRole.isNotEmpty ? ' ($reqByRole)' : ''}",
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
            if (createdAt.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  isDirect
                      ? "Direct Saved: ${DateFormatter.formatDateTime(createdAt)}"
                      : "Submitted: ${DateFormatter.formatDateTime(createdAt)}",
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ),
            if (!isDirect &&
                reviewedBy != null &&
                reviewedBy.isNotEmpty &&
                reviewedBy != 'null')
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
                onTap: requestId > 0
                    ? () => showFocusedRequestHistorySheet(
                          context,
                          requestId: requestId,
                        )
                    : null,
              ),
            if (isPending && requestId > 0 && canReviewThisRequest) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red.shade700,
                        side: BorderSide(color: Colors.red.shade400),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () => _showReviewDialog(req, "reject"),
                      icon: const Icon(Icons.close, size: 16),
                      label: const Text(
                        "REJECT",
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF3949AB),
                        side: const BorderSide(color: Color(0xFF3949AB)),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () => _openFullEditForRequest(req),
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text(
                        "EDIT",
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade700,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () => _showReviewDialog(req, "approve"),
                      icon: const Icon(Icons.check, size: 16),
                      label: const Text(
                        "APPROVE",
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5),
                      ),
                    ),
                  ),
                ],
              ),
            ] else if (isPending && approverName.isNotEmpty) ...[
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.hourglass_top, size: 15, color: Colors.orange.shade800),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        "Pending approval with $approverName",
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.orange.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReviewFocusedRequestDialog extends StatefulWidget {
  final Map<String, dynamic> req;
  final String action;
  final String editorName;
  final String editorRole;
  final DateFormat apiDateFormat;
  final DateFormat displayDateFormat;

  const _ReviewFocusedRequestDialog({
    required this.req,
    required this.action,
    required this.editorName,
    required this.editorRole,
    required this.apiDateFormat,
    required this.displayDateFormat,
  });

  @override
  State<_ReviewFocusedRequestDialog> createState() => _ReviewFocusedRequestDialogState();
}

class _ReviewFocusedRequestDialogState extends State<_ReviewFocusedRequestDialog> {
  late final int _requestId;
  late final bool _isApprove;
  late final String _reqByName;
  late final List<Map<String, dynamic>> _items;
  late final TextEditingController _remarksController;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _requestId = int.tryParse(widget.req["request_id"]?.toString() ?? "0") ?? 0;
    _isApprove = widget.action == "approve";
    final reqBy = widget.req["requested_by"] is Map ? widget.req["requested_by"] as Map : null;
    _reqByName = reqBy?["name"]?.toString() ?? "FSE";

    _items = (widget.req["items"] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    _remarksController = TextEditingController(
      text: _isApprove ? "Approved" : "",
    );
  }

  @override
  void dispose() {
    _remarksController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final remarks = _remarksController.text.trim();
    if (remarks.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enter remarks")),
      );
      return;
    }

    List<Map<String, dynamic>>? itemsPayload;
    if (_isApprove && _items.isNotEmpty) {
      itemsPayload = [];
      for (final it in _items) {
        final itemId = int.tryParse(it["item_id"]?.toString() ?? "");
        if (itemId == null) continue;
        final qty = int.tryParse(
              (it["target_qty"] ?? it["requested_target_qty"] ?? "0").toString(),
            ) ??
            0;
        final fromStr = (it["from_date"] ?? it["requested_from_date"] ?? "").toString();
        final toStr = (it["to_date"] ?? it["requested_to_date"] ?? "").toString();
        itemsPayload.add({
          "item_id": itemId,
          "target_qty": qty,
          "from_date": fromStr,
          "to_date": toStr,
        });
      }
      if (itemsPayload.isEmpty) itemsPayload = null;
    }

    setState(() => _isSubmitting = true);
    try {
      final res = await ApiServices.reviewFocusedRequest(
        requestId: _requestId,
        action: widget.action,
        remarks: remarks,
        items: itemsPayload,
      );
      if (mounted) {
        Navigator.pop(
          context,
          res ?? {"status": false, "message": "Failed to review request"},
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          Icon(
            _isApprove ? Icons.check_circle : Icons.cancel,
            color: _isApprove ? Colors.green.shade700 : Colors.red.shade700,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _isApprove ? "Approve Focused Request" : "Reject Focused Request",
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Request $_requestId  •  By: $_reqByName",
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 10),
              if (_isApprove && _items.isNotEmpty) ...[
                const Text(
                  "Request Summary:",
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                FocusedRequestOutletGroups(items: _items),
                const SizedBox(height: 6),
              ],
              Text(
                _isApprove ? "Approval Remarks:" : "Rejection Reason / Remarks:",
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _remarksController,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: _isApprove
                      ? "e.g. Approved"
                      : "e.g. Please adjust target qty",
                  filled: true,
                  fillColor: Colors.grey.shade50,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          child: const Text("CANCEL"),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: _isApprove ? Colors.green.shade700 : Colors.red.shade700,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          onPressed: _isSubmitting ? null : _submit,
          child: _isSubmitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : Text(_isApprove ? "APPROVE" : "REJECT"),
        ),
      ],
    );
  }
}
