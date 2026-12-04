import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../constants/app_colors.dart';
import '../../services/api_services.dart';
import '../../utilities/common_widgets.dart';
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
            child: Row(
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
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFDCFCE7),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              oldQty != null
                  ? "Old: $oldQty → Target: $targetQty"
                  : (requestedQty.toString() != targetQty.toString()
                      ? "Req: $requestedQty → Appr: $targetQty"
                      : "Target: $targetQty"),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Color(0xFF15803D),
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
