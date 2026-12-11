import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../constants/app_colors.dart';
import '../../services/api_services.dart';
import '../../utilities/common_widgets.dart';
import '../../utilities/date_formatter.dart';
import '../../utilities/role_helper.dart';
import '../../utilities/wavy_app_bar.dart';

Color focusedStatusColor(String status) {
  switch (status.toLowerCase()) {
    case 'approved':
      return Colors.green.shade700;
    case 'rejected':
      return Colors.red.shade700;
    case 'cancelled':
    case 'canceled':
      return Colors.grey.shade700;
    default:
      return Colors.orange.shade800;
  }
}

Color focusedStatusBgColor(String status) {
  switch (status.toLowerCase()) {
    case 'approved':
      return Colors.green.shade50;
    case 'rejected':
      return Colors.red.shade50;
    case 'cancelled':
    case 'canceled':
      return Colors.grey.shade100;
    default:
      return Colors.orange.shade50;
  }
}

String formatFocusedDisplayDate(dynamic rawDate) {
  if (rawDate == null) return '-';
  final str = rawDate.toString().trim();
  if (str.isEmpty || str.toLowerCase() == 'null') return '-';
  final parsed = DateTime.tryParse(str);
  if (parsed != null) {
    return DateFormat('dd MMM yyyy').format(parsed);
  }
  return str;
}

Widget _buildFocusedSkuDetailsRow(Map<String, dynamic> item) {
  final productName = item['product_name']?.toString() ?? 'Product';
  final skuName = item['sku_name']?.toString() ?? 'SKU';

  final targetQty = item['target_qty'] ?? item['requested_target_qty'] ?? 0;
  final requestedQty = item['requested_target_qty'] ?? targetQty;
  final oldQty = item['old_target_qty'];

  final fromDate = formatFocusedDisplayDate(item['from_date'] ?? item['requested_from_date']);
  final toDate = formatFocusedDisplayDate(item['to_date'] ?? item['requested_to_date']);
  final reqFromDate = formatFocusedDisplayDate(item['requested_from_date']);
  final reqToDate = formatFocusedDisplayDate(item['requested_to_date']);
  final datesModified =
      (reqFromDate != '-' && fromDate != '-' && reqFromDate != fromDate) ||
          (reqToDate != '-' && toDate != '-' && reqToDate != toDate);

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        "${productName.toUpperCase()} • $skuName",
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: Color(0xFF1B5E20),
        ),
      ),
      const SizedBox(height: 5),
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.date_range, size: 13, color: Colors.grey.shade600),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        "$fromDate to $toDate",
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                      ),
                    ),
                  ],
                ),
                if (datesModified)
                  Padding(
                    padding: const EdgeInsets.only(top: 2, left: 17),
                    child: Text(
                      "Original: $reqFromDate to $reqToDate",
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.amber.shade900,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: requestedQty.toString() != targetQty.toString()
                  ? Colors.amber.shade50
                  : const Color(0xFFDCFCE7),
              borderRadius: BorderRadius.circular(6),
              border: requestedQty.toString() != targetQty.toString()
                  ? Border.all(color: Colors.amber.shade300)
                  : null,
            ),
            child: Text(
              oldQty != null
                  ? "Old: $oldQty → Target: $targetQty"
                  : (requestedQty.toString() != targetQty.toString()
                      ? "Req: $requestedQty → Edited: $targetQty"
                      : "Target: $targetQty"),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: requestedQty.toString() != targetQty.toString()
                    ? Colors.amber.shade900
                    : const Color(0xFF15803D),
              ),
            ),
          ),
        ],
      ),
    ],
  );
}

/// Renders all SKU items in a request grouped by outlet so each outlet header appears once.
class FocusedRequestOutletGroups extends StatelessWidget {
  final List<Map<String, dynamic>> items;

  const FocusedRequestOutletGroups({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (final item in items) {
      final rawId = (item['outlet_id']?.toString() ?? '').trim();
      final rawName = (item['outlet_name']?.toString() ?? 'Outlet').trim();
      final key = rawId.isNotEmpty ? rawId : rawName.toLowerCase();
      grouped.putIfAbsent(key, () => []).add(item);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: grouped.values.map((outletItems) {
        final first = outletItems.first;
        final outletName = first['outlet_name']?.toString() ?? 'Outlet';
        final outletId = (first['outlet_id']?.toString() ?? '').trim();

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.storefront, size: 15, color: AppColors.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      outletId.isNotEmpty
                          ? "${outletName.toUpperCase()} (ID: $outletId)"
                          : outletName.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(height: 12),
              for (int i = 0; i < outletItems.length; i++) ...[
                if (i > 0) Divider(height: 14, color: Colors.grey.shade200),
                _buildFocusedSkuDetailsRow(outletItems[i]),
              ],
            ],
          ),
        );
      }).toList(),
    );
  }
}

class FocusedRequestItemTile extends StatelessWidget {
  final Map<String, dynamic> item;

  const FocusedRequestItemTile({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final outletName = item['outlet_name']?.toString() ?? 'Outlet';
    final outletId = item['outlet_id']?.toString() ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.storefront, size: 14, color: AppColors.primary),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  "${outletName.toUpperCase()} (ID: $outletId)",
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          _buildFocusedSkuDetailsRow(item),
        ],
      ),
    );
  }
}

class FocusedEditInfo {
  final String editedByName;
  final String editedByRole;
  final String? editedAt;
  final String? remarks;
  final int changedItemCount;

  const FocusedEditInfo({
    required this.editedByName,
    required this.editedByRole,
    this.editedAt,
    this.remarks,
    required this.changedItemCount,
  });
}

/// Session-local edit store for Focused Brands UI preview until edit/notification APIs are added.
class FocusedEditNotificationStore {
  static final Map<int, Map<String, dynamic>> _localEditsByRequestId = {};

  static void recordLocalEdit({
    required int requestId,
    required String editedByName,
    required String editedByRole,
    required String remarks,
    required List<Map<String, dynamic>> updatedItems,
  }) {
    _localEditsByRequestId[requestId] = {
      'edited_by': editedByName,
      'edited_by_role': editedByRole,
      'edited_at': DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now()),
      'edit_remarks': remarks,
      'items': updatedItems.map((e) => Map<String, dynamic>.from(e)).toList(),
    };
  }

  static List<Map<String, dynamic>> applyLocalEditsToRequests(
    List<Map<String, dynamic>> requests,
  ) {
    return requests.map((req) {
      final reqId = int.tryParse(req['request_id']?.toString() ?? '') ?? 0;
      final local = _localEditsByRequestId[reqId];
      if (local == null) return req;

      final merged = Map<String, dynamic>.from(req);
      // Respect server-provided edited_by when backend later adds it; otherwise apply UI-session edit.
      final hasServerEdit = (merged['edited_by'] ?? '').toString().trim().isNotEmpty &&
          merged['edited_by'].toString() != 'null';
      if (!hasServerEdit) {
        merged['edited_by'] = local['edited_by'];
        merged['edited_by_role'] = local['edited_by_role'];
        merged['edited_at'] = local['edited_at'];
        merged['edit_remarks'] = local['edit_remarks'];
        merged['items'] = local['items'];
      }
      return merged;
    }).toList();
  }

  static int countChangedItems(Map<String, dynamic> req) {
    final items = req['items'] as List<dynamic>? ?? [];
    int changed = 0;
    for (final it in items) {
      if (it is! Map) continue;
      final tQty = (it['target_qty'] ?? '').toString();
      final rQty = (it['requested_target_qty'] ?? tQty).toString();
      final fDate = (it['from_date'] ?? '').toString();
      final rFDate = (it['requested_from_date'] ?? fDate).toString();
      final toDate = (it['to_date'] ?? '').toString();
      final rToDate = (it['requested_to_date'] ?? toDate).toString();
      if (tQty != rQty || fDate != rFDate || toDate != rToDate) {
        changed++;
      }
    }
    return changed;
  }

  static FocusedEditInfo? extractEditInfo(Map<String, dynamic> req) {
    final rawEditedBy = req['edited_by'] ?? req['modified_by'] ?? req['last_edited_by'];
    String editedByName = '';
    String editedByRole = '';

    if (rawEditedBy is Map) {
      editedByName = (rawEditedBy['name'] ?? '').toString().trim();
      editedByRole = (rawEditedBy['role'] ?? rawEditedBy['rolecode'] ?? '').toString().trim();
    } else if (rawEditedBy != null && rawEditedBy.toString() != 'null') {
      editedByName = rawEditedBy.toString().trim();
    }

    if (editedByRole.isEmpty) {
      editedByRole =
          (req['edited_by_role'] ?? req['modified_by_role'] ?? '').toString().trim();
    }

    final changedCount = countChangedItems(req);

    // Fallback: if backend already shows modified qty/dates with reviewed_by
    if (editedByName.isEmpty && changedCount > 0) {
      final revBy = (req['reviewed_by'] ?? '').toString().trim();
      if (revBy.isNotEmpty && revBy != 'null') {
        editedByName = revBy;
      } else if (req['approver'] is Map) {
        editedByName = (req['approver']['name'] ?? '').toString().trim();
      }
    }

    if (editedByName.isEmpty) return null;

    final editedAt =
        (req['edited_at'] ?? req['modified_at'] ?? req['reviewed_at'])?.toString();
    final editRemarks =
        (req['edit_remarks'] ?? req['remarks'])?.toString();

    return FocusedEditInfo(
      editedByName: editedByName,
      editedByRole: editedByRole,
      editedAt: editedAt == 'null' ? null : editedAt,
      remarks: editRemarks == 'null' ? null : editRemarks,
      changedItemCount: changedCount > 0 ? changedCount : 1,
    );
  }
}

/// Visual strip showing the 4 hierarchy levels: FSE / SO -> ASM -> RSM -> HOD / ADMIN.
class FocusedHierarchyStrip extends StatelessWidget {
  final String? currentRole;

  const FocusedHierarchyStrip({super.key, required this.currentRole});

  @override
  Widget build(BuildContext context) {
    final activeRank = RoleHelper.hierarchyLevel(currentRole);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFEEF2FF),
        border: Border(bottom: BorderSide(color: Colors.indigo.shade100)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.account_tree_outlined, size: 14, color: Color(0xFF303865)),
              const SizedBox(width: 5),
              const Expanded(
                child: Text(
                  "APPROVAL & EDIT HIERARCHY",
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF303865),
                  ),
                ),
              ),
              if (activeRank >= 2)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    "Can Edit & Approve",
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF15803D),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: List.generate(RoleHelper.focusedHierarchyLevels.length, (idx) {
                final rank = idx + 1;
                final label = RoleHelper.focusedHierarchyLevels[idx];
                final isCurrent = rank == activeRank;
                final isHigher = rank > 1;

                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? const Color(0xFF303865)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: isCurrent
                              ? const Color(0xFF303865)
                              : (isHigher ? Colors.indigo.shade200 : Colors.grey.shade300),
                        ),
                      ),
                      child: Text(
                        "$rank. $label",
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: isCurrent ? FontWeight.bold : FontWeight.w600,
                          color: isCurrent ? Colors.white : Colors.black87,
                        ),
                      ),
                    ),
                    if (idx < RoleHelper.focusedHierarchyLevels.length - 1)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Icon(
                          Icons.arrow_forward_ios,
                          size: 10,
                          color: Colors.indigo.shade400,
                        ),
                      ),
                  ],
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

/// Banner shown on a request card when a manager in the hierarchy has edited FSE data.
class FocusedEditedByBanner extends StatelessWidget {
  final FocusedEditInfo info;
  final VoidCallback? onTap;

  const FocusedEditedByBanner({
    super.key,
    required this.info,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final roleLabel = info.editedByRole.isNotEmpty
        ? " (${RoleHelper.hierarchyBadge(info.editedByRole)})"
        : "";
    final whenText = (info.editedAt != null && info.editedAt!.isNotEmpty)
        ? " • ${DateFormatter.formatDateTime(info.editedAt!)}"
        : "";

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.amber.shade50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.amber.shade400),
        ),
        child: Row(
          children: [
            Icon(Icons.edit_notifications_outlined, size: 16, color: Colors.amber.shade900),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Edited by ${info.editedByName.toUpperCase()}$roleLabel",
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: Colors.amber.shade900,
                    ),
                  ),
                  Text(
                    "${info.changedItemCount} item(s) updated$whenText",
                    style: TextStyle(fontSize: 10.5, color: Colors.brown.shade700),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              Icon(Icons.chevron_right, size: 18, color: Colors.amber.shade900),
          ],
        ),
      ),
    );
  }
}

class FocusedOutletsHistoryScreen extends StatefulWidget {
  const FocusedOutletsHistoryScreen({super.key});

  @override
  State<FocusedOutletsHistoryScreen> createState() => _FocusedOutletsHistoryScreenState();
}

class _FocusedOutletsHistoryScreenState extends State<FocusedOutletsHistoryScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _outlets = [];
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fetchOutlets();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchOutlets() async {
    setState(() => _isLoading = true);
    final res = await ApiServices.getFocusedOutletsHistory(
      search: _searchQuery.trim().isEmpty ? null : _searchQuery.trim(),
    );
    if (!mounted) return;
    final data = res != null && res['data'] is Map ? res['data'] as Map : null;
    final list = data?['outlets'] as List<dynamic>? ?? [];
    setState(() {
      _outlets = list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: WavyAppBar(
        title: "FOCUSED OUTLETS",
        actions: [
          IconButton(
            tooltip: "Refresh",
            icon: const Icon(Icons.sync, color: Colors.white),
            onPressed: _fetchOutlets,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: TextField(
              controller: _searchController,
              onSubmitted: (_) => _fetchOutlets(),
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: InputDecoration(
                hintText: "Search outlet name or route...",
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_searchQuery.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                          _fetchOutlets();
                        },
                      ),
                    IconButton(
                      icon: const Icon(Icons.arrow_forward, size: 18, color: AppColors.primary),
                      onPressed: _fetchOutlets,
                    ),
                  ],
                ),
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: LogoProgressIndicator())
                : _outlets.isEmpty
                    ? Center(
                        child: Text(
                          "No focused outlets found",
                          style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _fetchOutlets,
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                          itemCount: _outlets.length,
                          itemBuilder: (context, index) {
                            final o = _outlets[index];
                            final employee = o['employee'] is Map ? o['employee'] as Map : null;
                            final isFocused = o['outlet_focused']?.toString().toUpperCase() == 'YES';
                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            (o['outlet_name'] ?? 'Outlet').toString().toUpperCase(),
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        if (isFocused)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF1B5E20),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: const Text(
                                              "FOCUS",
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      "ID: ${o['outlet_id']} • Mobile: ${o['mobile'] ?? '-'} • Route: ${o['route_name'] ?? '-'}",
                                      style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                                    ),
                                    if (employee != null) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        "Employee: ${employee['name'] ?? '-'}",
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}
