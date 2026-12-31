// lib/service_tab.dart
//
// "Service" screen — ticket list (with invoice-style billing popup, same
// design as MyTicketsScreen) + appliance services + a "quick book" grid for
// common service categories. Also lets the customer cancel a still-open
// ticket with a reason (bottom sheet, quick-reason chips + custom text).
// Cancel goes to the same backend as the provider's decline
// (rejectServiceTicket) with rejectedBy: 'CUSTOMER'.
//
// Quick book uses the shared HomeServices (same as Home tab).
// Guest (unregistered) users see the LIGHT palette, registered users the
// normal palette.

import 'dart:convert';
import 'package:flutter/material.dart';
import 'constants/app_strings.dart';
import 'constants/api_config.dart';
import 'theme/app_theme.dart';
import 'services/api_client.dart';
import 'services/home_services.dart';
import 'services/appliance_services_loader.dart';
import 'home_tab.dart' show ScanRequest;
import 'widgets/device_details_sheet.dart';
import 'widgets/service_group_card.dart';
import 'widgets/service_group_sheet.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'models/home_model.dart';
import 'services/location_helper.dart';
import 'widgets/rating_sheet.dart';

class ServiceTab extends StatefulWidget {
  final String mobileNumber;
  final String address;
  final String pincode;
  final String name;
  final String? homeId;
  final ScanRequest? onScanTap;

  const ServiceTab({
    super.key,
    required this.mobileNumber,
    required this.address,
    required this.pincode,
    this.name = '',
    this.homeId,
    this.onScanTap,
  });

  @override
  State<ServiceTab> createState() => ServiceTabState();
}

class ServiceTabState extends State<ServiceTab> {
  bool _loading = true;
  bool _loadedOnce = false;
  String? _error;
  List<Map<String, dynamic>> _tickets = [];
  String _selectedFilter = 'all'; // 'all', 'open', 'in_progress', 'completed', 'cancelled'
  final Map<String, int> _quickBookCounts = {};
  double? _gpsLat;
  double? _gpsLng;

  HomeModel? _myHome() {
    for (final h in Hive.box<HomeModel>('homes').values) {
      if (h.id == widget.homeId) return h;
    }
    return null;
  }

  bool get _registered {
    final h = _myHome();
    return h != null && h.address.trim().toLowerCase() != 'default';
  }

  // Guest (not registered) -> light palette
  bool get _light => false;

  double? get _searchLat =>
      _registered ? (_myHome()?.latitude ?? _gpsLat) : _gpsLat;
  double? get _searchLng =>
      _registered ? (_myHome()?.longitude ?? _gpsLng) : _gpsLng;

  // Makes sure coordinates are available; tries GPS on demand (same as HomeTab).
  Future<bool> _ensureLocation() async {
    if (_searchLat != null && _searchLng != null) return true;
    final p = await LocationHelper.current();
    if (p == null || !mounted) return false;
    setState(() {
      _gpsLat = p.latitude;
      _gpsLng = p.longitude;
    });
    _prefetchQuickBookCounts();
    return _searchLat != null && _searchLng != null;
  }

  void _noLocationSnack() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
            'Could not get your location. Please turn on GPS and grant location permission.'),
      ),
    );
  }

  static const List<Map<String, String>> _filterOptions = [
    {'key': 'all', 'label': AppStrings.filterAll},
    {'key': 'open', 'label': AppStrings.filterOpen},
    {'key': 'in_progress', 'label': AppStrings.filterInProgress},
    {'key': 'completed', 'label': AppStrings.filterCompleted},
    {'key': 'cancelled', 'label': AppStrings.filterCancelled},
  ];

  static const double _defaultGstPercent = 18;

  // ---------------------------------------------------------------------
  // QUICK BOOK COUNTS (shared HomeServices)
  // ---------------------------------------------------------------------
  void _prefetchQuickBookCounts() {
    HomeServices.prefetchCounts(
      widget.pincode,
      (type, count) {
        if (mounted) setState(() => _quickBookCounts[type] = count);
      },
      latitude: _searchLat,
      longitude: _searchLng,
      homeId: _registered ? widget.homeId : null,
    );
  }

  @override
  void initState() {
    super.initState();
    _fetchTickets();
    _prefetchQuickBookCounts();
    LocationHelper.current().then((p) {
      if (p == null || !mounted) return;
      setState(() {
        _gpsLat = p.latitude;
        _gpsLng = p.longitude;
      });
      _prefetchQuickBookCounts();
    });
  }

  @override
  void didUpdateWidget(covariant ServiceTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pincode != widget.pincode ||
        oldWidget.homeId != widget.homeId) {
      setState(() => _quickBookCounts.clear());
      _prefetchQuickBookCounts();
    }
    if (oldWidget.homeId != widget.homeId) {
      _loadedOnce = false;
      _fetchTickets();
    }
  }

  Future<void> refresh() async {
    if (!mounted) return;
    _prefetchQuickBookCounts();
    await _fetchTickets(silent: true);
  }

  // ---------------------------------------------------------------------
  // FETCH TICKETS
  // ---------------------------------------------------------------------
  Future<void> _fetchTickets({bool silent = false}) async {
    final homeId = widget.homeId;
    if (homeId == null || homeId.isEmpty) {
      if (mounted) {
        setState(() {
          _tickets = [];
          _loading = false;
          _error = null;
        });
      }
      return;
    }

    // Spinner first load-ku mattum. Aprom list appadiye irukkum.
    final showSpinner = !silent && !_loadedOnce;
    if (showSpinner) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final plainMobile = ApiConfig.stripCountryCode(widget.mobileNumber);
      final response = await ApiClient.get(
          ApiConfig.customerBillingUrl(plainMobile, homeId: homeId));

      debugPrint('🎫 Service tickets status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          final rawData = data['data'];
          final List rawList =
              rawData is List ? rawData : (rawData == null ? [] : [rawData]);
          final tickets =
              rawList.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          if (mounted) {
            setState(() {
              _tickets = tickets;
              _loading = false;
              _loadedOnce = true;
              _error = null;
            });
          }
          return;
        }
        // Silent-ah irundha pazhaya list-ah azhikkaadha, error mattum ignore
        if (mounted && !(silent && _loadedOnce)) {
          setState(() {
            _error =
                data['message']?.toString() ?? AppStrings.couldNotLoadTickets;
            _loading = false;
          });
        }
        return;
      }

      if (mounted && !(silent && _loadedOnce)) {
        setState(() {
          _error = AppStrings.couldNotLoadTicketsCode(response.statusCode);
          _loading = false;
        });
      }
    } catch (e) {
      debugPrint('❌ Service tickets fetch error: $e');
      if (mounted && !(silent && _loadedOnce)) {
        setState(() {
          _error = AppStrings.networkErrorPullRetry;
          _loading = false;
        });
      }
    }
  }

  // ---------------------------------------------------------------------
  // CANCEL TICKET — same backend as provider decline (rejectServiceTicket),
  // with rejectedBy: 'CUSTOMER' and the reason.
  // ---------------------------------------------------------------------
  Future<void> _cancelTicket(String ticketId, String reason) async {
    try {
      final response = await ApiClient.post(ApiConfig.rejectTicketUrl, body: {
        'ticketId': ticketId,
        'rejectedBy': 'CUSTOMER',
        'customerMobile': ApiConfig.stripCountryCode(widget.mobileNumber),
        'reason': reason,
      });

      debugPrint('🚫 Cancel ticket status: ${response.statusCode}');
      debugPrint('🚫 Cancel ticket body: ${response.body}');

      // Backend errors come back as 500 + message, so decode the body
      // whatever the status code is.
      Map<String, dynamic>? data;
      try {
        data = jsonDecode(response.body) as Map<String, dynamic>;
      } catch (_) {}
      final ok = response.statusCode == 200 && data?['success'] == true;

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok
              ? AppStrings.ticketCancelledOk
              : (data?['message']?.toString() ??
                  AppStrings.couldNotCancelTicket(response.statusCode))),
          backgroundColor: ok ? AppColors.success : AppColors.danger,
        ),
      );

      if (ok) _fetchTickets(silent: true); // refresh list to reflect new status
    } catch (e) {
      debugPrint('❌ Cancel ticket error: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppStrings.networkErrorPleaseRetry),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  // -----------------------------------------------------------------------
  // Defensive extraction helpers
  // -----------------------------------------------------------------------
  String _statusOf(Map<String, dynamic> t) =>
      (t['status'] ?? t['billing']?['status'])
          ?.toString()
          .trim()
          .toLowerCase() ??
      'unknown';

  String _statusBucket(String status) {
    switch (status) {
      case 'completed':
      case 'closed':
      case 'resolved':
        return 'completed';
      case 'in_progress':
      case 'in progress':
      case 'assigned':
      case 'accepted':
        return 'in_progress';
      case 'cancelled':
      case 'canceled':
      case 'rejected':
        return 'cancelled';
      case 'new':
      case 'open':
      case 'pending':
        return 'open';
      default:
        return 'unknown';
    }
  }

  List<Map<String, dynamic>> get _filteredTickets {
    if (_selectedFilter == 'all') return _tickets;
    return _tickets
        .where((t) => _statusBucket(_statusOf(t)) == _selectedFilter)
        .toList();
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'completed':
      case 'closed':
      case 'resolved':
      case 'paid':
        return AppColors.success;
      case 'in_progress':
      case 'in progress':
      case 'assigned':
      case 'accepted':
        return AppColors.primary;
      case 'cancelled':
      case 'canceled':
      case 'rejected':
        return AppColors.danger;
      case 'new':
      case 'open':
      case 'pending':
        return AppColors.warning;
      default:
        return AppColors.textMuted;
    }
  }

  IconData _statusIcon(String status) {
    switch (status) {
      case 'completed':
      case 'closed':
      case 'resolved':
      case 'paid':
        return Icons.check_circle_rounded;
      case 'in_progress':
      case 'in progress':
      case 'assigned':
      case 'accepted':
        return Icons.build_circle_rounded;
      case 'cancelled':
      case 'canceled':
      case 'rejected':
        return Icons.cancel_rounded;
      case 'new':
      case 'open':
      case 'pending':
        return Icons.hourglass_top_rounded;
      default:
        return Icons.help_outline_rounded;
    }
  }

  String _statusLabel(String status) {
    if (status.isEmpty || status == 'unknown') return AppStrings.statusUnknown;
    return status
        .replaceAll('_', ' ')
        .split(' ')
        .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  String? _assignedPhone(Map<String, dynamic> t) {
    final own = ApiConfig.stripCountryCode(widget.mobileNumber);
    final v = t['assignedTo'];

    String? raw;
    if (v is Map) {
      raw = (v['phone'] ?? v['mobile'] ?? v['contactNumber'])?.toString();
    } else {
      raw = v?.toString();
    }

    final s = raw?.trim();
    if (s == null || s.isEmpty || s == 'null') return null;
    if (ApiConfig.stripCountryCode(s) == own) return null;
    return s;
  }

  Future<void> _callNumber(String number) async {
    final cleaned = number.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri(scheme: 'tel', path: cleaned);
    try {
      final ok = await launchUrl(uri);
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Could not open dialer'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } catch (e) {
      debugPrint('❌ Call launch error: $e');
    }
  }

  bool _isJunk(String? s) {
    if (s == null) return true;
    final v = s.trim().toLowerCase();
    const junk = {
      '',
      'n/a',
      'na',
      'null',
      'none',
      '-',
      'default',
      'room',
      'room default'
    };
    return junk.contains(v);
  }

  String _serviceLabel(Map<String, dynamic> t) {
    final sd = t['serviceDetails'];
    if (sd is Map) {
      final product = sd['product']?.toString();
      final brand = sd['brand']?.toString();
      if (!_isJunk(product)) {
        return !_isJunk(brand) ? '$brand $product' : product!;
      }
      final desc = sd['description']?.toString();
      if (!_isJunk(desc)) {
        // "Voltas Water Dispenser — Out of warranty. Room: Default."
        // -> "Voltas Water Dispenser"
        final name = desc!.split('—').first.split(' - ').first.trim();
        if (!_isJunk(name)) return name;
      }
    }
    final billingProduct =
        t['billing'] is Map ? t['billing']['productName']?.toString() : null;
    if (!_isJunk(billingProduct)) return billingProduct!;
    return AppStrings.serviceRequest;
  }

  String? _formattedDate(Map<String, dynamic> t) {
    final raw = t['updatedAt']?.toString();
    if (raw == null) return null;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return null;
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${parsed.day} ${months[parsed.month - 1]} ${parsed.year}';
  }

  num? _asNum(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) return raw;
    return num.tryParse(raw.toString());
  }

  // -----------------------------------------------------------------------
  // Bill computation
  // -----------------------------------------------------------------------
  _BillBreakdown _billFor(Map<String, dynamic> t) {
    final billing = t['billing'];
    if (billing is! Map) return _BillBreakdown.empty();

    final laborCharge =
        _asNum(billing['laborCharge'] ?? billing['labourCharge']) ?? 0;
    final partsCost = _asNum(billing['partsCost']);

    final partsUsed = billing['partsUsed'];
    final partLines = <_BillLine>[];
    if (partsUsed is List) {
      for (final p in partsUsed) {
        if (p is Map) {
          final name =
              p['name']?.toString() ?? p['partName']?.toString() ?? 'Part';
          final cost = _asNum(p['cost'] ?? p['amount'] ?? p['price']);
          if (cost != null) partLines.add(_BillLine(name, cost));
        }
      }
    }
    final partsSubtotal = partLines.isNotEmpty
        ? partLines.fold<num>(0, (sum, l) => sum + l.amount)
        : (partsCost ?? 0);

    if (partLines.isEmpty && partsSubtotal > 0) {
      final count = partsUsed is List ? partsUsed.length : 0;
      partLines.add(
          _BillLine(count > 0 ? 'Parts ($count)' : 'Parts', partsSubtotal));
    }

    final lines = <_BillLine>[
      if (laborCharge > 0) _BillLine(AppStrings.labourCharge, laborCharge),
      ...partLines,
    ];

    final subtotal = laborCharge + partsSubtotal;

    final explicitGstAmount = _asNum(billing['gstAmount'] ?? billing['gst']);
    final gstPercent = _asNum(billing['gstPercent']) ?? _defaultGstPercent;
    final gstAmount = explicitGstAmount ?? (subtotal * gstPercent / 100);

    final backendTotal =
        _asNum(billing['totalAmount'] ?? billing['total'] ?? billing['amount']);
    final total = backendTotal ?? (subtotal + gstAmount);

    return _BillBreakdown(
      lines: lines,
      subtotal: subtotal,
      gstPercent: gstPercent,
      gstAmount: gstAmount,
      total: total,
      productName: billing['productName']?.toString(),
      notes: billing['notes']?.toString(),
      warrantyDays: billing['warrantyDays'],
    );
  }

  // -----------------------------------------------------------------------
  // Bill / invoice popup
  // -----------------------------------------------------------------------
  void _showBill(BuildContext context, Map<String, dynamic> t) {
    final bill = _billFor(t);
    final ticketId = t['ticketId']?.toString();
    final date = _formattedDate(t);
    String money(num v) => '₹${v.toStringAsFixed(v % 1 == 0 ? 0 : 2)}';

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppColors.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.receipt_long_rounded,
                          color: AppColors.primary, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(AppStrings.invoice,
                              style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700)),
                          if (ticketId != null && ticketId.isNotEmpty)
                            Text('#$ticketId', style: AppText.caption),
                        ],
                      ),
                    ),
                    if (date != null) Text(date, style: AppText.caption),
                  ],
                ),
                if (bill.productName != null &&
                    bill.productName!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(bill.productName!,
                      style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600)),
                ],
                const SizedBox(height: 14),
                _dashedDivider(),
                const SizedBox(height: 12),
                if (bill.lines.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: Text(AppStrings.noItemizedBreakdown,
                        style: AppText.caption),
                  ),
                ...bill.lines.map((l) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(l.label,
                                style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 13.5)),
                          ),
                          Text(money(l.amount),
                              style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 13.5)),
                        ],
                      ),
                    )),
                const SizedBox(height: 6),
                _dashedDivider(),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text(AppStrings.subtotal,
                        style: TextStyle(
                            color: AppColors.textSecondary, fontSize: 13.5)),
                    const Spacer(),
                    Text(money(bill.subtotal),
                        style: TextStyle(
                            color: AppColors.textSecondary, fontSize: 13.5)),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(
                        AppStrings.gstLabel((bill.gstPercent % 1 == 0
                                ? bill.gstPercent.toStringAsFixed(0)
                                : bill.gstPercent)
                            .toString()),
                        style: TextStyle(
                            color: AppColors.textSecondary, fontSize: 13.5)),
                    const Spacer(),
                    Text(money(bill.gstAmount),
                        style: TextStyle(
                            color: AppColors.textSecondary, fontSize: 13.5)),
                  ],
                ),
                const SizedBox(height: 12),
                _dashedDivider(),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(AppStrings.total,
                        style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700)),
                    const Spacer(),
                    Text(money(bill.total),
                        style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 17,
                            fontWeight: FontWeight.w800)),
                  ],
                ),
                if (bill.warrantyDays != null) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Icon(Icons.verified_user_outlined,
                          size: 13, color: AppColors.textMuted),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                            AppStrings.warrantyOnService(bill.warrantyDays),
                            style: AppText.caption),
                      ),
                    ],
                  ),
                ],
                if (bill.notes != null && bill.notes!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(bill.notes!, style: AppText.caption),
                ],
                const SizedBox(height: 18),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: Text(AppStrings.close,
                        style: TextStyle(color: AppColors.primary)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _dashedDivider() {
    return SizedBox(
      height: 1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const dashWidth = 5.0;
          const dashSpace = 4.0;
          final count =
              (constraints.maxWidth / (dashWidth + dashSpace)).floor();
          return Row(
            children: List.generate(
              count,
              (_) => Padding(
                padding: const EdgeInsets.only(right: dashSpace),
                child: Container(
                    width: dashWidth, height: 1, color: AppColors.borderSubtle),
              ),
            ),
          );
        },
      ),
    );
  }

  // -----------------------------------------------------------------------
  // Cancel ticket sheet — bottom sheet with quick-reason chips + custom text.
  // -----------------------------------------------------------------------
  void _showCancelDialog(BuildContext context, Map<String, dynamic> t) {
    final ticketId = t['ticketId']?.toString();
    if (ticketId == null || ticketId.isEmpty) return;

    final reasonController = TextEditingController();
    const quickReasons = AppStrings.quickReasonList;
    String? selectedQuickReason;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding:
              EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ---- Drag handle ----
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 18),
                    decoration: BoxDecoration(
                      color: AppColors.borderSubtle,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),

                // ---- Header ----
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.danger.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.cancel_rounded,
                          color: AppColors.danger, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(AppStrings.cancelThisTicket,
                              style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700)),
                          Text(AppStrings.ticketNumber(ticketId),
                              style: AppText.caption),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // ---- Quick reason chips ----
                Text(AppStrings.quickReasons,
                    style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: quickReasons.map((r) {
                    final isSelected = selectedQuickReason == r;
                    return GestureDetector(
                      onTap: () {
                        setSheetState(() {
                          selectedQuickReason = isSelected ? null : r;
                          reasonController.text = isSelected ? '' : r;
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.danger.withValues(alpha: 0.12)
                              : AppColors.scaffoldBg,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isSelected
                                ? AppColors.danger
                                : AppColors.borderSubtle,
                          ),
                        ),
                        child: Text(r,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: isSelected
                                  ? AppColors.danger
                                  : AppColors.textSecondary,
                            )),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),

                // ---- Custom reason field ----
                Text(AppStrings.orTypeYourOwnReason,
                    style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                TextField(
                  controller: reasonController,
                  maxLines: 3,
                  onChanged: (_) =>
                      setSheetState(() => selectedQuickReason = null),
                  style:
                      TextStyle(color: AppColors.textPrimary, fontSize: 13.5),
                  decoration: InputDecoration(
                    hintText: AppStrings.tellUsWhy,
                    hintStyle: AppText.faintCaption,
                    filled: true,
                    fillColor: AppColors.scaffoldBg,
                    contentPadding: const EdgeInsets.all(12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: AppColors.borderSubtle),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: AppColors.borderSubtle),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: AppColors.primary),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(Icons.info_outline_rounded,
                        size: 13, color: AppColors.textMuted),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(AppStrings.technicianWillBeNotified,
                          style: AppText.caption),
                    ),
                  ],
                ),
                const SizedBox(height: 22),

                // ---- Actions ----
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textSecondary,
                          side: BorderSide(color: AppColors.borderSubtle),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text(AppStrings.keepTicket,
                            style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          final reason = reasonController.text.trim();
                          if (reason.isEmpty) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(
                                  content: Text(AppStrings.pleaseAddReason)),
                            );
                            return;
                          }
                          Navigator.of(ctx).pop();
                          _cancelTicket(ticketId, reason);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.danger,
                          foregroundColor: AppColors.textPrimary,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text(AppStrings.confirmCancel,
                            style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // -----------------------------------------------------------------
  // BUILD
  // -----------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    final light = _light;
    final spinnerColor = light ? AppColors.lightPrimary : AppColors.primary;

    return Scaffold(
      backgroundColor: light ? AppColors.lightBg : AppColors.scaffoldBg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: _buildHeader(),
            ),
            const SizedBox(height: 12),
            _filterChipsRow(),
            const SizedBox(height: 4),
            Expanded(
              child: RefreshIndicator(
                color: spinnerColor,
                backgroundColor: light ? Colors.white : AppColors.cardBg,
                onRefresh: refresh,
                child: _loading
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          const SizedBox(height: 120),
                          Center(
                              child: CircularProgressIndicator(
                                  color: spinnerColor)),
                        ],
                      )
                    : ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                        children: [
                          if (_error != null) ...[
                            const SizedBox(height: 40),
                            Icon(Icons.wifi_off_rounded,
                                color: light
                                    ? AppColors.lightTextMuted
                                    : AppColors.textFaint,
                                size: 36),
                            const SizedBox(height: 12),
                            Text(_error!,
                                textAlign: TextAlign.center,
                                style: light
                                    ? AppText.lightCaption
                                    : AppText.caption),
                            const SizedBox(height: 40),
                          ] else if (_filteredTickets.isEmpty) ...[
                            const SizedBox(height: 30),
                            Column(
                              children: [
                                Icon(Icons.receipt_long_rounded,
                                    color: light
                                        ? AppColors.lightTextMuted
                                        : AppColors.textFaint,
                                    size: 36),
                                const SizedBox(height: 12),
                                Text(
                                  _tickets.isEmpty
                                      ? AppStrings.noTicketsYet
                                      : AppStrings.noTicketsMatchFilter,
                                  textAlign: TextAlign.center,
                                  style: light
                                      ? AppText.lightCaption
                                      : AppText.faintCaption,
                                ),
                              ],
                            ),
                            const SizedBox(height: 30),
                          ] else ...[
                            ..._filteredTickets.map((t) => Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: _ticketCard(t),
                                )),
                          ],
                          const SizedBox(height: 12),
                          _buildApplianceServices(),
                          const SizedBox(height: 24),
                          _sectionHeader(AppStrings.quickBook),
                          const SizedBox(height: 10),
                          _buildQuickBookGrid(),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- Appliance & Gadget Services (same cards as Devices tab) ----------
  Widget _buildApplianceServices() {
    return ValueListenableBuilder<List<Map<String, dynamic>>>(
      valueListenable: ApplianceServicesLoader.groups,
      builder: (context, groups, _) {
        if (groups.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Appliance & Gadget Services',
                style: AppText.lightSectionTitle),
            const SizedBox(height: 4),
            const Text('Doorstep diagnosis & expert repair',
                style: AppText.lightCaption),
            const SizedBox(height: 12),
            ServiceGroupGrid(
                groups: groups, compact: true, onTap: _openServiceGroup),
          ],
        );
      },
    );
  }

  // Tap on a card -> list of ALL services in that group
  void _openServiceGroup(Map<String, dynamic> g) {
    showServiceGroupSheet(
      context,
      group: g,
      onSelect: _openApplianceService,
      onScan: _requestScan,
    );
  }

  // Tap on an appliance -> nearby service providers
  Future<void> _openApplianceService(String name) async {
    if (!await _ensureLocation()) {
      _noLocationSnack();
      return;
    }
    if (!mounted) return;
    showDeviceServiceSheet(
      context,
      DeviceEntry(
        homeId: widget.homeId,
        homeAddress: widget.address,
        pincode: widget.pincode,
        roomKey: 'default',
        roomName: 'Default',
        raw: {'product': name, 'brand': ''},
        latitude: _searchLat,
        longitude: _searchLng,
      ),
      mobileNumber: widget.mobileNumber,
      name: widget.name,
    );
  }

  void _requestScan() {
    widget.onScanTap?.call(
      homeId: widget.homeId,
      address: widget.address,
      pincode: widget.pincode,
    );
  }

  Widget _buildHeader() {
    final city = widget.address.split(',').first.trim();
    final light = _light;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(AppStrings.service,
                  style: TextStyle(
                      color: light
                          ? AppColors.lightTextDark
                          : AppColors.textPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 2),
              Text(AppStrings.ticketsSummary(city, _tickets.length),
                  style: light ? AppText.lightCaption : AppText.caption),
            ],
          ),
        ),
      ],
    );
  }

  Widget _filterChipsRow() {
    final light = _light;
    final accent = light ? AppColors.lightPrimary : AppColors.primary;

    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: _filterOptions.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final option = _filterOptions[index];
          final isSelected = _selectedFilter == option['key'];
          return InkWell(
            onTap: () => setState(() => _selectedFilter = option['key']!),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: isSelected
                    ? accent
                    : (light ? Colors.white : AppColors.cardBg),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isSelected
                      ? accent
                      : (light ? AppColors.lightBorder : AppColors.borderMuted),
                ),
              ),
              child: Text(
                option['label']!,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isSelected
                      ? (light ? Colors.white : AppColors.onPrimary)
                      : (light
                          ? AppColors.lightTextMuted
                          : AppColors.textSecondary),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _sectionHeader(String title) {
    return Text(title,
        style: TextStyle(
            color: _light ? AppColors.lightTextMuted : AppColors.textMuted,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8));
  }
    final Set<String> _ratedIds = {};

  Widget _ratingRow(Map<String, dynamic> t) {
    final id = t['ticketId']?.toString();
    if (id == null || id.isEmpty) return const SizedBox.shrink();

    final ratings = t['ratings'];
    final mine = ratings is Map ? ratings['byCustomer'] : null;
    if (mine is Map || _ratedIds.contains(id)) {
      return Text(
          mine is Map ? 'Your rating: ${mine['rating']} ★' : 'Rating submitted',
          style: AppText.caption);
    }

    return TextButton.icon(
      onPressed: () async {
        final ok = await showRatingSheet(context,
            ticketId: id,
            reviewedBy: 'CUSTOMER',
            title: 'How was the service?');
        if (ok && mounted) {
          setState(() => _ratedIds.add(id));
          _fetchTickets(silent: true);
        }
      },
      icon: const Icon(Icons.star_rounded, color: AppColors.star, size: 18),
      label: const Text('Rate service'),
    );
  }

  Widget _ticketCard(Map<String, dynamic> t) {
    final status = _statusOf(t);
    final color = _statusColor(status);
    final ticketId = t['ticketId']?.toString();
    final phone = _assignedPhone(t);
    final serviceLabel = _serviceLabel(t);
    final date = _formattedDate(t);
    final bill = _billFor(t);
    final hasBill = t['billing'] is Map;
    final isCancellable = _statusBucket(status) == 'open' ||
        _statusBucket(status) == 'in_progress';

    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      serviceLabel,
                      style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600),
                    ),
                    if (ticketId != null && ticketId.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(AppStrings.ticketNumber(ticketId),
                          style: AppText.caption),
                    ],
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(_statusIcon(status), size: 13, color: color),
                    const SizedBox(width: 5),
                    Text(_statusLabel(status),
                        style: TextStyle(
                            color: color,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ],
          ),
          if (phone != null || date != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                if (phone != null)
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => _callNumber(phone),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.call_rounded,
                              size: 14, color: AppColors.primary),
                          const SizedBox(width: 5),
                          Text(
                            phone,
                            style: TextStyle(
                              color: AppColors.primary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (phone != null && date != null) const SizedBox(width: 14),
                if (date != null) ...[
                  Icon(Icons.event_rounded,
                      size: 14, color: AppColors.textMuted),
                  const SizedBox(width: 5),
                  Text(date, style: AppText.caption),
                ],
              ],
            ),
          ],

          // ---- Bottom action row: bill total (left) + cancel pill (right) ----
          if (hasBill || isCancellable) ...[
            const SizedBox(height: 12),
            Divider(color: AppColors.borderSubtle, height: 1),
            const SizedBox(height: 12),
            Row(
              children: [
                if (hasBill)
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _showBill(context, t),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(AppStrings.total,
                              style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700)),
                          const SizedBox(width: 5),
                          Icon(Icons.receipt_long_rounded,
                              size: 14, color: AppColors.textMuted),
                          const SizedBox(width: 6),
                          Text(
                            '₹${bill.total.toStringAsFixed(bill.total % 1 == 0 ? 0 : 2)}',
                            style: TextStyle(
                                color: AppColors.primary,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  const Spacer(),
                if (isCancellable)
                  GestureDetector(
                    onTap: () => _showCancelDialog(context, t),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: AppColors.danger.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: AppColors.danger.withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.close_rounded,
                              size: 13, color: AppColors.danger),
                          const SizedBox(width: 4),
                          Text(AppStrings.cancel,
                              style: TextStyle(
                                  color: AppColors.danger,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700)),
                                       ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
          // 👇 IDHA MATTUM INGA ADD PANNUNGA
          if (status == 'completed') ...[
            const SizedBox(height: 8),
            _ratingRow(t),
          ],
          // 👆
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // QUICK BOOK GRID — same categories + same sheet as Home tab.
  // ---------------------------------------------------------------------
  Widget _buildQuickBookGrid() {
    final categories = HomeServices.categories;
    final light = _light;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 2.2,
      ),
      itemCount: categories.length,
      itemBuilder: (context, i) {
        final cat = categories[i];
        final type = cat['type'] as String;
        final count = _quickBookCounts[type];
        final color = cat['color'] as Color;
        return InkWell(
          onTap: () async {
            if (!await _ensureLocation()) {
              _noLocationSnack();
              return;
            }
            if (!mounted) return;
            HomeServices.openSheet(
              context,
              cat,
              widget.pincode,
              latitude: _searchLat,
              longitude: _searchLng,
              homeId: _registered ? widget.homeId : null,
            );
          },
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: light
                ? BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.lightBorder),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14000000),
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
                  )
                : AppDecor.flatCard(radius: 14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(cat['icon'] as IconData, color: color, size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(cat['label'] as String,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: light
                                  ? AppColors.lightTextDark
                                  : AppColors.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(
                          count == null
                              ? '...'
                              : AppStrings.availableNow(count),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: AppColors.success,
                              fontSize: 10.5,
                                                           fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Small value types for bill computation.
// ---------------------------------------------------------------------------
class _BillLine {
  final String label;
  final num amount;
  const _BillLine(this.label, this.amount);
}

class _BillBreakdown {
  final List<_BillLine> lines;
  final num subtotal;
  final num gstPercent;
  final num gstAmount;
  final num total;
  final String? productName;
  final String? notes;
  final dynamic warrantyDays;

  const _BillBreakdown({
    required this.lines,
    required this.subtotal,
    required this.gstPercent,
    required this.gstAmount,
    required this.total,
    this.productName,
    this.notes,
    this.warrantyDays,
  });

  factory _BillBreakdown.empty() => const _BillBreakdown(
        lines: [],
        subtotal: 0,
        gstPercent: 0,
        gstAmount: 0,
        total: 0,
      );
}