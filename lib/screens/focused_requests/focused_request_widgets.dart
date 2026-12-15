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
    case 'direct':
      return const Color(0xFF0284C7);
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
    case 'direct':
      return const Color(0xFFE0F2FE);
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
  final qtyModified = requestedQty.toString() != targetQty.toString() ||
      (oldQty != null && oldQty.toString() != targetQty.toString());
  final description = (item['description'] ?? '').toString().trim();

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
              color: qtyModified ? Colors.amber.shade50 : const Color(0xFFDCFCE7),
              borderRadius: BorderRadius.circular(6),
              border: qtyModified ? Border.all(color: Colors.amber.shade300) : null,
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
                color: qtyModified ? Colors.amber.shade900 : const Color(0xFF15803D),
              ),
            ),
          ),
        ],
      ),
      if (description.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            description,
            style: TextStyle(
              fontSize: 10.5,
              color: Colors.blueGrey.shade700,
              fontStyle: FontStyle.italic,
            ),
          ),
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

  /// Queries `focused_history` for reviewed/modified requests so SO & Managers see exact editor name/role.
  static Future<Map<int, Map<String, dynamic>>> fetchHistoryEditsForRequests(
    List<Map<String, dynamic>> requests,
  ) async {
    final candidates = requests.where((r) {
      final reqId = int.tryParse(r['request_id']?.toString() ?? '') ?? 0;
      if (reqId <= 0) return false;
      final hasRole = (r['edited_by_role'] ?? '').toString().trim().isNotEmpty;
      if (hasRole) return false;
      final revBy = (r['reviewed_by'] ?? '').toString().trim();
      return (revBy.isNotEmpty && revBy != 'null') || countChangedItems(r) > 0;
    }).take(10).toList();

    if (candidates.isEmpty) return {};

    final futures = candidates.map((r) async {
      final reqId = int.tryParse(r['request_id']?.toString() ?? '') ?? 0;
      final histRes = await ApiServices.getFocusedRequestHistory(requestId: reqId);
      if (histRes == null || histRes['data'] is! Map) return null;
      return {'reqId': reqId, 'data': histRes['data'] as Map};
    });

    final results = await Future.wait(futures);
    final Map<int, Map<String, dynamic>> updates = {};

    for (final entry in results) {
      if (entry == null) continue;
      final reqId = entry['reqId'] as int;
      final data = entry['data'] as Map;
      final timeline = (data['timeline'] as List<dynamic>? ?? []).whereType<Map>().toList();
      final editedEvents = timeline
          .where((ev) => (ev['event'] ?? '').toString().toLowerCase() == 'edited')
          .toList();
      final changes = (data['changes'] as List<dynamic>? ?? []).whereType<Map>().toList();
      if (editedEvents.isEmpty && changes.isEmpty) continue;

      final latestEdit = editedEvents.isNotEmpty ? editedEvents.last : null;
      final byMap = latestEdit?['by'] is Map
          ? latestEdit!['by'] as Map
          : (changes.isNotEmpty && changes.first['changed_by'] is Map
              ? changes.first['changed_by'] as Map
              : null);
      final name = byMap?['name']?.toString() ?? '';
      final role = (byMap?['role'] ?? byMap?['type'] ?? '').toString().toUpperCase();
      final at = (latestEdit?['at'] ?? changes.firstOrNull?['changed_at'])?.toString();
      if (name.isNotEmpty) {
        updates[reqId] = {
          'edited_by': name,
          'edited_by_role': role,
          if (at != null && at.isNotEmpty) 'edited_at': at,
          if (latestEdit?['message'] != null)
            'edit_remarks': latestEdit!['message'].toString(),
        };
      }
    }
    return updates;
  }

  /// Extracts unique outlets referenced in the fetched focused requests, sorted by name.
  static List<Map<String, String>> extractUniqueOutlets(
    List<Map<String, dynamic>> requests,
  ) {
    final Map<String, String> byId = {};
    for (final req in requests) {
      final items = req['items'] as List<dynamic>? ?? [];
      for (final raw in items) {
        if (raw is! Map) continue;
        final outletId = (raw['outlet_id'] ?? '').toString().trim();
        if (outletId.isEmpty) continue;
        final outletName = (raw['outlet_name'] ?? 'Outlet $outletId').toString().trim();
        byId.putIfAbsent(outletId, () => outletName);
      }
    }
    final list = byId.entries
        .map((e) => {'id': e.key, 'name': e.value})
        .toList();
    list.sort((a, b) => a['name']!.toLowerCase().compareTo(b['name']!.toLowerCase()));
    return list;
  }

  /// Returns true if any item in the focused request belongs to [outletId].
  static bool requestHasOutlet(Map<String, dynamic> req, String outletId) {
    final items = req['items'] as List<dynamic>? ?? [];
    return items.any(
      (raw) => raw is Map && (raw['outlet_id'] ?? '').toString().trim() == outletId,
    );
  }
}

/// Shared Outlet dropdown filter bar for Focused Brand request screens.
class FocusedOutletFilterDropdown extends StatelessWidget {
  final List<Map<String, String>> outlets;
  final String? selectedOutletId;
  final ValueChanged<String?> onChanged;

  const FocusedOutletFilterDropdown({
    super.key,
    required this.outlets,
    required this.selectedOutletId,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveValue =
        selectedOutletId != null && outlets.any((o) => o['id'] == selectedOutletId)
            ? selectedOutletId
            : null;
    final hasSelection = effectiveValue != null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: hasSelection
                ? AppColors.primary.withValues(alpha: 0.5)
                : Colors.grey.shade300,
          ),
        ),
        child: Row(
          children: [
            const Icon(Icons.storefront_outlined, size: 18, color: AppColors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String?>(
                  isExpanded: true,
                  value: effectiveValue,
                  isDense: true,
                  hint: const Text(
                    "All Outlets",
                    style: TextStyle(fontSize: 12.5, color: Colors.black87),
                  ),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: hasSelection ? FontWeight.bold : FontWeight.w500,
                    color: hasSelection ? AppColors.primary : Colors.black87,
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text("All Outlets"),
                    ),
                    ...outlets.map((o) {
                      final id = o['id'] ?? '';
                      final name = (o['name'] ?? '').toUpperCase();
                      return DropdownMenuItem<String?>(
                        value: id,
                        child: Text(
                          "$name (ID: $id)",
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }),
                  ],
                  onChanged: onChanged,
                ),
              ),
            ),
            if (hasSelection)
              IconButton(
                constraints: const BoxConstraints(),
                padding: const EdgeInsets.all(4),
                tooltip: "Clear Outlet Filter",
                icon: const Icon(Icons.close, size: 17, color: Colors.red),
                onPressed: () => onChanged(null),
              ),
          ],
        ),
      ),
    );
  }
}

/// Visual strip showing the 3 hierarchy levels: FSE / SO -> ASM -> RSM.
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

Future<void> showFocusedRequestHistorySheet(
  BuildContext context, {
  int? requestId,
  int? outletId,
  String? outletName,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => FocusedRequestHistorySheet(
      requestId: requestId,
      outletId: outletId,
      outletName: outletName,
    ),
  );
}

class FocusedRequestHistorySheet extends StatefulWidget {
  final int? requestId;
  final int? outletId;
  final String? outletName;

  const FocusedRequestHistorySheet({
    super.key,
    this.requestId,
    this.outletId,
    this.outletName,
  });

  @override
  State<FocusedRequestHistorySheet> createState() =>
      _FocusedRequestHistorySheetState();
}

class _FocusedRequestHistorySheetState
    extends State<FocusedRequestHistorySheet> {
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _historyData;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final res = await ApiServices.getFocusedRequestHistory(
      requestId: widget.requestId,
      outletId: widget.outletId,
    );
    if (!mounted) return;
    if (res != null &&
        (res['status'] == true || res['status_code'] == 200) &&
        res['data'] is Map) {
      setState(() {
        _historyData = Map<String, dynamic>.from(res['data'] as Map);
        _isLoading = false;
      });
    } else {
      setState(() {
        _error = res?['message']?.toString() ?? 'Failed to load history.';
        _isLoading = false;
      });
    }
  }

  Color _eventColor(String event) {
    switch (event.toLowerCase()) {
      case 'approved':
        return Colors.green.shade700;
      case 'rejected':
        return Colors.red.shade700;
      case 'edited':
        return Colors.amber.shade900;
      case 'cancelled':
      case 'canceled':
        return Colors.grey.shade700;
      default:
        return const Color(0xFF3949AB);
    }
  }

  IconData _eventIcon(String event) {
    switch (event.toLowerCase()) {
      case 'approved':
        return Icons.check_circle_outline;
      case 'rejected':
        return Icons.cancel_outlined;
      case 'edited':
        return Icons.edit_outlined;
      case 'cancelled':
      case 'canceled':
        return Icons.block;
      default:
        return Icons.send_outlined;
    }
  }

  String _formatChangeValue(String field, dynamic raw) {
    if (raw == null || raw.toString() == 'null') return '-';
    if (field.contains('date')) return formatFocusedDisplayDate(raw);
    return raw.toString();
  }

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.of(context).size.height * 0.82;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  const Icon(Icons.history, color: Color(0xFF303865)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      (widget.requestId != null && widget.requestId! > 0)
                          ? "Request ${widget.requestId} History"
                          : "${(widget.outletName ?? 'Outlet ${widget.outletId ?? ''}').toUpperCase()} History",
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh, size: 20),
                    onPressed: _loadHistory,
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: LogoProgressIndicator()),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.red.shade700, fontSize: 13),
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton(
                      onPressed: _loadHistory,
                      child: const Text("RETRY"),
                    ),
                  ],
                ),
              )
            else
              Flexible(child: _buildHistoryBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryBody() {
    final data = _historyData ?? const {};
    final req = data['request'] is Map
        ? Map<String, dynamic>.from(data['request'] as Map)
        : <String, dynamic>{};
    final timeline = (data['timeline'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final changes = (data['changes'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final savedChanges = (data['saved_changes'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    final status = (req['status'] ?? '').toString();
    final statusColor = focusedStatusColor(status);
    final reqBy = req['requested_by'] is Map ? req['requested_by'] as Map : null;
    final approver = req['approver'] is Map ? req['approver'] as Map : null;
    final reviewer = req['reviewer'] is Map ? req['reviewer'] as Map : null;

    final hasNestedChangesInTimeline = timeline.any(
      (ev) => (ev['changes'] as List<dynamic>? ?? []).isNotEmpty,
    );

    if (req.isEmpty && timeline.isEmpty && changes.isEmpty && savedChanges.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.history_toggle_off, size: 44, color: Colors.grey.shade400),
              const SizedBox(height: 10),
              const Text(
                "No history records available",
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                "Timeline and change history will appear here once available.",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (req.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        (req['request_id'] ?? widget.requestId) != null
                            ? "Request ${req['request_id'] ?? widget.requestId} • ${req['item_count'] ?? 0} Item(s)"
                            : "${(widget.outletName ?? 'Direct Approval').toUpperCase()} • ${req['item_count'] ?? 0} Item(s)",
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (status.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: focusedStatusBgColor(status),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: statusColor.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Text(
                            status.toUpperCase(),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: statusColor,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (reqBy != null)
                    Text(
                      "Requested By: ${reqBy['name'] ?? '-'} (${reqBy['role'] ?? 'FSE'})",
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  if (approver != null)
                    Text(
                      "Approver: ${approver['name'] ?? '-'}",
                      style:
                          TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
                    ),
                  if (reviewer != null && (reviewer['name'] ?? '').toString().isNotEmpty)
                    Text(
                      "Reviewed By: ${reviewer['name']} (${(reviewer['role'] ?? reviewer['type'] ?? '').toString().toUpperCase()})",
                      style:
                          TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
                    ),
                  if ((req['remarks'] ?? '').toString().trim().isNotEmpty &&
                      req['remarks'].toString() != 'null')
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        "Remarks: ${req['remarks']}",
                        style: TextStyle(
                          fontSize: 11.5,
                          fontStyle: FontStyle.italic,
                          color: Colors.grey.shade800,
                        ),
                      ),
                    ),
                ],
              ),
            ),

          if (timeline.isNotEmpty) ...[
            const Text(
              "TIMELINE",
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                color: Color(0xFF303865),
              ),
            ),
            const SizedBox(height: 8),
            ...timeline.map((ev) {
              final eventName = (ev['event'] ?? '').toString();
              final color = _eventColor(eventName);
              final at = (ev['at'] ?? '').toString();
              final msg = (ev['message'] ?? '').toString();
              final byMap = ev['by'] is Map ? ev['by'] as Map : null;
              final byName = byMap?['name']?.toString() ?? '';
              final byRole =
                  (byMap?['role'] ?? byMap?['type'] ?? '').toString().toUpperCase();
              final evRemarks = ev['remarks']?.toString();
              final evChanges = (ev['changes'] as List<dynamic>? ?? [])
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList();

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: color.withValues(alpha: 0.35)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(_eventIcon(eventName), size: 17, color: color),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            eventName.toUpperCase(),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: color,
                            ),
                          ),
                        ),
                        if (at.isNotEmpty)
                          Text(
                            DateFormatter.formatDateTime(at),
                            style: TextStyle(
                              fontSize: 10.5,
                              color: Colors.grey.shade600,
                            ),
                          ),
                      ],
                    ),
                    if (msg.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        msg,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                        ),
                      ),
                    ] else if (byName.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        "$byName${byRole.isNotEmpty ? ' ($byRole)' : ''}",
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (evRemarks != null &&
                        evRemarks.trim().isNotEmpty &&
                        evRemarks != 'null')
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          "Remarks: $evRemarks",
                          style: TextStyle(
                            fontSize: 11.5,
                            fontStyle: FontStyle.italic,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ),
                    if (evChanges.isNotEmpty) ...[
                      const Divider(height: 14),
                      ...evChanges.map((ch) => _buildFieldChangeRow(ch)),
                    ],
                  ],
                ),
              );
            }),
          ],

          if (!hasNestedChangesInTimeline && changes.isNotEmpty) ...[
            const SizedBox(height: 6),
            const Text(
              "EDITED FIELDS",
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                color: Color(0xFF303865),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.amber.shade300),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: changes.map(_buildFieldChangeRow).toList(),
              ),
            ),
          ],

          if (savedChanges.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text(
              "FINAL SAVED TARGETS",
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                color: Color(0xFF15803D),
              ),
            ),
            const SizedBox(height: 8),
            ...savedChanges.map((sc) {
              final outlet = sc['outlet_name']?.toString() ?? 'Outlet';
              final product = sc['product_name']?.toString() ?? '';
              final sku = sc['sku_name']?.toString() ?? '';
              final desc = sc['description']?.toString() ?? '';
              final newMap = sc['new'] is Map ? sc['new'] as Map : null;
              final qty = newMap?['target_qty']?.toString() ?? '';
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            "${outlet.toUpperCase()} • $product",
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (qty.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF15803D),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              "Target: $qty",
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (sku.isNotEmpty)
                      Text(
                        sku,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1B5E20),
                        ),
                      ),
                    if (desc.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          desc,
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildFieldChangeRow(Map<String, dynamic> ch) {
    final outlet = (ch['outlet_name'] ?? '').toString();
    final sku = (ch['sku_name'] ?? '').toString();
    final field = (ch['field'] ?? '').toString();
    final label = (ch['label'] ?? field).toString();
    final reqVal = _formatChangeValue(field, ch['requested']);
    final finalVal = _formatChangeValue(field, ch['final']);
    final byMap = ch['changed_by'] is Map ? ch['changed_by'] as Map : null;
    final byName = (byMap?['name'] ?? '').toString();
    final byRole =
        (byMap?['role'] ?? byMap?['type'] ?? '').toString().toUpperCase();

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.amber.shade50,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: Colors.amber.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "${outlet.toUpperCase()} • $sku",
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Text(
                "$label: ",
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.brown.shade800,
                ),
              ),
              Expanded(
                child: Text(
                  "$reqVal  →  $finalVal",
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: Colors.amber.shade900,
                  ),
                ),
              ),
            ],
          ),
          if (byName.isNotEmpty)
            Text(
              "By $byName${byRole.isNotEmpty ? ' ($byRole)' : ''}",
              style: TextStyle(fontSize: 10, color: Colors.grey.shade700),
            ),
        ],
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
