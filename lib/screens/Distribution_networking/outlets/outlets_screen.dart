import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';

import '../../../constants/app_colors.dart';
import '../../../services/call_service.dart';
import '../../../services/directions_map_screen.dart';
import '../../../services/location_service.dart';
import '../../../permissions/SessionManager.dart';
import 'NewOutletScreen.dart';
import 'PobScreen.dart';
import 'PosBaseScreen.dart';
import 'outlet_provider.dart';
import 'outlet_visit_history_sheet.dart';
import 'focused_brands_dialog.dart';
import 'add_focused_brands_screen.dart';
import '../../../utilities/date_formatter.dart';
import '../../../services/api_services.dart';
import '../../../utilities/common_widgets.dart';
import '../../geo_requests/my_geo_requests_screen.dart';
import '../../geo_requests/direct_coordinate_update_screen.dart';

class OutletsScreen extends StatefulWidget {
  final int routeId;
  final String routeName;

  const OutletsScreen({
    super.key,
    required this.routeId,
    required this.routeName,
  });

  @override
  State<OutletsScreen> createState() => _OutletsScreenState();
}

class _OutletsScreenState extends State<OutletsScreen> {
  int? _checkedInOutletId;
  String? _checkInTimeAndDate;
  double? _userLat;
  double? _userLng;
  String _userRole = 'SO';
  bool _isLoading = true;

  bool get _isManager =>
      _userRole.toUpperCase() == 'RM' ||
      _userRole.toUpperCase() == 'RSM' ||
      _userRole.toUpperCase() == 'AM' ||
      _userRole.toUpperCase() == 'ASM' ||
      _userRole.toUpperCase() == 'ADMIN';

  @override
  void initState() {
    super.initState();
    final cached = LocationService.cachedCoordinates;
    _userLat = double.tryParse(cached[0]);
    _userLng = double.tryParse(cached[1]);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _loadInitialData();
      }
    });
  }

  Future<void> _loadInitialData() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
      });
    }
    await _loadCheckInStatus();
    final role = await SessionManager.getUserRole();
    if (mounted) {
      setState(() {
        _userRole = role;
      });
    }
    if (!mounted) return;
    final provider = Provider.of<OutletProvider>(context, listen: false);
    await Future.wait([
      _loadUserLocation(),
      provider.fetchOutlets(widget.routeId),
    ]);
    if (mounted) {
      await _loadCheckInStatus();
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _loadUserLocation() async {
    try {
      final coords = await LocationService.getCoordinates();
      if (mounted && coords.length >= 2) {
        setState(() {
          _userLat = double.tryParse(coords[0]);
          _userLng = double.tryParse(coords[1]);
        });
      }
    } catch (e) {
      debugPrint("Error loading user location for outlets: $e");
    }
  }

  double? _getDistanceToOutlet(Outlet outlet) {
    if (outlet.distanceKm != null) {
      return outlet.distanceKm! * 1000;
    }
    if (_userLat == null || _userLng == null) return null;
    if (outlet.latitude == 0.0 && outlet.longitude == 0.0) return null;
    return Geolocator.distanceBetween(_userLat!, _userLng!, outlet.latitude, outlet.longitude);
  }

  Future<void> _raiseGeoRequestForOutlet(Outlet outlet) async {
    if (_userLat == null || _userLng == null) {
      LoadingDialog.show(context, message: "Fetching GPS location...");
      await _loadUserLocation();
      if (mounted) LoadingDialog.hide(context);
    }

    if (_userLat == null || _userLng == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Unable to fetch current GPS coordinates. Please enable GPS and try again.")),
        );
      }
      return;
    }

    if (!mounted) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.edit_location_alt, color: Colors.orange.shade800),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                "Raise Geo Request",
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Submit a request to update ${outlet.name.toUpperCase()}'s coordinates to your current GPS position?",
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("CURRENT GPS POSITION:", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey)),
                  const SizedBox(height: 2),
                  Text("$_userLat, $_userLng", style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black87)),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("CANCEL"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange.shade800,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("SUBMIT REQUEST"),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    LoadingDialog.show(context, message: "Submitting geo request...");
    final outletIdInt = int.tryParse(outlet.id) ?? 0;
    final res = await ApiServices.raiseOutletGeoRequest(
      outletId: outletIdInt,
      latitude: _userLat!,
      longitude: _userLng!,
    );
    if (mounted) LoadingDialog.hide(context);

    if (!mounted) return;

    if (res != null && (res["status"] == "success" || res["status_code"] == 200 || res["status_code"] == 201)) {
      context.read<OutletProvider>().markGeoRequestPending(outletIdInt, requestData: res);
      final reqId = res["request_id"] ?? "";
      final msg = res["message"] ?? "Geo update request raised successfully";
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(Icons.check_circle, color: Colors.green.shade700),
              const SizedBox(width: 8),
              const Text("Request Submitted"),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(msg, style: const TextStyle(fontSize: 13)),
              if (reqId.toString().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text("Request ID: #$reqId", style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black87)),
              ],
              const SizedBox(height: 8),
              Text(
                "Your Area/Regional Manager will review and approve this request.",
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text("CLOSE"),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => MyGeoRequestsScreen(outletId: outletIdInt)),
                );
              },
              child: const Text("VIEW MY REQUESTS"),
            ),
          ],
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res?["message"]?.toString() ?? "Failed to raise geo request")),
      );
    }
  }

  void _showBlockedOutletDialog(Outlet outlet, double? distance) {
    final outletIdInt = int.tryParse(outlet.id) ?? 0;
    final outletProvider = context.read<OutletProvider>();
    final isGeoPending = outletProvider.hasPendingGeoRequest(outletIdInt);
    final pendingReq = outletProvider.getPendingGeoRequest(outletIdInt);

    showDialog(
      context: context,
      builder: (ctx) {
        final distStr = distance != null ? (distance < 1000 ? "${distance.toStringAsFixed(0)} m" : "${(distance / 1000).toStringAsFixed(1)} km") : "out of range";
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(Icons.lock, color: Colors.red.shade700),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  "Outlet Restricted",
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "You are currently $distStr away from ${outlet.name.toUpperCase()}. Physical check-in requires being within 250 meters.",
                style: const TextStyle(fontSize: 13, height: 1.4, color: Colors.black87),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blue.shade200),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline, color: Colors.blue, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _isManager
                            ? "As a Manager, you can directly update this outlet's GPS pin to your current position."
                            : (isGeoPending
                                ? "To place an order remotely without check-in, choose Tele POB."
                                : "To place an order remotely without check-in, choose Tele POB, or raise a Geo Request to update coordinates."),
                        style: const TextStyle(fontSize: 12, color: Colors.black87),
                      ),
                    ),
                  ],
                ),
              ),
              if (!_isManager && isGeoPending) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.orange.shade300),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.hourglass_top, color: Colors.orange.shade800, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          "A Geo Request${pendingReq?['request_id'] != null ? ' (#${pendingReq!['request_id']})' : ''} is currently PENDING review by your manager. Another request cannot be submitted until reviewed.",
                          style: TextStyle(fontSize: 12, color: Colors.orange.shade900, height: 1.3),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton.icon(
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text("RETRY GPS", style: TextStyle(fontWeight: FontWeight.bold)),
              onPressed: () async {
                Navigator.pop(ctx);
                LoadingDialog.show(context, message: "Checking location...");
                await _loadUserLocation();
                if (!mounted) return;
                LoadingDialog.hide(context);

                final newDist = _getDistanceToOutlet(outlet);
                if (newDist != null && newDist <= 250) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text("Location verified! Outlet unblocked.")),
                  );
                  Future<void> openOutlet() async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PosBaseScreen(outlet: outlet),
                      ),
                    );
                    _loadCheckInStatus();
                  }

                  if (outlet.isFocused) {
                    FocusedBrandsDialog.show(
                      context,
                      outletId: int.tryParse(outlet.id),
                      outletName: outlet.name,
                      showContinueButton: true,
                      onProceed: openOutlet,
                    );
                  } else {
                    await openOutlet();
                  }
                } else {
                  final distMsg = newDist != null
                      ? (newDist < 1000 ? "${newDist.toStringAsFixed(0)} m" : "${(newDist / 1000).toStringAsFixed(1)} km")
                      : "Unknown";
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text("Still out of range ($distMsg). You must be within 250 meters.")),
                  );
                }
              },
            ),
            if (_isManager)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.teal.shade800,
                  side: BorderSide(color: Colors.teal.shade600),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                icon: const Icon(Icons.edit_location_alt, size: 16),
                label: const Text("DIRECT UPDATE", style: TextStyle(fontWeight: FontWeight.bold)),
                onPressed: () async {
                  Navigator.pop(ctx);
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DirectCoordinateUpdateScreen(
                        initialOutletId: outletIdInt,
                        initialOutletName: outlet.name,
                        initialLat: _userLat,
                        initialLng: _userLng,
                      ),
                    ),
                  );
                  _loadInitialData();
                },
              )
            else if (isGeoPending)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.orange.shade900,
                  side: BorderSide(color: Colors.orange.shade400),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                icon: const Icon(Icons.hourglass_top, size: 16),
                label: const Text("GEO REQ PENDING", style: TextStyle(fontWeight: FontWeight.bold)),
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => MyGeoRequestsScreen(outletId: outletIdInt, initialStatus: "pending"),
                    ),
                  );
                },
              )
            else
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.orange.shade800,
                  side: BorderSide(color: Colors.orange.shade400),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                icon: const Icon(Icons.edit_location_alt, size: 16),
                label: const Text("RAISE GEO REQ", style: TextStyle(fontWeight: FontWeight.bold)),
                onPressed: () {
                  Navigator.pop(ctx);
                  _raiseGeoRequestForOutlet(outlet);
                },
              ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue.shade700,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              icon: const Icon(Icons.phone_in_talk, size: 16),
              label: const Text("TELE POB", style: TextStyle(fontWeight: FontWeight.bold)),
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PobScreen(
                      outletId: int.tryParse(outlet.id) ?? 0,
                      outletName: outlet.name,
                      outletLat: outlet.latitude,
                      outletLng: outlet.longitude,
                      isTelePob: true,
                    ),
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _loadCheckInStatus() async {
    await context.read<OutletProvider>().loadCheckInFromSession();
    final id = await SessionManager.getOutletCheckInOutletId();
    final checkInTime = await SessionManager.getOutletCheckInTime();
    if (mounted) {
      setState(() {
        _checkedInOutletId = id;
        _checkInTimeAndDate = checkInTime?.toIso8601String();
      });
    }
  }

  Widget outletCard(Outlet outlet) {
    final provider = Provider.of<OutletProvider>(context);
    final activeId = provider.checkedInOutletId ?? _checkedInOutletId;
    final oIdInt = int.tryParse(outlet.id);
    final isCheckedIn = activeId != null && activeId == oIdInt;

    String? activeTime = provider.checkedInTime != null
        ? provider.checkedInTime!.toIso8601String()
        : _checkInTimeAndDate;

    if ((activeTime == null || activeTime.isEmpty) && isCheckedIn) {
      final vActive = outlet.visitHistory.where((v) {
        final cTime = v.checkoutTime;
        return cTime == null ||
            cTime.isEmpty ||
            cTime == 'N/A' ||
            cTime == 'null' ||
            cTime == '-';
      }).firstOrNull;
      if (vActive != null && vActive.checkinTime.isNotEmpty) {
        activeTime = vActive.checkinTime;
      }
    }

    final distance = _getDistanceToOutlet(outlet);
    final isBlocked = !isCheckedIn && distance != null && distance > 250;

    final cardContent = Container(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        outlet.name.toUpperCase(),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                          color: Colors.black,
                        ),
                      ),
                    ),
                    if (outlet.isFocused) ...[
                      const SizedBox(width: 6),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          FocusedBrandsDialog.show(
                            context,
                            outletId: int.tryParse(outlet.id),
                            outletName: outlet.name,
                            showContinueButton: !isCheckedIn,
                            onProceed: !isCheckedIn
                                ? () async {
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => PosBaseScreen(outlet: outlet),
                                      ),
                                    );
                                    await _loadCheckInStatus();
                                    if (mounted) {
                                      setState(() {});
                                      context.read<OutletProvider>().fetchOutlets(widget.routeId);
                                    }
                                  }
                                : null,
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1B5E20),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.stars, color: Colors.amber, size: 12),
                              SizedBox(width: 3),
                              Text(
                                "FOCUS",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (isCheckedIn)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.green.shade600,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle_outline, color: Colors.white, size: 12),
                      SizedBox(width: 4),
                      Text(
                        "CHECKED IN",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                )
              else if (distance != null)
                Text(
                  distance < 1000 ? "${distance.toStringAsFixed(0)} m" : "${(distance / 1000).toStringAsFixed(1)} km",
                  style: TextStyle(
                    color: distance > 250 ? Colors.red.shade700 : Colors.green.shade700,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
            ],
          ),

          Text("OUTLET ID: ${outlet.id}", style: const TextStyle(fontSize: 15)),
          if (isCheckedIn && activeTime != null && activeTime.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              "CHECKED-IN: ${DateFormatter.formatDateTime(activeTime)}",
              style: TextStyle(
                color: Colors.green.shade700,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ] else if (distance != null) ...[
            const SizedBox(height: 4),
            Text(
              "DISTANCE: ${distance < 1000 ? '${distance.toStringAsFixed(0)} m' : '${(distance / 1000).toStringAsFixed(1)} km'} ${distance > 250 ? '(> 250m limit)' : '(Within range)'}",
              style: TextStyle(
                color: distance > 250 ? Colors.red.shade700 : Colors.green.shade700,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],

          const Divider(),

          Row(
            children: [
              const Icon(Icons.person, size: 20),
              const SizedBox(width: 8),
              Text(outlet.owner.toUpperCase(), style: const TextStyle(fontSize: 18)),
            ],
          ),

          const SizedBox(height: 6),

          Row(
            children: [
              const Icon(Icons.phone, size: 20),
              const SizedBox(width: 8),
              Text(outlet.phone, style: const TextStyle(fontSize: 18)),
            ],
          ),

          const SizedBox(height: 10),

          Align(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (outlet.type.isNotEmpty)
                  Text(
                    outlet.type.toUpperCase(),
                    style: TextStyle(
                      fontSize: 15,
                      color: Colors.teal.shade700,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                if (outlet.type.isNotEmpty) const SizedBox(width: 5),

                ShaderMask(
                  shaderCallback: (bounds) => const LinearGradient(
                    colors: [
                      Colors.orange,
                      Colors.teal,
                    ],
                  ).createShader(bounds),
                  child: const Icon(
                    Icons.storefront,
                    size: 18,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 35,
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.green),
                    borderRadius: BorderRadius.circular(6),
                    color: AppColors.green.withValues(alpha: 0.05),
                  ),
                  child: TextButton(
                    onPressed: () {
                      CallService.makeCall(outlet.phone);
                    },
                    child: const Text(
                      "CALL",
                      style: TextStyle(
                        color: AppColors.green,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  height: 35,
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.green),
                    borderRadius: BorderRadius.circular(6),
                    color: AppColors.green.withValues(alpha: 0.05),
                  ),
                  child: TextButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => DirectionsMapScreen(
                            outletLat: outlet.latitude,
                            outletLng: outlet.longitude,
                            outletName: outlet.name.toUpperCase(),
                          ),
                        ),
                      );
                    },
                    child: const Text(
                      "DIRECTIONS",
                      style: TextStyle(
                        color: AppColors.green,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  height: 35,
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.green),
                    borderRadius: BorderRadius.circular(6),
                    color: AppColors.green.withValues(alpha: 0.05),
                  ),
                  child: TextButton(
                    onPressed: () {
                      final oId = int.tryParse(outlet.id) ?? 0;
                      if (oId > 0) {
                        OutletVisitHistorySheet.show(
                          context,
                          outletId: oId,
                          outletName: outlet.name,
                          initialVisits: outlet.visitHistory,
                        );
                      }
                    },
                    child: const Text(
                      "VISIT HISTORY",
                      style: TextStyle(
                        color: AppColors.green,
                        fontWeight: FontWeight.w600,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),

        ],
      ),
    );

    return InkWell(
      onTap: () async {
        if (isBlocked) {
          _showBlockedOutletDialog(outlet, distance);
          return;
        }

        Future<void> openOutletScreen() async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PosBaseScreen(outlet: outlet),
            ),
          );
          await _loadCheckInStatus();
          if (mounted) {
            setState(() {});
            context.read<OutletProvider>().fetchOutlets(widget.routeId);
          }
        }

        if (!isCheckedIn && outlet.isFocused) {
          FocusedBrandsDialog.show(
            context,
            outletId: int.tryParse(outlet.id),
            outletName: outlet.name,
            showContinueButton: true,
            onProceed: openOutletScreen,
          );
          return;
        }

        await openOutletScreen();
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(10),
          border: isBlocked ? Border.all(color: Colors.red.shade300, width: 1.5) : null,
          boxShadow: const [
            BoxShadow(color: Colors.black12, blurRadius: 4),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: isBlocked
              ? Stack(
                  children: [
                    cardContent,
                    Positioned.fill(
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.red.shade700,
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.25),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.lock, color: Colors.white, size: 18),
                              SizedBox(width: 8),
                              Text(
                                "BLOCKED (TAP FOR OPTIONS)",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : cardContent,
        ),
      ),
    );
  }

  Widget _buildEmptyOrErrorState(OutletProvider provider) {
    final hasError = provider.outletsErrorMessage != null && provider.outletsErrorMessage!.isNotEmpty;
    final isSearching = provider.searchQuery.isNotEmpty;

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: hasError
                          ? Colors.red.shade50
                          : (isSearching ? Colors.amber.shade50 : AppColors.primary.withValues(alpha: 0.08)),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      hasError
                          ? Icons.error_outline
                          : (isSearching ? Icons.search_off : Icons.storefront_outlined),
                      size: 38,
                      color: hasError
                          ? Colors.red.shade700
                          : (isSearching ? Colors.amber.shade800 : AppColors.primary),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    hasError
                        ? "Failed to Load Outlets"
                        : (isSearching ? "No Matching Outlets" : "No Outlets Found"),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    hasError
                        ? provider.outletsErrorMessage!
                        : (isSearching
                            ? "No outlets matched '${provider.searchQuery}'. Try adjusting your search query."
                            : "No outlets found registered for this route."),
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade600,
                      height: 1.4,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      elevation: 2,
                    ),
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text(
                      "REFRESH DATA",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        letterSpacing: 0.5,
                      ),
                    ),
                    onPressed: () async {
                      if (mounted) {
                        setState(() {
                          _isLoading = true;
                        });
                      }
                      await _loadUserLocation();
                      await provider.fetchOutlets(widget.routeId);
                      if (mounted) {
                        await _loadCheckInStatus();
                        setState(() {
                          _isLoading = false;
                        });
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OutletProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "OUTLETS",
          style: TextStyle(
            color: AppColors.white,
            fontSize: 18,
            fontWeight: FontWeight.w500,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppColors.primary,
                AppColors.button,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        iconTheme: const IconThemeData(
          color: AppColors.white,
        ),
        actions: [
          IconButton(
            tooltip: "Refresh Outlets",
            icon: const Icon(Icons.refresh),
            onPressed: () async {
              ScaffoldMessenger.of(context).hideCurrentSnackBar();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text("Refreshing outlets & check-in status..."),
                  duration: Duration(milliseconds: 900),
                ),
              );
              if (mounted) {
                setState(() {
                  _isLoading = true;
                });
              }
              await _loadUserLocation();
              await provider.fetchOutlets(widget.routeId);
              if (mounted) {
                await _loadCheckInStatus();
                setState(() {
                  _isLoading = false;
                });
              }
            },
          ),
          IconButton(
            tooltip: "My Geo Requests",
            icon: const Icon(Icons.history_toggle_off),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const MyGeoRequestsScreen(),
                ),
              );
            },
          ),
          IconButton(
            tooltip: "Add Focused Brands",
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.stars_rounded, color: Colors.amber),
                Positioned(
                  right: -4,
                  bottom: -3,
                  child: Container(
                    padding: const EdgeInsets.all(1),
                    decoration: const BoxDecoration(
                      color: Color(0xFF15803D),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.add, size: 10, color: Colors.white),
                  ),
                ),
              ],
            ),
            onPressed: () async {
              final result = await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AddFocusedBrandsScreen(
                    initialRouteId: widget.routeId,
                    initialRouteName: widget.routeName,
                  ),
                ),
              );
              if (result == true && mounted) {
                provider.fetchOutlets(widget.routeId);
              }
            },
          ),
          IconButton(
            tooltip: "Add Outlet",
            onPressed: () async {
              final result = await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => NewOutletScreen(
                    routeId: widget.routeId,
                    routeName: widget.routeName,
                  ),
                ),
              );
              if (result == true) {
                // Refresh list if registration was successful
                provider.fetchOutlets(widget.routeId);
              }
            },
            icon: const Icon(Icons.add_circle_outline),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "ROUTE",
                  style: TextStyle(
                    fontSize: 15,
                    color: AppColors.primary,
                    fontWeight: FontWeight.w500,
                  ),
                ),

                const SizedBox(height: 6),

                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  height: 50,
                  decoration: BoxDecoration(
                    color: AppColors.inputFill,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(widget.routeName.toUpperCase()),
                      const SizedBox.shrink(),
                    ],
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: TextField(
              onChanged: (value) {
                context.read<OutletProvider>().updateSearch(value);
              },
              decoration: InputDecoration(
                hintText: "SEARCH BY OUTLET / OWNER / PHONE",
                suffixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: AppColors.inputFill,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),

          if (provider.isLoading)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: LinearProgressIndicator(
                minHeight: 3,
                backgroundColor: Color(0x1F000000),
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
              ),
            ),

          const SizedBox(height: 10),

          Expanded(
            child: (_isLoading || (provider.isLoading && provider.outlets.isEmpty))
                ? const Center(child: LogoProgressIndicator())
                : RefreshIndicator(
                    color: AppColors.primary,
                    onRefresh: () async {
                      await _loadUserLocation();
                      await provider.fetchOutlets(widget.routeId);
                      if (mounted) {
                        await _loadCheckInStatus();
                      }
                    },
                    child: provider.outlets.isEmpty
                        ? _buildEmptyOrErrorState(provider)
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            itemCount: provider.outlets.length,
                            itemBuilder: (context, index) {
                              return outletCard(provider.outlets[index]);
                            },
                          ),
                  ),
          )
        ],
      ),
    );
  }
}