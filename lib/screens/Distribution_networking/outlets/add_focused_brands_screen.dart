import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../constants/app_colors.dart';
import '../../../permissions/AppStateProvider.dart';
import '../../../services/api_services.dart';
import '../../../utilities/common_widgets.dart';
import '../../../utilities/role_helper.dart';
import 'outlet_activity_provider.dart';
import 'outlet_provider.dart';
import '../../focused_requests/focused_request_widgets.dart';
import '../../focused_requests/my_focused_requests_screen.dart';
import '../../focused_requests/focused_brand_requests_screen.dart';

class _SkuAssignmentItem {
  final int skuId;
  final String skuName;
  bool isSelected;
  final bool wasInitiallyActive;
  final TextEditingController targetController;
  DateTime? fromDate;
  DateTime? toDate;

  _SkuAssignmentItem({
    required this.skuId,
    required this.skuName,
    this.isSelected = false,
    this.wasInitiallyActive = false,
    String initialTarget = '',
    this.fromDate,
    this.toDate,
  }) : targetController = TextEditingController(text: initialTarget);

  String get statusLabel {
    if (isSelected) return 'ACTIVE';
    if (wasInitiallyActive) return 'INACTIVE';
    return '-';
  }

  _SkuAssignmentItem clone() {
    return _SkuAssignmentItem(
      skuId: skuId,
      skuName: skuName,
      isSelected: isSelected,
      wasInitiallyActive: wasInitiallyActive,
      initialTarget: targetController.text,
      fromDate: fromDate,
      toDate: toDate,
    );
  }

  void dispose() {
    targetController.dispose();
  }
}

class _ProductAssignmentGroup {
  final int productId;
  final String productName;
  final List<_SkuAssignmentItem> skus;

  _ProductAssignmentGroup({
    required this.productId,
    required this.productName,
    required this.skus,
  });

  bool get isAllSelected => skus.isNotEmpty && skus.every((s) => s.isSelected);
  int get selectedCount => skus.where((s) => s.isSelected).length;
  bool get hasAnyChanges => skus.any((s) => s.isSelected || s.wasInitiallyActive);

  _ProductAssignmentGroup clone() {
    return _ProductAssignmentGroup(
      productId: productId,
      productName: productName,
      skus: skus.map((s) => s.clone()).toList(),
    );
  }

  void dispose() {
    for (final s in skus) {
      s.dispose();
    }
  }
}

class _OutletAssignedData {
  final Outlet outlet;
  final List<_ProductAssignmentGroup> productGroups;

  _OutletAssignedData({
    required this.outlet,
    required this.productGroups,
  });

  int get activeProductsCount =>
      productGroups.where((g) => g.skus.any((s) => s.isSelected)).length;

  int get activeSkusCount {
    int count = 0;
    for (final g in productGroups) {
      count += g.skus.where((s) => s.isSelected).length;
    }
    return count;
  }

  int get inactiveSkusCount {
    int count = 0;
    for (final g in productGroups) {
      count += g.skus.where((s) => !s.isSelected && s.wasInitiallyActive).length;
    }
    return count;
  }

  int get totalTargetQty {
    int sum = 0;
    for (final g in productGroups) {
      for (final s in g.skus) {
        if (s.isSelected) {
          sum += int.tryParse(s.targetController.text.trim()) ?? 0;
        }
      }
    }
    return sum;
  }

  bool get hasSubmittableItems => activeSkusCount > 0 || inactiveSkusCount > 0;

  void dispose() {
    for (final g in productGroups) {
      g.dispose();
    }
  }
}

class AddFocusedBrandsScreen extends StatefulWidget {
  final int? initialRouteId;
  final String? initialRouteName;
  final List<Map<String, dynamic>>? initialRequestItems;
  final int? resubmitRequestId;
  final String? rejectionRemarks;
  final int? managerEditRequestId;
  final String? managerEditRequestStatus;
  final int? targetFseUserId;
  final String? targetFseName;
  final String? editorName;
  final String? editorRole;

  const AddFocusedBrandsScreen({
    super.key,
    this.initialRouteId,
    this.initialRouteName,
    this.initialRequestItems,
    this.resubmitRequestId,
    this.rejectionRemarks,
    this.managerEditRequestId,
    this.managerEditRequestStatus,
    this.targetFseUserId,
    this.targetFseName,
    this.editorName,
    this.editorRole,
  });

  @override
  State<AddFocusedBrandsScreen> createState() => _AddFocusedBrandsScreenState();
}

class _AddFocusedBrandsScreenState extends State<AddFocusedBrandsScreen> {
  bool _isLoadingOutlets = true;
  bool _didApplyInitialPrefill = false;
  String? _errorMessage;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  List<Outlet> _outlets = [];
  final Map<String, _OutletAssignedData> _stagedAssignments = {};
  final Set<String> _selectedOutletIds = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _loadInitialData();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    for (final item in _stagedAssignments.values) {
      item.dispose();
    }
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    setState(() {
      _isLoadingOutlets = true;
      _errorMessage = null;
    });

    final actProvider = context.read<OutletActivityProvider>();
    await Future.wait([
      _fetchRouteOutlets(),
      actProvider.fetchProductsWithSkus(),
    ]);

    if (!_didApplyInitialPrefill &&
        widget.initialRequestItems != null &&
        widget.initialRequestItems!.isNotEmpty) {
      _applyInitialRequestPrefill(actProvider.productsWithSkus);
      _didApplyInitialPrefill = true;
    }

    if (mounted) {
      setState(() {
        _isLoadingOutlets = false;
      });
    }
  }

  void _applyInitialRequestPrefill(List<dynamic> catalogProducts) {
    final Map<String, List<Map<String, dynamic>>> itemsByOutlet = {};
    for (final rawItem in widget.initialRequestItems!) {
      final oIdStr = (rawItem['outlet_id'] ?? '').toString().trim();
      if (oIdStr.isEmpty) continue;
      itemsByOutlet.putIfAbsent(oIdStr, () => []).add(rawItem);
    }

    if (itemsByOutlet.isEmpty) return;

    for (final entry in itemsByOutlet.entries) {
      final oIdStr = entry.key;
      final reqItems = entry.value;

      Outlet? matchedOutlet;
      for (final o in _outlets) {
        if (o.id == oIdStr) {
          matchedOutlet = o;
          break;
        }
      }
      if (matchedOutlet == null) {
        matchedOutlet = Outlet(
          id: oIdStr,
          name: (reqItems.first['outlet_name'] ?? 'Outlet $oIdStr').toString(),
          owner: '',
          phone: '',
          type: '',
          latitude: 0,
          longitude: 0,
        );
        _outlets.add(matchedOutlet);
      }

      final Map<String, Map<String, dynamic>> prefillByKey = {};
      for (final it in reqItems) {
        final pId = int.tryParse(it['product_id']?.toString() ?? '');
        final sId = int.tryParse(it['sku_id']?.toString() ?? '');
        if (pId != null && sId != null) {
          prefillByKey['${pId}_$sId'] = it;
        }
      }

      final List<_ProductAssignmentGroup> builtGroups = [];
      for (final rawProd in catalogProducts) {
        if (rawProd is! Map) continue;
        final pId = int.tryParse(rawProd['product_id']?.toString() ?? '');
        if (pId == null) continue;
        final pName = (rawProd['product_name'] ?? 'Unknown Product').toString();
        final rawSkus = rawProd['skus'] as List<dynamic>? ?? [];
        if (rawSkus.isEmpty) continue;

        final List<_SkuAssignmentItem> skuItems = [];
        for (final rawSku in rawSkus) {
          if (rawSku is! Map) continue;
          final sId = int.tryParse(rawSku['sku_id']?.toString() ?? '');
          if (sId == null) continue;
          final sName =
              (rawSku['sku_displayname'] ?? rawSku['sku_name'] ?? 'SKU $sId')
                  .toString();

          final prefill = prefillByKey['${pId}_$sId'];
          if (prefill != null) {
            final qtyStr =
                (prefill['requested_target_qty'] ?? prefill['target_qty'] ?? '')
                    .toString();
            final fromDt = DateTime.tryParse(
              (prefill['requested_from_date'] ?? prefill['from_date'] ?? '')
                  .toString(),
            );
            final toDt = DateTime.tryParse(
              (prefill['requested_to_date'] ?? prefill['to_date'] ?? '')
                  .toString(),
            );
            skuItems.add(_SkuAssignmentItem(
              skuId: sId,
              skuName: sName,
              isSelected: true,
              wasInitiallyActive: false,
              initialTarget: qtyStr == '0' ? '' : qtyStr,
              fromDate: fromDt,
              toDate: toDt,
            ));
          } else {
            skuItems.add(_SkuAssignmentItem(
              skuId: sId,
              skuName: sName,
              isSelected: false,
            ));
          }
        }

        if (skuItems.isNotEmpty) {
          builtGroups.add(_ProductAssignmentGroup(
            productId: pId,
            productName: pName,
            skus: skuItems,
          ));
        }
      }

      final old = _stagedAssignments.remove(oIdStr);
      old?.dispose();
      final assignedData = _OutletAssignedData(
        outlet: matchedOutlet,
        productGroups: builtGroups,
      );
      if (assignedData.hasSubmittableItems) {
        _stagedAssignments[oIdStr] = assignedData;
      } else {
        assignedData.dispose();
      }
    }

    // Move prefilled outlets to the top so they are immediately visible.
    final stagedIds = _stagedAssignments.keys.toSet();
    if (stagedIds.isNotEmpty) {
      final stagedOutlets =
          _outlets.where((o) => stagedIds.contains(o.id)).toList();
      final otherOutlets =
          _outlets.where((o) => !stagedIds.contains(o.id)).toList();
      _outlets = [...stagedOutlets, ...otherOutlets];
    }
  }

  Future<void> _fetchRouteOutlets() async {
    try {
      final Map<String, Outlet> mergedById = {};

      // In manager edit mode, also pull outlets belonging to the FSE and manager scope.
      if (widget.managerEditRequestId != null) {
        if (widget.targetFseUserId != null) {
          final now = DateTime.now();
          final fseRes = await ApiServices.getTeamMemberOutlets(
            userId: widget.targetFseUserId!,
            month: now.month,
            year: now.year,
          );
          if (fseRes != null && fseRes['data'] is List) {
            for (final item in (fseRes['data'] as List)) {
              if (item is Map) {
                final o = Outlet.fromJson(Map<String, dynamic>.from(item));
                if (o.id.isNotEmpty) mergedById[o.id] = o;
              }
            }
          }
        }

        final histRes = await ApiServices.getFocusedOutletsHistory(
          scope: "all",
          limit: 200,
          includeAssignments: false,
        );
        final histData = histRes != null && histRes['data'] is Map
            ? histRes['data'] as Map
            : null;
        final histOutlets = histData?['outlets'] as List<dynamic>? ?? [];
        for (final item in histOutlets) {
          if (item is Map) {
            final o = Outlet.fromJson(Map<String, dynamic>.from(item));
            if (o.id.isNotEmpty) mergedById.putIfAbsent(o.id, () => o);
          }
        }
      }

      Map<String, dynamic>? res;
      if (widget.initialRouteId != null || widget.managerEditRequestId == null) {
        res = await ApiServices.getUserOutlets(routeId: widget.initialRouteId);
        if (res != null && res['data'] is List) {
          for (final item in (res['data'] as List)) {
            if (item is Map) {
              final o = Outlet.fromJson(Map<String, dynamic>.from(item));
              if (o.id.isNotEmpty) mergedById.putIfAbsent(o.id, () => o);
            }
          }
        }
      }

      if (mergedById.isNotEmpty) {
        _outlets = mergedById.values.toList();
      } else {
        // Fallback to already-loaded outlets in OutletProvider if any
        if (mounted) {
          final existing = context.read<OutletProvider>().outlets;
          if (existing.isNotEmpty) {
            _outlets = List<Outlet>.from(existing);
          } else {
            _errorMessage = res?['message']?.toString() ?? "Failed to fetch outlets.";
          }
        }
      }
    } catch (e) {
      _errorMessage = "Error loading outlets: $e";
    }
  }

  List<Outlet> get _filteredOutlets {
    if (_searchQuery.trim().isEmpty) return _outlets;
    final q = _searchQuery.trim().toLowerCase();
    return _outlets.where((o) {
      return o.name.toLowerCase().contains(q) ||
          o.id.toLowerCase().contains(q) ||
          o.phone.toLowerCase().contains(q) ||
          o.owner.toLowerCase().contains(q);
    }).toList();
  }

  List<_OutletAssignedData> get _submittableAssignments =>
      _stagedAssignments.values.where((a) => a.hasSubmittableItems).toList();

  Future<void> _openAssignProductsForOutlet(Outlet outlet) async {
    await _openAssignProductsForOutlets([outlet]);
  }

  Future<void> _openAssignProductsForOutlets(List<Outlet> outlets) async {
    if (outlets.isEmpty) return;
    final Map<String, _OutletAssignedData> existingMap = {};
    for (final o in outlets) {
      final staged = _stagedAssignments[o.id];
      if (staged != null) {
        existingMap[o.id] = staged;
      }
    }

    final result = await Navigator.push<_AssignScreenResult>(
      context,
      MaterialPageRoute(
        builder: (_) => _AssignProductsScreen(
          outlets: outlets,
          existingAssignmentsByOutlet: existingMap,
          isManagerEdit: widget.managerEditRequestId != null,
        ),
      ),
    );

    if (result == null || !mounted) return;

    setState(() {
      for (final outlet in outlets) {
        final groups = result.groupsByOutletId[outlet.id];
        if (groups == null) continue;
        final old = _stagedAssignments.remove(outlet.id);
        final candidate = _OutletAssignedData(outlet: outlet, productGroups: groups);
        if (candidate.hasSubmittableItems) {
          _stagedAssignments[outlet.id] = candidate;
        } else {
          candidate.dispose();
        }
        old?.dispose();
      }
      if (outlets.length > 1) {
        _selectedOutletIds.clear();
      }
    });

    if (result.openPreviewImmediately && _submittableAssignments.isNotEmpty) {
      await _openPreviewScreen();
    }
  }

  Future<void> _openPreviewScreen() async {
    final items = _submittableAssignments;
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please assign at least one product/SKU to an outlet.")),
      );
      return;
    }

    final submitted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _FocusedBrandsPreviewScreen(
          routeId: widget.initialRouteId,
          routeName: widget.initialRouteName ?? '',
          assignments: items,
          isResubmit: widget.managerEditRequestId == null &&
              (widget.resubmitRequestId != null ||
                  (widget.initialRequestItems?.isNotEmpty ?? false)),
          resubmitRequestId: widget.resubmitRequestId,
          managerEditRequestId: widget.managerEditRequestId,
          managerEditRequestStatus: widget.managerEditRequestStatus,
          editorName: widget.editorName,
          editorRole: widget.editorRole,
          originalRequestItems: widget.initialRequestItems,
          onEditOutlet: (outlet) async {
            Navigator.pop(context, false);
            await _openAssignProductsForOutlet(outlet);
          },
        ),
      ),
    );

    if (submitted == true && mounted) {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredOutlets;
    final stagedList = _submittableAssignments;
    final routeDisplay = (widget.initialRouteName?.isNotEmpty == true)
        ? "${widget.initialRouteName!.toUpperCase()}${widget.initialRouteId != null ? ' (${widget.initialRouteId})' : ''}"
        : (widget.initialRouteId != null ? "ROUTE ${widget.initialRouteId}" : "ALL OUTLETS");

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(
          widget.managerEditRequestId != null
              ? "EDIT REQUEST ${widget.managerEditRequestId}"
              : (widget.resubmitRequestId != null
                  ? "RESUBMIT FOCUSED BRANDS"
                  : "ASSIGN FOCUSED BRANDS"),
          style: const TextStyle(
            color: AppColors.white,
            fontSize: 17,
            fontWeight: FontWeight.w500,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.primary, AppColors.button],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        iconTheme: const IconThemeData(color: AppColors.white),
        actions: [
          if (widget.resubmitRequestId == null && widget.managerEditRequestId == null)
            IconButton(
              tooltip: context.read<AppStateProvider>().isManager
                  ? "Focused Brand Requests"
                  : "My Focused Requests",
              icon: const Icon(Icons.history_toggle_off),
              onPressed: () {
                final isManager = context.read<AppStateProvider>().isManager;
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => isManager
                        ? const FocusedBrandRequestsScreen()
                        : const MyFocusedRequestsScreen(),
                  ),
                );
              },
            ),
          IconButton(
            tooltip: "Refresh Outlets",
            icon: const Icon(Icons.refresh),
            onPressed: _loadInitialData,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: true,
        child: Column(
          children: [
            if (widget.managerEditRequestId != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF2FF),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.indigo.shade200),
                ),
                child: Text(
                  "Editing FSE Request (${widget.targetFseName ?? 'FSE'}) • You can add/remove outlets & edit products/targets/dates",
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF303865),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            if (widget.resubmitRequestId != null &&
                widget.rejectionRemarks != null &&
                widget.rejectionRemarks!.trim().isNotEmpty)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Text(
                  "Resubmitting Request ${widget.resubmitRequestId} • Rejection Remarks: ${widget.rejectionRemarks}",
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.red.shade900,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            // Route banner (directly showing selected route from previous screen)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              child: Row(
                children: [
                  const Text(
                    "ROUTE: ",
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      routeDisplay,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: Colors.black87,
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.inputFill,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: Text(
                      "${_outlets.length} Outlets",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Search box
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: TextField(
                controller: _searchController,
                onChanged: (val) => setState(() => _searchQuery = val),
                decoration: InputDecoration(
                  hintText: "Search outlet name, ID or mobile...",
                  hintStyle: const TextStyle(fontSize: 13),
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  isDense: true,
                  filled: true,
                  fillColor: AppColors.inputFill,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                ),
              ),
            ),

            // Table Column Header (matching reference table)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.grey.shade200,
                border: Border(
                  top: BorderSide(color: Colors.grey.shade300),
                  bottom: BorderSide(color: Colors.grey.shade300),
                ),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: Checkbox(
                      value: filtered.isNotEmpty &&
                          filtered.every((o) => _selectedOutletIds.contains(o.id)),
                      activeColor: const Color(0xFF1D4ED8),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onChanged: filtered.isEmpty
                          ? null
                          : (val) {
                              setState(() {
                                if (val == true) {
                                  _selectedOutletIds.addAll(filtered.map((o) => o.id));
                                } else {
                                  _selectedOutletIds
                                      .removeAll(filtered.map((o) => o.id));
                                }
                              });
                            },
                    ),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 30,
                    child: Text(
                      "S.NO",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey.shade800,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      "OUTLET & MOBILE",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey.shade800,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 88,
                    child: Text(
                      "ACTION",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey.shade800,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Outlets Table / List
            Expanded(
              child: _isLoadingOutlets
                  ? const Center(child: LogoProgressIndicator())
                  : _errorMessage != null && _outlets.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _errorMessage!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Colors.grey.shade700),
                                ),
                                const SizedBox(height: 12),
                                ElevatedButton(
                                  onPressed: _loadInitialData,
                                  child: const Text("RETRY"),
                                ),
                              ],
                            ),
                          ),
                        )
                      : filtered.isEmpty
                          ? const Center(child: Text("No outlets found"))
                          : ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) => Divider(
                                height: 1,
                                color: Colors.grey.shade200,
                              ),
                              itemBuilder: (context, index) {
                                final outlet = filtered[index];
                                final staged = _stagedAssignments[outlet.id];
                                final hasStaged = staged != null && staged.hasSubmittableItems;
                                final isChecked = _selectedOutletIds.contains(outlet.id);

                                return InkWell(
                                  onTap: () {
                                    setState(() {
                                      if (isChecked) {
                                        _selectedOutletIds.remove(outlet.id);
                                      } else {
                                        _selectedOutletIds.add(outlet.id);
                                      }
                                    });
                                  },
                                  child: Container(
                                    color: isChecked
                                        ? const Color(0xFFEEF2FF)
                                        : (hasStaged ? const Color(0xFFF0FDF4) : Colors.white),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 10),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.center,
                                      children: [
                                        SizedBox(
                                          width: 24,
                                          height: 24,
                                          child: Checkbox(
                                            value: isChecked,
                                            activeColor: const Color(0xFF1D4ED8),
                                            materialTapTargetSize:
                                                MaterialTapTargetSize.shrinkWrap,
                                            onChanged: (val) {
                                              setState(() {
                                                if (val == true) {
                                                  _selectedOutletIds.add(outlet.id);
                                                } else {
                                                  _selectedOutletIds.remove(outlet.id);
                                                }
                                              });
                                            },
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        SizedBox(
                                          width: 30,
                                          child: Text(
                                            "${index + 1}",
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.grey.shade700,
                                            ),
                                          ),
                                        ),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    outlet.name.toUpperCase(),
                                                    style: const TextStyle(
                                                      fontSize: 13.5,
                                                      fontWeight: FontWeight.bold,
                                                      color: Colors.black87,
                                                    ),
                                                  ),
                                                ),
                                                if (outlet.isFocused) ...[
                                                  const SizedBox(width: 6),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(
                                                        horizontal: 5, vertical: 1.5),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFF1B5E20),
                                                      borderRadius: BorderRadius.circular(4),
                                                    ),
                                                    child: const Text(
                                                      "FOCUS",
                                                      style: TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 9,
                                                        fontWeight: FontWeight.bold,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              "ID: ${outlet.id}${outlet.phone.isNotEmpty ? ' • ${outlet.phone}' : ''}",
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: Colors.grey.shade700,
                                              ),
                                            ),
                                            if (hasStaged) ...[
                                              const SizedBox(height: 4),
                                              Container(
                                                padding: const EdgeInsets.symmetric(
                                                    horizontal: 7, vertical: 2.5),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFFDCFCE7),
                                                  borderRadius: BorderRadius.circular(4),
                                                  border: Border.all(color: Colors.green.shade400),
                                                ),
                                                child: Text(
                                                  "${staged.activeProductsCount} Product(s) • ${staged.activeSkusCount} SKU(s) • Target: ${staged.totalTargetQty}",
                                                  style: const TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.bold,
                                                    color: Color(0xFF15803D),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      if (hasStaged && widget.managerEditRequestId != null) ...[
                                        InkWell(
                                          onTap: () {
                                            setState(() {
                                              final removed =
                                                  _stagedAssignments.remove(outlet.id);
                                              removed?.dispose();
                                            });
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.all(4),
                                            child: Icon(
                                              Icons.delete_outline,
                                              size: 20,
                                              color: Colors.red.shade700,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                      ],
                                      SizedBox(
                                        width: 82,
                                        height: 34,
                                        child: ElevatedButton(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: hasStaged
                                                ? const Color(0xFF15803D)
                                                : const Color(0xFF3949AB),
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(horizontal: 8),
                                            elevation: 0,
                                            shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                          ),
                                          onPressed: () => _openAssignProductsForOutlet(outlet),
                                          child: Text(
                                            hasStaged ? "EDIT" : "ASSIGN",
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.bold,
                                            ),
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

            // Footer count + Multi-outlet Assign + Preview & Submit buttons
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                border: Border(top: BorderSide(color: Colors.grey.shade300)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        filtered.isEmpty
                            ? "Showing 0 entries"
                            : "Showing 1 to ${filtered.length} of ${_outlets.length} entries",
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                      ),
                      if (_selectedOutletIds.isNotEmpty)
                        Text(
                          "${_selectedOutletIds.length} Selected",
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1D4ED8),
                          ),
                        )
                      else if (stagedList.isNotEmpty)
                        Text(
                          "${stagedList.length} Outlet${stagedList.length == 1 ? '' : 's'} Ready",
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF15803D),
                          ),
                        ),
                    ],
                  ),
                  if (_selectedOutletIds.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF3949AB),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: () {
                          final selectedOutlets = _outlets
                              .where((o) => _selectedOutletIds.contains(o.id))
                              .toList();
                          _openAssignProductsForOutlets(selectedOutlets);
                        },
                        icon: const Icon(Icons.playlist_add_check, size: 20),
                        label: Text(
                          "ASSIGN PRODUCTS (${_selectedOutletIds.length} OUTLET${_selectedOutletIds.length == 1 ? '' : 'S'})",
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (stagedList.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.button,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: _openPreviewScreen,
                        icon: const Icon(Icons.preview_outlined, size: 18),
                        label: Text(
                          widget.managerEditRequestId != null
                              ? "PREVIEW & SAVE (${stagedList.length} OUTLET${stagedList.length == 1 ? '' : 'S'})"
                              : "PREVIEW & SUBMIT (${stagedList.length} OUTLET${stagedList.length == 1 ? '' : 'S'})",
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AssignScreenResult {
  final Map<String, List<_ProductAssignmentGroup>> groupsByOutletId;
  final bool openPreviewImmediately;

  const _AssignScreenResult({
    required this.groupsByOutletId,
    required this.openPreviewImmediately,
  });
}

class _AssignProductsScreen extends StatefulWidget {
  final List<Outlet> outlets;
  final Map<String, _OutletAssignedData> existingAssignmentsByOutlet;
  final bool isManagerEdit;

  const _AssignProductsScreen({
    required this.outlets,
    this.existingAssignmentsByOutlet = const {},
    this.isManagerEdit = false,
  });

  @override
  State<_AssignProductsScreen> createState() => _AssignProductsScreenState();
}

class _AssignProductsScreenState extends State<_AssignProductsScreen> {
  final DateFormat _displayDateFormat = DateFormat('dd MMM yyyy');
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = true;
  String _searchQuery = '';
  int _activeOutletIndex = 0;
  final Map<String, List<_ProductAssignmentGroup>> _groupsByOutletId = {};

  bool get _isMultiOutlet => widget.outlets.length > 1;
  Outlet get _activeOutlet => widget.outlets[_activeOutletIndex];
  List<_ProductAssignmentGroup> get _groups =>
      _groupsByOutletId[_activeOutlet.id] ?? [];
  DateTime get _todayDate {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _prepareProducts();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    for (final list in _groupsByOutletId.values) {
      for (final g in list) {
        g.dispose();
      }
    }
    super.dispose();
  }

  int _selectedSkuCountForOutlet(String outletId) {
    final list = _groupsByOutletId[outletId];
    if (list == null) return 0;
    int count = 0;
    for (final g in list) {
      count += g.selectedCount;
    }
    return count;
  }

  Future<Map<String, _SkuAssignmentItem>> _fetchPrefillForOutlet(Outlet outlet) async {
    final existing = widget.existingAssignmentsByOutlet[outlet.id];
    final Map<String, _SkuAssignmentItem> map = {};
    if (existing != null) {
      for (final g in existing.productGroups) {
        for (final s in g.skus) {
          map['${g.productId}_${s.skuId}'] = s.clone();
        }
      }
      return map;
    }

    if (outlet.isFocused) {
      final outletIdInt = int.tryParse(outlet.id);
      if (outletIdInt != null) {
        final res = await ApiServices.getOutletFocusedProducts(outletId: outletIdInt);
        final data = res != null && res['data'] is Map ? res['data'] as Map : null;
        final focusedProducts = data?['focused_products'] as List<dynamic>? ?? [];
        for (final fp in focusedProducts) {
          if (fp is! Map) continue;
          final pId = int.tryParse(fp['product_id']?.toString() ?? '');
          if (pId == null) continue;
          final fSkus = fp['skus'] as List<dynamic>? ?? [];
          for (final fs in fSkus) {
            if (fs is! Map) continue;
            final sId = int.tryParse(fs['sku_id']?.toString() ?? '');
            if (sId == null) continue;
            final rawStatus = fs['status']?.toString().trim().toUpperCase();
            if (rawStatus == 'INACTIVE') continue;
            final fromDt = DateTime.tryParse(fs['from_date']?.toString() ?? '');
            final toDt = DateTime.tryParse(fs['to_date']?.toString() ?? '');
            final targetStr = (fs['target'] ?? '').toString();
            map['${pId}_$sId'] = _SkuAssignmentItem(
              skuId: sId,
              skuName: fs['sku_name']?.toString() ?? '',
              isSelected: true,
              wasInitiallyActive: true,
              initialTarget: targetStr == '0' ? '' : targetStr,
              fromDate: fromDt,
              toDate: toDt,
            );
          }
        }
      }
    }
    return map;
  }

  Future<void> _prepareProducts() async {
    setState(() => _isLoading = true);

    final actProvider = context.read<OutletActivityProvider>();
    if (actProvider.productsWithSkus.isEmpty) {
      await actProvider.fetchProductsWithSkus();
    }

    final prefillResults = await Future.wait(
      widget.outlets.map(_fetchPrefillForOutlet),
    );

    final Map<String, List<_ProductAssignmentGroup>> nextMap = {};

    for (int i = 0; i < widget.outlets.length; i++) {
      final outlet = widget.outlets[i];
      final prefilledBySkuKey = prefillResults[i];
      final List<_ProductAssignmentGroup> builtGroups = [];

      for (final rawProd in actProvider.productsWithSkus) {
        if (rawProd is! Map) continue;
        final pId = int.tryParse(rawProd['product_id']?.toString() ?? '');
        if (pId == null) continue;
        final pName = (rawProd['product_name'] ?? 'Unknown Product').toString();
        final rawSkus = rawProd['skus'] as List<dynamic>? ?? [];
        if (rawSkus.isEmpty) continue;

        final List<_SkuAssignmentItem> skuItems = [];
        for (final rawSku in rawSkus) {
          if (rawSku is! Map) continue;
          final sId = int.tryParse(rawSku['sku_id']?.toString() ?? '');
          if (sId == null) continue;
          final sName =
              (rawSku['sku_displayname'] ?? rawSku['sku_name'] ?? 'Product $sId').toString();

          final existing = prefilledBySkuKey['${pId}_$sId'];
          if (existing != null) {
            skuItems.add(_SkuAssignmentItem(
              skuId: sId,
              skuName: sName,
              isSelected: existing.isSelected,
              wasInitiallyActive: existing.wasInitiallyActive,
              initialTarget: existing.targetController.text,
              fromDate: existing.isSelected
                  ? (widget.isManagerEdit
                      ? (existing.fromDate ?? _todayDate)
                      : _todayDate)
                  : null,
              toDate: existing.toDate,
            ));
          } else {
            skuItems.add(_SkuAssignmentItem(
              skuId: sId,
              skuName: sName,
              isSelected: false,
            ));
          }
        }

        if (skuItems.isNotEmpty) {
          builtGroups.add(_ProductAssignmentGroup(
            productId: pId,
            productName: pName,
            skus: skuItems,
          ));
        }
      }

      for (final temp in prefilledBySkuKey.values) {
        temp.dispose();
      }
      nextMap[outlet.id] = builtGroups;
    }

    if (!mounted) {
      for (final list in nextMap.values) {
        for (final g in list) {
          g.dispose();
        }
      }
      return;
    }

    for (final list in _groupsByOutletId.values) {
      for (final g in list) {
        g.dispose();
      }
    }

    setState(() {
      _groupsByOutletId
        ..clear()
        ..addAll(nextMap);
      _isLoading = false;
    });
  }

  void _copyFromFirstOutlet() {
    if (!_isMultiOutlet || _activeOutletIndex == 0) return;
    final firstGroups = _groupsByOutletId[widget.outlets.first.id];
    final targetGroups = _groupsByOutletId[_activeOutlet.id];
    if (firstGroups == null || targetGroups == null) return;

    final Map<String, _SkuAssignmentItem> sourceSelected = {};
    for (final g in firstGroups) {
      for (final s in g.skus) {
        if (s.isSelected) {
          sourceSelected['${g.productId}_${s.skuId}'] = s;
        }
      }
    }

    setState(() {
      for (final g in targetGroups) {
        for (final s in g.skus) {
          final src = sourceSelected['${g.productId}_${s.skuId}'];
          if (src != null) {
            s.isSelected = true;
            s.fromDate = widget.isManagerEdit ? src.fromDate : _todayDate;
            s.toDate = src.toDate;
            s.targetController.text = src.targetController.text;
          }
        }
      }
    });
  }

  List<_ProductAssignmentGroup> get _filteredGroups {
    if (_searchQuery.trim().isEmpty) return _groups;
    final q = _searchQuery.trim().toLowerCase();
    return _groups.where((g) {
      if (g.productName.toLowerCase().contains(q)) return true;
      return g.skus.any((s) => s.skuName.toLowerCase().contains(q));
    }).toList();
  }

  Future<void> _pickSkuDate({
    required _SkuAssignmentItem sku,
    required bool isFromDate,
  }) async {
    final today = _todayDate;
    final initial = isFromDate
        ? (widget.isManagerEdit ? (sku.fromDate ?? today) : today)
        : ((sku.toDate != null &&
                (widget.isManagerEdit || !sku.toDate!.isBefore(today)))
            ? sku.toDate!
            : today);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: widget.isManagerEdit ? DateTime(2024, 1, 1) : today,
      lastDate: (isFromDate && !widget.isManagerEdit)
          ? today
          : DateTime(2030, 12, 31),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF3949AB),
              onPrimary: Colors.white,
              onSurface: Colors.black87,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && mounted) {
      setState(() {
        if (isFromDate) {
          final nextFrom = widget.isManagerEdit ? picked : today;
          sku.fromDate = nextFrom;
          if (sku.toDate != null && sku.toDate!.isBefore(nextFrom)) {
            sku.toDate = nextFrom;
          }
        } else {
          sku.fromDate ??= today;
          sku.toDate = picked;
        }
      });
    }
  }

  bool _validateOutletAt(int index) {
    final outlet = widget.outlets[index];
    final outletGroups = _groupsByOutletId[outlet.id] ?? [];

    final bool hasChanges = widget.isManagerEdit
        ? outletGroups.any((g) => g.selectedCount > 0)
        : outletGroups.any((g) => g.hasAnyChanges);
    if (!hasChanges) {
      setState(() => _activeOutletIndex = index);
      _showError(
          "${outlet.name}: Please tick at least one product and enter Target Qty.");
      return false;
    }

    for (final g in outletGroups) {
      if (!g.hasAnyChanges) continue;

      for (final s in g.skus) {
        if (!s.isSelected) continue;
        if (s.fromDate == null) {
          setState(() => _activeOutletIndex = index);
          _showError("${outlet.name}: Select From Date for ${s.skuName}.");
          return false;
        }
        if (s.toDate == null) {
          setState(() => _activeOutletIndex = index);
          _showError("${outlet.name}: Select To Date for ${s.skuName}.");
          return false;
        }
        if (s.toDate!.isBefore(s.fromDate!)) {
          setState(() => _activeOutletIndex = index);
          _showError(
              "${outlet.name}: To Date cannot be before From Date for ${s.skuName}.");
          return false;
        }
        final targetQty = int.tryParse(s.targetController.text.trim()) ?? 0;
        if (targetQty <= 0) {
          setState(() => _activeOutletIndex = index);
          _showError("${outlet.name}: Enter Target Qty (> 0) for ${s.skuName}.");
          return false;
        }
      }
    }
    return true;
  }

  void _onSaveAndNextPressed() {
    if (!_validateOutletAt(_activeOutletIndex)) return;

    if (_isMultiOutlet && _activeOutletIndex < widget.outlets.length - 1) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      setState(() => _activeOutletIndex++);
      return;
    }

    _validateAndFinish(openPreviewImmediately: false);
  }

  bool _validateAndFinish({required bool openPreviewImmediately}) {
    final Map<String, List<_ProductAssignmentGroup>> resultMap = {};
    int totalChanges = 0;

    for (int i = 0; i < widget.outlets.length; i++) {
      if (!_validateOutletAt(i)) {
        return false;
      }

      final outlet = widget.outlets[i];
      final outletGroups = _groupsByOutletId[outlet.id] ?? [];
      final List<_ProductAssignmentGroup> changedGroups = [];

      for (final g in outletGroups) {
        if (!g.hasAnyChanges) continue;
        for (final s in g.skus) {
          if (s.isSelected || s.wasInitiallyActive) {
            totalChanges++;
          }
        }
        changedGroups.add(g);
      }

      resultMap[outlet.id] = changedGroups.map((g) => g.clone()).toList();
    }

    if (totalChanges == 0) {
      for (final list in resultMap.values) {
        for (final g in list) {
          g.dispose();
        }
      }
      _showError("Please tick at least one product and enter Target Qty.");
      return false;
    }

    Navigator.pop(
      context,
      _AssignScreenResult(
        groupsByOutletId: resultMap,
        openPreviewImmediately: openPreviewImmediately,
      ),
    );
    return true;
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: Colors.red.shade700,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibleGroups = _filteredGroups;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: const Color(0xFF303865),
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _isMultiOutlet
                  ? "Assign Products (${widget.outlets.length} Outlets)"
                  : "Assign Products - ${_activeOutlet.name.toUpperCase()}",
              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              "${_activeOutlet.name.toUpperCase()} • ID: ${_activeOutlet.id}",
              style: const TextStyle(fontSize: 11.5, color: Colors.white70),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: true,
        child: _isLoading
            ? const Center(child: LogoProgressIndicator())
            : Column(
                children: [
                  if (_isMultiOutlet)
                    Container(
                      width: double.infinity,
                      color: const Color(0xFFEEF2FF),
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  "OUTLETS (${widget.outlets.length}) — TAP TO SET PRODUCTS",
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF303865),
                                  ),
                                ),
                              ),
                              if (_activeOutletIndex > 0 &&
                                  _selectedSkuCountForOutlet(widget.outlets.first.id) > 0)
                                InkWell(
                                  onTap: _copyFromFirstOutlet,
                                  child: const Text(
                                    "Copy from 1st Outlet",
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF1D4ED8),
                                      decoration: TextDecoration.underline,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: List.generate(widget.outlets.length, (i) {
                                final outlet = widget.outlets[i];
                                final isActive = i == _activeOutletIndex;
                                final skuCount = _selectedSkuCountForOutlet(outlet.id);
                                return Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: InkWell(
                                    onTap: () => setState(() => _activeOutletIndex = i),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 7),
                                      decoration: BoxDecoration(
                                        color: isActive
                                            ? const Color(0xFF303865)
                                            : Colors.white,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: isActive
                                              ? const Color(0xFF303865)
                                              : (skuCount > 0
                                                  ? const Color(0xFF15803D)
                                                  : Colors.grey.shade400),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            "${i + 1}. ${outlet.name.toUpperCase()}",
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.bold,
                                              color: isActive
                                                  ? Colors.white
                                                  : Colors.black87,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 5, vertical: 1.5),
                                            decoration: BoxDecoration(
                                              color: isActive
                                                  ? Colors.white24
                                                  : (skuCount > 0
                                                      ? const Color(0xFFDCFCE7)
                                                      : Colors.grey.shade200),
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              "$skuCount Selected",
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: isActive
                                                    ? Colors.white
                                                    : (skuCount > 0
                                                        ? const Color(0xFF15803D)
                                                        : Colors.grey.shade700),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ),
                        ],
                      ),
                    ),
                  // Search Bar
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (val) => setState(() => _searchQuery = val),
                      decoration: InputDecoration(
                        hintText: "Search product",
                        hintStyle: const TextStyle(fontSize: 13),
                        prefixIcon: const Icon(Icons.search, size: 20),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                      ),
                    ),
                  ),

                  // Table Header Strip
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F4F6),
                      border: Border(
                        top: BorderSide(color: Colors.grey.shade300),
                        bottom: BorderSide(color: Colors.grey.shade300),
                      ),
                    ),
                    child: Row(
                      children: [
                        const SizedBox(width: 30),
                        Expanded(
                          child: Text(
                            "PRODUCT",
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        ),
                        Text(
                          "STATUS",
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Products & SKUs List
                  Expanded(
                    child: visibleGroups.isEmpty
                        ? const Center(child: Text("No matching products found"))
                        : ListView.builder(
                            itemCount: visibleGroups.length,
                            itemBuilder: (context, gIndex) {
                              final group = visibleGroups[gIndex];
                              final skusToShow = _searchQuery.trim().isEmpty ||
                                      group.productName
                                          .toLowerCase()
                                          .contains(_searchQuery.trim().toLowerCase())
                                  ? group.skus
                                  : group.skus
                                      .where((s) => s.skuName
                                          .toLowerCase()
                                          .contains(_searchQuery.trim().toLowerCase()))
                                      .toList();

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Product Group Header Row (matches reference image)
                                  Container(
                                    color: const Color(0xFFF8FAFC),
                                    padding:
                                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 24,
                                          height: 24,
                                          child: Checkbox(
                                            value: group.isAllSelected,
                                            activeColor: const Color(0xFF1D4ED8),
                                            onChanged: (val) {
                                              final checked = val ?? false;
                                              setState(() {
                                                final today = _todayDate;
                                                for (final s in group.skus) {
                                                  s.isSelected = checked;
                                                  if (checked && !widget.isManagerEdit) {
                                                    s.fromDate = today;
                                                  }
                                                }
                                              });
                                            },
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            "${group.productName.toUpperCase()} (${group.skus.length})",
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.black87,
                                            ),
                                          ),
                                        ),
                                        if (group.selectedCount > 0)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFDCFCE7),
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              "${group.selectedCount} selected",
                                              style: const TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF15803D),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Divider(height: 1, color: Colors.grey.shade200),

                                  // SKU Rows
                                  ...skusToShow.map((sku) {
                                    final enabled = sku.isSelected;
                                    final status = sku.statusLabel;

                                    return Column(
                                      children: [
                                        Container(
                                          color: enabled ? Colors.white : const Color(0xFFFCFCFD),
                                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              // Top row: checkbox + SKU name + Status
                                              Row(
                                                children: [
                                                  SizedBox(
                                                    width: 24,
                                                    height: 24,
                                                    child: Checkbox(
                                                      value: sku.isSelected,
                                                      activeColor: const Color(0xFF1D4ED8),
                                                      onChanged: (val) {
                                                        setState(() {
                                                          final checked = val ?? false;
                                                          sku.isSelected = checked;
                                                          if (checked && !widget.isManagerEdit) {
                                                            sku.fromDate = _todayDate;
                                                          }
                                                        });
                                                      },
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Text(
                                                      sku.skuName,
                                                      style: TextStyle(
                                                        fontSize: 13,
                                                        fontWeight: enabled
                                                            ? FontWeight.w600
                                                            : FontWeight.normal,
                                                        color: enabled
                                                            ? Colors.black87
                                                            : Colors.black54,
                                                      ),
                                                    ),
                                                  ),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(
                                                        horizontal: 7, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: status == 'ACTIVE'
                                                          ? const Color(0xFFDCFCE7)
                                                          : status == 'INACTIVE'
                                                              ? Colors.orange.shade50
                                                              : Colors.grey.shade100,
                                                      borderRadius: BorderRadius.circular(4),
                                                    ),
                                                    child: Text(
                                                      status,
                                                      style: TextStyle(
                                                        fontSize: 10.5,
                                                        fontWeight: FontWeight.bold,
                                                        color: status == 'ACTIVE'
                                                            ? const Color(0xFF15803D)
                                                            : status == 'INACTIVE'
                                                                ? Colors.orange.shade800
                                                                : Colors.grey.shade600,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 8),

                                              // Second row: FROM DATE | TO DATE | TARGET QTY (matches reference columns)
                                              Row(
                                                children: [
                                                  const SizedBox(width: 32),
                                                  Expanded(
                                                    flex: 3,
                                                    child: InkWell(
                                                      onTap: enabled
                                                          ? () => _pickSkuDate(
                                                              sku: sku, isFromDate: true)
                                                          : null,
                                                      child: Container(
                                                        height: 38,
                                                        padding: const EdgeInsets.symmetric(
                                                            horizontal: 8),
                                                        decoration: BoxDecoration(
                                                          color: enabled
                                                              ? (widget.isManagerEdit
                                                                  ? Colors.white
                                                                  : const Color(0xFFF1F5F9))
                                                              : const Color(0xFFE5E7EB),
                                                          borderRadius: BorderRadius.circular(6),
                                                          border: Border.all(
                                                            color: enabled
                                                                ? (widget.isManagerEdit
                                                                    ? const Color(0xFF3949AB)
                                                                    : const Color(0xFF94A3B8))
                                                                : Colors.grey.shade300,
                                                          ),
                                                        ),
                                                        child: Row(
                                                          children: [
                                                            Expanded(
                                                              child: FittedBox(
                                                                fit: BoxFit.scaleDown,
                                                                alignment: Alignment.centerLeft,
                                                                child: Text(
                                                                  widget.isManagerEdit
                                                                      ? (sku.fromDate != null
                                                                          ? _displayDateFormat
                                                                              .format(sku.fromDate!)
                                                                          : "From Date")
                                                                      : (enabled
                                                                          ? _displayDateFormat.format(
                                                                              sku.fromDate ??
                                                                                  _todayDate)
                                                                          : "From Date"),
                                                                  style: TextStyle(
                                                                    fontSize: 12,
                                                                    fontWeight: enabled &&
                                                                            (!widget.isManagerEdit ||
                                                                                sku.fromDate != null)
                                                                        ? FontWeight.w500
                                                                        : FontWeight.normal,
                                                                    color: enabled &&
                                                                            (!widget.isManagerEdit ||
                                                                                sku.fromDate != null)
                                                                        ? Colors.black87
                                                                        : Colors.grey.shade500,
                                                                  ),
                                                                ),
                                                              ),
                                                            ),
                                                            const SizedBox(width: 4),
                                                            Icon(
                                                              widget.isManagerEdit
                                                                  ? Icons.calendar_today_outlined
                                                                  : Icons.lock_outline,
                                                              size: 13,
                                                              color: enabled
                                                                  ? (widget.isManagerEdit
                                                                      ? Colors.black87
                                                                      : Colors.grey.shade700)
                                                                  : Colors.grey.shade500,
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Expanded(
                                                    flex: 3,
                                                    child: InkWell(
                                                      onTap: enabled
                                                          ? () => _pickSkuDate(
                                                              sku: sku, isFromDate: false)
                                                          : null,
                                                      child: Container(
                                                        height: 38,
                                                        padding: const EdgeInsets.symmetric(
                                                            horizontal: 8),
                                                        decoration: BoxDecoration(
                                                          color: enabled
                                                              ? Colors.white
                                                              : const Color(0xFFE5E7EB),
                                                          borderRadius: BorderRadius.circular(6),
                                                          border: Border.all(
                                                            color: enabled
                                                                ? Colors.grey.shade400
                                                                : Colors.grey.shade300,
                                                          ),
                                                        ),
                                                        child: Row(
                                                          children: [
                                                            Expanded(
                                                              child: FittedBox(
                                                                fit: BoxFit.scaleDown,
                                                                alignment: Alignment.centerLeft,
                                                                child: Text(
                                                                  sku.toDate != null
                                                                      ? _displayDateFormat
                                                                          .format(sku.toDate!)
                                                                      : "To Date",
                                                                  style: TextStyle(
                                                                    fontSize: 12,
                                                                    fontWeight: sku.toDate != null
                                                                        ? FontWeight.w500
                                                                        : FontWeight.normal,
                                                                    color: enabled &&
                                                                            sku.toDate != null
                                                                        ? Colors.black87
                                                                        : Colors.grey.shade500,
                                                                  ),
                                                                ),
                                                              ),
                                                            ),
                                                            const SizedBox(width: 4),
                                                            Icon(
                                                              Icons.calendar_today_outlined,
                                                              size: 13,
                                                              color: enabled
                                                                  ? Colors.black87
                                                                  : Colors.grey.shade500,
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  SizedBox(
                                                    width: 66,
                                                    height: 38,
                                                    child: TextField(
                                                      controller: sku.targetController,
                                                      enabled: enabled,
                                                      keyboardType: TextInputType.number,
                                                      inputFormatters: [
                                                        FilteringTextInputFormatter.digitsOnly
                                                      ],
                                                      textAlign: TextAlign.center,
                                                      style: TextStyle(
                                                        fontSize: 12.5,
                                                        fontWeight: FontWeight.w600,
                                                        color: enabled
                                                            ? Colors.black87
                                                            : Colors.grey.shade500,
                                                      ),
                                                      decoration: InputDecoration(
                                                        hintText: "Qty",
                                                        hintStyle: TextStyle(
                                                          fontSize: 12,
                                                          color: Colors.grey.shade500,
                                                        ),
                                                        filled: true,
                                                        fillColor: enabled
                                                            ? Colors.white
                                                            : const Color(0xFFE5E7EB),
                                                        isDense: true,
                                                        contentPadding: const EdgeInsets.symmetric(
                                                            horizontal: 6, vertical: 9),
                                                        border: OutlineInputBorder(
                                                          borderRadius: BorderRadius.circular(6),
                                                          borderSide: BorderSide(
                                                              color: Colors.grey.shade400),
                                                        ),
                                                        enabledBorder: OutlineInputBorder(
                                                          borderRadius: BorderRadius.circular(6),
                                                          borderSide: BorderSide(
                                                              color: Colors.grey.shade400),
                                                        ),
                                                        disabledBorder: OutlineInputBorder(
                                                          borderRadius: BorderRadius.circular(6),
                                                          borderSide: BorderSide(
                                                              color: Colors.grey.shade300),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                        Divider(height: 1, color: Colors.grey.shade200),
                                      ],
                                    );
                                  }).toList(),
                                ],
                              );
                            },
                          ),
                  ),

                  // Helper note & Cancel / Save / Submit footer (matches reference)
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border(top: BorderSide(color: Colors.grey.shade300)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.isManagerEdit
                              ? "Tick products, choose From/To dates and Target qty. Unticking an item removes it."
                              : "Tick a product and enter its To date and Target qty (From date is frozen to today). Unticking an assigned product makes it inactive.",
                          style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600, height: 1.3),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.black87,
                                  side: BorderSide(color: Colors.grey.shade400),
                                  padding: const EdgeInsets.symmetric(vertical: 11),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                                onPressed: () => Navigator.pop(context),
                                child: const Text(
                                  "Cancel",
                                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF15803D),
                                  side: const BorderSide(color: Color(0xFF15803D)),
                                  padding: const EdgeInsets.symmetric(vertical: 11),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                                onPressed: _onSaveAndNextPressed,
                                child: const Text(
                                  "Save & Next",
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF3949AB),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 11),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                                onPressed: () =>
                                    _validateAndFinish(openPreviewImmediately: true),
                                icon: const Icon(Icons.check_box_outlined, size: 16),
                                label: const Text(
                                  "Submit",
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                                ),
                              ),
                            ),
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

class _FocusedBrandsPreviewScreen extends StatefulWidget {
  final int? routeId;
  final String routeName;
  final List<_OutletAssignedData> assignments;
  final bool isResubmit;
  final int? resubmitRequestId;
  final int? managerEditRequestId;
  final String? managerEditRequestStatus;
  final String? editorName;
  final String? editorRole;
  final List<Map<String, dynamic>>? originalRequestItems;
  final Future<void> Function(Outlet outlet) onEditOutlet;

  const _FocusedBrandsPreviewScreen({
    required this.routeId,
    required this.routeName,
    required this.assignments,
    this.isResubmit = false,
    this.resubmitRequestId,
    this.managerEditRequestId,
    this.managerEditRequestStatus,
    this.editorName,
    this.editorRole,
    this.originalRequestItems,
    required this.onEditOutlet,
  });

  @override
  State<_FocusedBrandsPreviewScreen> createState() => _FocusedBrandsPreviewScreenState();
}

class _FocusedBrandsPreviewScreenState extends State<_FocusedBrandsPreviewScreen> {
  final DateFormat _apiDateFormat = DateFormat('yyyy-MM-dd');
  final DateFormat _displayDateFormat = DateFormat('dd MMM yyyy');
  late final TextEditingController _editRemarksController;
  bool _isSubmitting = false;
  bool _groupByProduct = false;

  @override
  void initState() {
    super.initState();
    final roleLabel = RoleHelper.hierarchyBadge(widget.editorRole);
    _editRemarksController = TextEditingController(
      text: widget.managerEditRequestId != null ? "Updated by $roleLabel" : "",
    );
  }

  @override
  void dispose() {
    _editRemarksController.dispose();
    super.dispose();
  }

  int get _totalOutlets => widget.assignments.length;

  int get _totalSkus {
    int count = 0;
    for (final a in widget.assignments) {
      count += a.activeSkusCount;
    }
    return count;
  }

  int get _totalTargetQty {
    int sum = 0;
    for (final a in widget.assignments) {
      sum += a.totalTargetQty;
    }
    return sum;
  }

  Future<void> _confirmAndSubmit({String managerReviewAction = 'edit'}) async {
    final List<Map<String, dynamic>> flatItems = [];
    final List<String> rowLabels = [];

    for (final assignment in widget.assignments) {
      final outletIdInt = int.tryParse(assignment.outlet.id);
      if (outletIdInt == null) continue;

      for (final group in assignment.productGroups) {
        for (final sku in group.skus) {
          if (!sku.isSelected && !sku.wasInitiallyActive) continue;
          flatItems.add({
            "outlet_id": outletIdInt,
            "product_id": group.productId,
            "sku_id": sku.skuId,
            "target_qty": sku.isSelected
                ? (int.tryParse(sku.targetController.text.trim()) ?? 0)
                : 0,
            "from_date": sku.fromDate != null ? _apiDateFormat.format(sku.fromDate!) : '',
            "to_date": sku.toDate != null ? _apiDateFormat.format(sku.toDate!) : '',
            if (!sku.isSelected) "status": "INACTIVE",
          });
          rowLabels.add("${assignment.outlet.name.toUpperCase()} • ${sku.skuName}");
        }
      }
    }

    if (widget.managerEditRequestId != null) {
      final origByKey = <String, Map<String, dynamic>>{};
      for (final raw in widget.originalRequestItems ?? const []) {
        final key = '${raw['outlet_id']}_${raw['sku_id']}';
        origByKey[key] = raw;
      }

      final List<Map<String, dynamic>> reviewItems = [];
      final List<String> editRowLabels = [];
      for (final assignment in widget.assignments) {
        final outletIdInt = int.tryParse(assignment.outlet.id);
        if (outletIdInt == null) continue;
        for (final group in assignment.productGroups) {
          for (final sku in group.skus) {
            if (!sku.isSelected) continue;
            final qty = int.tryParse(sku.targetController.text.trim()) ?? 0;
            final fromStr =
                sku.fromDate != null ? _apiDateFormat.format(sku.fromDate!) : '';
            final toStr =
                sku.toDate != null ? _apiDateFormat.format(sku.toDate!) : '';
            final key = '${outletIdInt}_${sku.skuId}';
            final orig = origByKey[key];
            final origItemId = int.tryParse(orig?['item_id']?.toString() ?? '');
            reviewItems.add({
              if (origItemId != null) "item_id": origItemId,
              "outlet_id": outletIdInt,
              "product_id": group.productId,
              "sku_id": sku.skuId,
              "target_qty": qty,
              "from_date": fromStr,
              "to_date": toStr,
            });
            editRowLabels.add("${assignment.outlet.name.toUpperCase()} • ${sku.skuName}");
          }
        }
      }

      final remarks = _editRemarksController.text.trim();
      setState(() => _isSubmitting = true);
      LoadingDialog.show(
        context,
        message: managerReviewAction == 'approve'
            ? "Saving changes & approving..."
            : "Updating request...",
      );

      var response = await ApiServices.reviewFocusedRequest(
        requestId: widget.managerEditRequestId!,
        action: managerReviewAction,
        remarks: remarks,
        items: reviewItems,
      );

      // If backend uses 'update' instead of 'edit' for standalone edits, retry once cleanly.
      if (managerReviewAction == 'edit' &&
          response != null &&
          response['status'] != true &&
          response['status_code'] != 200) {
        final errLower = (response['message'] ?? '').toString().toLowerCase();
        if (errLower.contains('action') || errLower.contains('invalid')) {
          final updateRes = await ApiServices.reviewFocusedRequest(
            requestId: widget.managerEditRequestId!,
            action: 'update',
            remarks: remarks,
            items: reviewItems,
          );
          if (updateRes != null &&
              (updateRes['status'] == true || updateRes['status_code'] == 200)) {
            response = updateRes;
          }
        }
      }

      if (!mounted) return;
      LoadingDialog.hide(context);
      setState(() => _isSubmitting = false);

      if (response != null &&
          (response['status'] == true || response['status_code'] == 200)) {
        SuccessDialog.show(
          context,
          message: response['message']?.toString() ??
              "Request ${widget.managerEditRequestId} updated successfully!",
          onDismiss: () {
            if (mounted) {
              Navigator.pop(context, true);
            }
          },
        );
      } else {
        final errMsg = response?['message']?.toString() ?? "Failed to update request.";
        final errLower = errMsg.toLowerCase();
        final needsApproveFlow = managerReviewAction == 'edit' &&
            (errLower.contains('action') ||
                errLower.contains('invalid') ||
                errLower.contains('approve') ||
                errLower.contains('allowed'));

        if (needsApproveFlow) {
          final approveWithEdits = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text(
                "Save & Approve Request?",
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              content: Text(
                "Standalone edit is not enabled for this request status ($errMsg).\n\nWould you like to save your edits and approve Request ${widget.managerEditRequestId} now?",
                style: const TextStyle(fontSize: 13.5),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text("CANCEL"),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.shade700,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text("APPROVE WITH EDITS"),
                ),
              ],
            ),
          );

          if (approveWithEdits == true && mounted) {
            setState(() => _isSubmitting = true);
            LoadingDialog.show(context);
            final approveRes = await ApiServices.reviewFocusedRequest(
              requestId: widget.managerEditRequestId!,
              action: 'approve',
              remarks: remarks,
              items: reviewItems,
            );
            if (!mounted) return;
            LoadingDialog.hide(context);
            setState(() => _isSubmitting = false);
            if (approveRes != null &&
                (approveRes['status'] == true || approveRes['status_code'] == 200)) {
              SuccessDialog.show(
                context,
                message: approveRes['message']?.toString() ??
                    "Request ${widget.managerEditRequestId} approved with edits!",
                onDismiss: () {
                  if (mounted) {
                    Navigator.pop(context, true);
                  }
                },
              );
              return;
            }
            response = approveRes;
          } else {
            return;
          }
        }

        final errorsList = response?['errors'];
        if (errorsList is List && errorsList.isNotEmpty) {
          final details = errorsList
              .map((e) => e is Map ? (e['message'] ?? e.toString()) : e.toString())
              .where((s) => s.toString().trim().isNotEmpty)
              .join("\n• ");
          await showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(
                response?['message']?.toString() ?? "Validation Failed",
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.red),
              ),
              content: SingleChildScrollView(
                child: Text(
                  details.isNotEmpty ? "• $details" : errMsg,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text("OK"),
                ),
              ],
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                response?['message']?.toString() ?? "Failed to update request.",
              ),
              backgroundColor: Colors.red.shade700,
            ),
          );
        }
      }
      return;
    }

    setState(() => _isSubmitting = true);
    LoadingDialog.show(context, message: "Submitting focused brands...");

    final response = await ApiServices.submitFocusedProducts(
      items: flatItems,
      isResubmit: widget.isResubmit,
      resubmitRequestId: widget.resubmitRequestId,
    );

    if (!mounted) return;
    LoadingDialog.hide(context);
    setState(() => _isSubmitting = false);

    if (response != null &&
        (response['status'] == true ||
            response['status_code'] == 200 ||
            response['status_code'] == 201)) {
      final data = response['data'] is Map ? response['data'] as Map : null;
      final reqId = data?['request_id'];
      final directSaved = int.tryParse(data?['direct_saved']?.toString() ?? '0') ?? 0;
      final approver = data?['approver'] is Map ? data!['approver'] as Map : null;
      final approverName = approver?['name']?.toString();

      final msgBuffer = StringBuffer(
        response['message']?.toString() ?? "Focused brands submitted successfully!",
      );
      if (directSaved == 0 && reqId != null) {
        msgBuffer.write("\nRequest ID: $reqId");
        if (approverName != null && approverName.isNotEmpty) {
          msgBuffer.write("\nApprover: $approverName");
        }
      }

      SuccessDialog.show(
        context,
        message: msgBuffer.toString(),
        onDismiss: () {
          if (mounted) {
            Navigator.pop(context, true);
          }
        },
      );
    } else {
      final mainMsg = response?['message']?.toString() ?? "Failed to submit focused brands.";
      final rawErrors = response?['errors'];
      final List<String> detailErrors = [];

      if (rawErrors is List) {
        for (final err in rawErrors) {
          if (err is Map) {
            final rowIdx = int.tryParse(err['row']?.toString() ?? '');
            final msg = (err['message'] ?? err['error'] ?? err.toString()).toString().trim();
            final prefix = (rowIdx != null && rowIdx >= 0 && rowIdx < rowLabels.length)
                ? "${rowLabels[rowIdx]}: "
                : "";
            if (msg.isNotEmpty) {
              detailErrors.add("$prefix$msg");
            }
          } else if (err != null) {
            final s = err.toString().trim();
            if (s.isNotEmpty) detailErrors.add(s);
          }
        }
      } else if (rawErrors is Map) {
        rawErrors.forEach((k, v) {
          detailErrors.add("$k: $v");
        });
      }

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Row(
            children: [
              Icon(Icons.error_outline, color: Colors.red.shade700, size: 24),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  "Submission Error",
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.45,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    mainMsg,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                  ),
                  if (detailErrors.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    ...detailErrors.map(
                      (line) => Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Text(
                          "• $line",
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.red.shade900,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text("OK"),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final routeDisplay = widget.routeName.isNotEmpty
        ? "${widget.routeName.toUpperCase()}${widget.routeId != null ? ' (${widget.routeId})' : ''}"
        : (widget.routeId != null ? "Route ${widget.routeId}" : "Route");

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: const Text(
          "PREVIEW FOCUSED BRANDS",
          style: TextStyle(
            color: AppColors.white,
            fontSize: 17,
            fontWeight: FontWeight.w500,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.primary, AppColors.button],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        iconTheme: const IconThemeData(color: AppColors.white),
      ),
      body: SafeArea(
        top: false,
        bottom: true,
        child: Column(
          children: [
            // Summary Header
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "ROUTE: $routeDisplay",
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _metricBox("OUTLETS", "$_totalOutlets", Colors.black87),
                      Container(width: 1, height: 24, color: Colors.grey.shade300),
                      _metricBox("ACTIVE SKUS", "$_totalSkus", const Color(0xFF15803D)),
                      Container(width: 1, height: 24, color: Colors.grey.shade300),
                      _metricBox("TOTAL TARGET", "$_totalTargetQty", const Color(0xFF3949AB)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _previewTabButton(
                          label: "BY OUTLET (${widget.assignments.length})",
                          isActive: !_groupByProduct,
                          onTap: () => setState(() => _groupByProduct = false),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _previewTabButton(
                          label: "BY PRODUCT",
                          isActive: _groupByProduct,
                          onTap: () => setState(() => _groupByProduct = true),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Assignment Preview Cards (By Outlet OR By Product -> Outlets)
            Expanded(
              child: _groupByProduct
                  ? _buildByProductPreview()
                  : _buildByOutletPreview(),
            ),

            // Bottom Confirm Bar
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Colors.grey.shade300)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.managerEditRequestId != null) ...[
                    TextField(
                      controller: _editRemarksController,
                      decoration: InputDecoration(
                        labelText: "Edit Remarks (shown to FSE)",
                        isDense: true,
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.black87,
                            side: BorderSide(color: Colors.grey.shade400),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8)),
                          ),
                          onPressed:
                              _isSubmitting ? null : () => Navigator.pop(context, false),
                          child: const Text(
                            "BACK",
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (widget.managerEditRequestId != null &&
                          (widget.managerEditRequestStatus ?? '') == 'pending') ...[
                        Expanded(
                          flex: 2,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF3949AB),
                              side: const BorderSide(color: Color(0xFF3949AB)),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8)),
                            ),
                            onPressed: _isSubmitting
                                ? null
                                : () => _confirmAndSubmit(managerReviewAction: 'edit'),
                            child: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                "SAVE EDITS",
                                style: TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 12.5),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF15803D),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8)),
                            ),
                            onPressed: _isSubmitting
                                ? null
                                : () => _confirmAndSubmit(managerReviewAction: 'approve'),
                            icon: const Icon(Icons.check_circle_outline, size: 17),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                "SAVE & APPROVE",
                                style: TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 12.5),
                              ),
                            ),
                          ),
                        ),
                      ] else
                        Expanded(
                          flex: 2,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: widget.managerEditRequestId != null
                                  ? const Color(0xFF3949AB)
                                  : const Color(0xFF15803D),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8)),
                            ),
                            onPressed: _isSubmitting ? null : () => _confirmAndSubmit(),
                            icon: const Icon(Icons.check_circle_outline, size: 18),
                            label: Text(
                              widget.managerEditRequestId != null
                                  ? "SAVE CHANGES"
                                  : "CONFIRM & SUBMIT",
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 13.5),
                            ),
                          ),
                        ),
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

  Widget _previewTabButton({
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isActive ? const Color(0xFF3949AB) : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isActive ? const Color(0xFF3949AB) : Colors.grey.shade300,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.bold,
            color: isActive ? Colors.white : Colors.grey.shade700,
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewRow({
    required String title,
    required String subtitle,
    required bool isInactive,
    required String badgeText,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border(
          left: BorderSide(
            color: isInactive ? Colors.orange.shade600 : const Color(0xFF15803D),
            width: 3,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: isInactive ? Colors.orange.shade800 : Colors.grey.shade700,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: isInactive ? Colors.orange.shade50 : const Color(0xFF15803D),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              badgeText,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: isInactive ? Colors.orange.shade900 : Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildByOutletPreview() {
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: widget.assignments.length,
      itemBuilder: (context, index) {
        final item = widget.assignments[index];
        final activeGroups = item.productGroups
            .where((g) => g.skus.any((s) => s.isSelected || s.wasInitiallyActive))
            .toList();

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(9)),
                  border: Border(bottom: BorderSide(color: Colors.blue.shade100)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.storefront, size: 18, color: Color(0xFF1D4ED8)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.outlet.name.toUpperCase(),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                          Text(
                            "Outlet ID: ${item.outlet.id} • ${activeGroups.length} Product(s) • ${item.activeSkusCount} SKU(s) • Target: ${item.totalTargetQty}",
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF1D4ED8),
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => widget.onEditOutlet(item.outlet),
                      icon: const Icon(Icons.edit, size: 15),
                      label: const Text("Edit", style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: activeGroups.map((group) {
                    final changedSkus = group.skus
                        .where((s) => s.isSelected || s.wasInitiallyActive)
                        .toList();
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.green.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            group.productName.toUpperCase(),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1B5E20),
                            ),
                          ),
                          const SizedBox(height: 6),
                          ...changedSkus.map((sku) {
                            final isInactive = !sku.isSelected && sku.wasInitiallyActive;
                            return _buildPreviewRow(
                              title: sku.skuName,
                              subtitle: isInactive
                                  ? "Status: INACTIVE"
                                  : (sku.fromDate != null && sku.toDate != null
                                      ? "${_displayDateFormat.format(sku.fromDate!)} to ${_displayDateFormat.format(sku.toDate!)}"
                                      : "-"),
                              isInactive: isInactive,
                              badgeText: isInactive
                                  ? "INACTIVE"
                                  : "Qty: ${sku.targetController.text.trim()}",
                            );
                          }),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildByProductPreview() {
    final Map<int, String> productNames = {};
    final Map<int, Map<int, List<Map<String, dynamic>>>> byProductSku = {};

    for (final a in widget.assignments) {
      for (final g in a.productGroups) {
        for (final s in g.skus) {
          if (!s.isSelected && !s.wasInitiallyActive) continue;
          productNames[g.productId] = g.productName;
          final skuMap = byProductSku.putIfAbsent(g.productId, () => {});
          skuMap.putIfAbsent(s.skuId, () => []).add({
            'outlet': a.outlet,
            'sku': s,
          });
        }
      }
    }

    final productIds = byProductSku.keys.toList();
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: productIds.length,
      itemBuilder: (context, index) {
        final pId = productIds[index];
        final pName = productNames[pId] ?? 'Product';
        final skuEntries = byProductSku[pId]!.entries.toList();

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(9)),
                  border: Border(bottom: BorderSide(color: Colors.blue.shade100)),
                ),
                child: Text(
                  "${pName.toUpperCase()} (${skuEntries.length} SKU${skuEntries.length == 1 ? '' : 's'})",
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1D4ED8),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: skuEntries.map((entry) {
                    final rows = entry.value;
                    final skuName = (rows.first['sku'] as _SkuAssignmentItem).skuName;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.green.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "$skuName (${rows.length} Outlet${rows.length == 1 ? '' : 's'})",
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1B5E20),
                            ),
                          ),
                          const SizedBox(height: 6),
                          ...rows.map((r) {
                            final outlet = r['outlet'] as Outlet;
                            final sku = r['sku'] as _SkuAssignmentItem;
                            final isInactive = !sku.isSelected && sku.wasInitiallyActive;
                            final dateText = isInactive
                                ? "Status: INACTIVE"
                                : (sku.fromDate != null && sku.toDate != null
                                    ? "${_displayDateFormat.format(sku.fromDate!)} to ${_displayDateFormat.format(sku.toDate!)}"
                                    : "-");
                            return _buildPreviewRow(
                              title: "${outlet.name.toUpperCase()} (ID: ${outlet.id})",
                              subtitle: dateText,
                              isInactive: isInactive,
                              badgeText: isInactive
                                  ? "INACTIVE"
                                  : "Qty: ${sku.targetController.text.trim()}",
                            );
                          }),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _metricBox(String label, String value, Color color) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: Colors.grey.shade600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }
}
