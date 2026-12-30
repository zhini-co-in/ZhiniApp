import 'package:flutter/material.dart';
import 'theme/app_theme.dart';
import 'theme/text_scale_controller.dart';
import 'login_screen.dart';
import 'service_ticket_card.dart';
import 'services/ticket_service.dart';
import 'constants/api_config.dart';
import '../manual_ticket_create_screen.dart';
import 'widgets/theme_mode_toggle.dart';
import 'edit_provider_profile_screen.dart';
import 'package:url_launcher/url_launcher.dart';
import 'theme/theme_controller.dart';
import 'services/local_data.dart';

// ===========================================================================
// SHELL — Home / Jobs / Customers / Profile
// ===========================================================================
class ServiceProviderDashboard extends StatefulWidget {
  final String name;
  final String mobileNumber;

  const ServiceProviderDashboard({
    super.key,
    required this.name,
    required this.mobileNumber,
  });

  @override
  State<ServiceProviderDashboard> createState() =>
      _ServiceProviderDashboardState();
}

class _ServiceProviderDashboardState extends State<ServiceProviderDashboard> {
  int _tabIndex = 0; // 0 Home, 1 Jobs, 2 Customers, 3 Profile
  bool _isAvailable = false;
  late String _name = widget.name;
  Map<String, dynamic> _profileData = {};

  int _homeRefreshTick = 0;
  DateTime? _lastHomeTap;

  Future<void> _refreshHome() async {
    setState(() => _homeRefreshTick++);
    await Future.delayed(const Duration(milliseconds: 600));
  }

  void _onTabTap(int i) {
    if (i == 0 && _tabIndex == 0) {
      final now = DateTime.now();
      if (_lastHomeTap != null &&
          now.difference(_lastHomeTap!) < const Duration(milliseconds: 400)) {
        _lastHomeTap = null;
        _refreshHome();
        return;
      }
      _lastHomeTap = now;
    }
    setState(() {
      // Coming back to Home from another tab -> reload the ticket lists.
      if (i == 0 && _tabIndex != 0) _homeRefreshTick++;
      _tabIndex = i;
    });
  }

  Future<void> _openEditProfile() async {
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => EditProviderProfileScreen(
          mobileNumber: widget.mobileNumber,
          initialData: {'name': _name, ..._profileData},
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _profileData = result;
        _name = result['name']?.toString() ?? _name;
        if (result['isAvailable'] is bool) {
          _isAvailable = result['isAvailable'] as bool;
        }
      });
    }
  }

  // TODO: replace with real values from your backend.
  final double _rating = 5.0;
  final String _category = 'AC & Refrigeration';

  void _toggleAvailability(bool value) {
    setState(() => _isAvailable = value);

    // TODO: call your backend here to persist availability status, e.g.
    // http.patch(Uri.parse('${ApiConfig.baseUrl}/api/service-providers/availability'),
    //   body: {'mobile': widget.mobileNumber, 'available': value.toString()});

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.cardBgAlt,
        content: Text(
          value ? 'You are now available' : 'You are now unavailable',
          style: TextStyle(color: AppColors.textPrimary),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

 @override
Widget build(BuildContext context) {
  // Theme maarumbodhu (light/dark) full dashboard fresh-ah rebuild aagum.
  return ValueListenableBuilder<bool>(
    valueListenable: ThemeController.notifier,
    builder: (context, isDark, _) => KeyedSubtree(
      key: ValueKey('dash_$isDark'),
      child: _buildDashboard(context),
    ),
  );
}

Widget _buildDashboard(BuildContext context) {
  final providerMobile = ApiConfig.stripCountryCode(widget.mobileNumber);

  final tabs = [
    _HomeTab(
      name: _name,
      mobileNumber: widget.mobileNumber,
      rating: _rating,
      category: _category,
      isAvailable: _isAvailable,
      onAvailabilityChanged: _toggleAvailability,
      refreshTick: _homeRefreshTick,
      onRefresh: _refreshHome,
    ),
    _JobsTab(
      providerMobile: providerMobile,
      isActive: _tabIndex == 1,
    ),
    _CustomersTab(
      providerMobile: providerMobile,
      isActive: _tabIndex == 2,
    ),
    _ProfileTab(
      name: _name,
      mobileNumber: widget.mobileNumber,
      rating: _rating,
      category: _category,
      onLogout: _logout,
      onEditProfile: _openEditProfile,
    ),
  ];

  return PopScope(
    canPop: false,
    child: Scaffold(
      backgroundColor: AppColors.scaffoldBg,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.scaffoldBg, AppColors.cardBg],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: IndexedStack(index: _tabIndex, children: tabs),
        ),
      ),
      bottomNavigationBar: _BottomNavBar(
        currentIndex: _tabIndex,
        onTap: _onTabTap,
      ),
    ),
  );
}
  Future<void> _logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Confirm Logout',
            style: TextStyle(color: AppColors.textPrimary)),
        content: Text(
          'Are you sure you want to logout?',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel',
                style: TextStyle(color: AppColors.textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Logout', style: TextStyle(color: AppColors.primary)),
          ),
        ],
      ),
    );

        if (confirm == true && mounted) {
      await clearLocalData(); // sign out + local data remove
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    }
  }
}

// ===========================================================================
// HOME TAB — profile header, availability card, new requests
// ===========================================================================
class _HomeTab extends StatelessWidget {
  final String name;
  final String mobileNumber;
  final double rating;
  final String category;
  final bool isAvailable;
  final ValueChanged<bool> onAvailabilityChanged;
  final int refreshTick;
  final Future<void> Function() onRefresh;

  const _HomeTab({
    required this.name,
    required this.mobileNumber,
    required this.rating,
    required this.category,
    required this.isAvailable,
    required this.onAvailabilityChanged,
    required this.refreshTick,
    required this.onRefresh,
  });

  String get _initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    final first = parts.first[0];
    final last = parts.length > 1 ? parts.last[0] : '';
    return (first + last).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: AppColors.primary,
      backgroundColor: AppColors.cardBg,
      onRefresh: onRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ---- Profile row ----
            Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.2),
                  child: Text(
                    _initials,
                    style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 18,
                        fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Icon(Icons.star_rounded,
                              color: AppColors.warning, size: 15),
                          const SizedBox(width: 2),
                          Flexible(
                            child: Text(
                              '$rating · $category',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: AppColors.textMuted, fontSize: 12.5),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: AppColors.success.withValues(alpha: 0.5)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.verified_rounded,
                          color: AppColors.success, size: 13),
                      const SizedBox(width: 4),
                      Text('Verified',
                          style: TextStyle(
                              color: AppColors.success,
                              fontSize: 11,
                              fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 20),

            // ---- Availability card ----
            Container(
              width: double.infinity,
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isAvailable ? 'Available' : 'Unavailable',
                          style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isAvailable
                              ? 'Receiving new jobs'
                              : 'Turn on to get new jobs',
                          style: TextStyle(
                              color: AppColors.textMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: isAvailable,
                    onChanged: onAvailabilityChanged,
                    activeThumbColor: AppColors.onPrimary,
                    activeTrackColor: AppColors.primary,
                    inactiveThumbColor: AppColors.textSecondary,
                    inactiveTrackColor: AppColors.textDisabled,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // ---- New requests always; In progress only when available ----
            Text(
              'New request',
              style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            IncomingTicketsSection(
              key: ValueKey('incoming-$refreshTick'),
              isAvailable: isAvailable,
              providerMobile: ApiConfig.stripCountryCode(mobileNumber),
            ),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// JOBS TAB — real tickets from backend, with All / Active / Completed filter
// ===========================================================================
class _JobsTab extends StatefulWidget {
  final String providerMobile;
  final bool isActive;

  const _JobsTab({required this.providerMobile, required this.isActive});

  @override
  State<_JobsTab> createState() => _JobsTabState();
}

enum _JobFilter { all, active, completed }

class _JobsTabState extends State<_JobsTab> {
  _JobFilter _filter = _JobFilter.all;
  List<ServiceTicket> _tickets = [];
  bool _loading = true;
  String? _error;

  static const _activeStatuses = {
    'ACCEPTED',
    'IN_PROGRESS',
    'WAITING_FOR_PARTS'
  };

  @override
  void initState() {
    super.initState();
    _loadJobs();
  }

  @override
  void didUpdateWidget(covariant _JobsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Refresh every time the provider switches into this tab, so a job
    // just marked complete elsewhere (e.g. from Home) shows up here too.
    if (!oldWidget.isActive && widget.isActive) {
      _loadJobs();
    }
  }

  Future<void> _loadJobs() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final tickets =
          await TicketService.fetchProviderTickets(widget.providerMobile);
      if (!mounted) return;
      setState(() {
        _tickets = tickets;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  List<ServiceTicket> get _activeTickets =>
      _tickets.where((t) => _activeStatuses.contains(t.status)).toList();

  List<ServiceTicket> get _completedTickets =>
      _tickets.where((t) => t.status == 'COMPLETED').toList();

  List<ServiceTicket> get _visibleTickets {
    switch (_filter) {
      case _JobFilter.all:
        return [..._activeTickets, ..._completedTickets];
      case _JobFilter.active:
        return _activeTickets;
      case _JobFilter.completed:
        return _completedTickets;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('My jobs',
              style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(
              '${_activeTickets.length} active · ${_completedTickets.length} completed',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () async {
                final created = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ManualTicketCreateScreen(
                        providerMobile: widget.providerMobile),
                  ),
                );
                if (created == true) _loadJobs(); // refresh list after creating
              },
              icon: Icon(Icons.add, color: AppColors.onPrimary),
              label: Text('Create Ticket',
                  style: TextStyle(color: AppColors.onPrimary)),
              style:
                  ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            ),
          ),
          const SizedBox(height: 16),

          // Filter chips
          Row(
            children: [
              _FilterChipButton(
                label: 'All',
                selected: _filter == _JobFilter.all,
                onTap: () => setState(() => _filter = _JobFilter.all),
              ),
              const SizedBox(width: 8),
              _FilterChipButton(
                label: 'Active',
                selected: _filter == _JobFilter.active,
                onTap: () => setState(() => _filter = _JobFilter.active),
              ),
              const SizedBox(width: 8),
              _FilterChipButton(
                label: 'Completed',
                selected: _filter == _JobFilter.completed,
                onTap: () => setState(() => _filter = _JobFilter.completed),
              ),
            ],
          ),
          const SizedBox(height: 16),

          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return Center(child: CircularProgressIndicator(color: AppColors.primary));
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded,
                color: AppColors.danger, size: 28),
            const SizedBox(height: 8),
            Text('Couldn\'t load jobs',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            const SizedBox(height: 10),
            TextButton(
              onPressed: _loadJobs,
              child: Text('Retry', style: TextStyle(color: AppColors.primary)),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.primary,
      backgroundColor: AppColors.cardBg,
      onRefresh: _loadJobs,
      child: _visibleTickets.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 80),
                Icon(Icons.work_off_rounded,
                    color: AppColors.textPrimary.withValues(alpha: 0.15),
                    size: 40),
                const SizedBox(height: 12),
                Center(
                  child: Text('No jobs here yet',
                      style: TextStyle(
                          color: AppColors.textFaint, fontSize: 13)),
                ),
              ],
            )
          : ListView.separated(
              physics: const BouncingScrollPhysics(),
              itemCount: _visibleTickets.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final ticket = _visibleTickets[index];
                return _JobHistoryCard(
                  title: ticket.appliance,
                  statusLabel: _statusLabel(ticket.status),
                  statusColor: _statusColor(ticket.status),
                  subtitle: ticket.issue.isNotEmpty
                      ? ticket.issue
                      : ticket.customerName,
                  location: ticket.address,
                );
              },
            ),
    );
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'ACCEPTED':
        return 'Accepted';
      case 'IN_PROGRESS':
        return 'In Progress';
      case 'WAITING_FOR_PARTS':
        return 'Waiting for Parts';
      case 'COMPLETED':
        return 'Done';
      default:
        return status;
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'ACCEPTED':
        return AppColors.primary;
      case 'IN_PROGRESS':
        return AppColors.warning;
      case 'WAITING_FOR_PARTS':
        return AppColors.warning;
      case 'COMPLETED':
        return AppColors.success;
      default:
        return AppColors.textFaint;
    }
  }
}

class _FilterChipButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChipButton(
      {required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: selected ? AppColors.primary : AppColors.borderSubtle),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? AppColors.onPrimary : AppColors.textSecondary,
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}

class _JobHistoryCard extends StatelessWidget {
  final String title;
  final String statusLabel;
  final Color statusColor;
  final String subtitle;
  final String location;

  const _JobHistoryCard({
    required this.title,
    required this.statusLabel,
    required this.statusColor,
    required this.subtitle,
    required this.location,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title,
                    style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700)),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: statusColor.withValues(alpha: 0.5)),
                ),
                child: Text(statusLabel,
                    style: TextStyle(
                        color: statusColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(subtitle,
              style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
          if (location.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(location,
                style: TextStyle(color: AppColors.textFaint, fontSize: 11.5)),
          ],
        ],
      ),
    );
  }
}

// ===========================================================================
// CUSTOMERS TAB — customers this provider is servicing / has serviced
// ===========================================================================
class _CustomerSummary {
  final String name;
  final String phone;
  final String address;
  int totalJobs = 0;
  int completedJobs = 0;
  String lastAppliance;
  DateTime lastJobAt;

  _CustomerSummary({
    required this.name,
    required this.phone,
    required this.address,
    required this.lastAppliance,
    required this.lastJobAt,
  });
}

class _CustomersTab extends StatefulWidget {
  final String providerMobile;
  final bool isActive;

  const _CustomersTab({required this.providerMobile, required this.isActive});

  @override
  State<_CustomersTab> createState() => _CustomersTabState();
}

class _CustomersTabState extends State<_CustomersTab> {
  List<_CustomerSummary> _customers = [];
  bool _loading = true;
  String? _error;

  // NEW / REJECTED tickets la irukkura aalunga innum customer aagala.
  static const _servedStatuses = {
    'ACCEPTED',
    'IN_PROGRESS',
    'WAITING_FOR_PARTS',
    'COMPLETED',
  };

  @override
  void initState() {
    super.initState();
    _loadCustomers();
  }

  @override
  void didUpdateWidget(covariant _CustomersTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive) {
      _loadCustomers();
    }
  }

  Future<void> _loadCustomers() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final tickets =
          await TicketService.fetchProviderTickets(widget.providerMobile);
      if (!mounted) return;

      final Map<String, _CustomerSummary> byCustomer = {};
      for (final t in tickets) {
        if (!_servedStatuses.contains(t.status)) continue;

        final key = t.customerPhone.isNotEmpty
            ? t.customerPhone
            : t.customerName.toLowerCase();

        final existing = byCustomer[key];
        if (existing == null) {
          byCustomer[key] = _CustomerSummary(
            name: t.customerName,
            phone: t.customerPhone,
            address: t.address,
            lastAppliance: t.appliance,
            lastJobAt: t.postedAt,
          )
            ..totalJobs = 1
            ..completedJobs = t.status == 'COMPLETED' ? 1 : 0;
        } else {
          existing.totalJobs++;
          if (t.status == 'COMPLETED') existing.completedJobs++;
          if (t.postedAt.isAfter(existing.lastJobAt)) {
            existing.lastJobAt = t.postedAt;
            existing.lastAppliance = t.appliance;
          }
        }
      }

      final list = byCustomer.values.toList()
        ..sort((a, b) => b.lastJobAt.compareTo(a.lastJobAt));

      setState(() {
        _customers = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  String _timeAgo(DateTime d) {
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  String _initial(String name) {
    final n = name.trim();
    return n.isEmpty ? '?' : n[0].toUpperCase();
  }

  Future<void> _call(String phone) async {
    if (phone.isEmpty) return;
    try {
      final ok = await launchUrl(
        Uri(scheme: 'tel', path: phone),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the dialer')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the dialer')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('My customers',
              style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text('${_customers.length} customers',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
          const SizedBox(height: 16),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return Center(child: CircularProgressIndicator(color: AppColors.primary));
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded,
                color: AppColors.danger, size: 28),
            const SizedBox(height: 8),
            Text('Couldn\'t load customers',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            const SizedBox(height: 10),
            TextButton(
              onPressed: _loadCustomers,
              child: Text('Retry', style: TextStyle(color: AppColors.primary)),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.primary,
      backgroundColor: AppColors.cardBg,
      onRefresh: _loadCustomers,
      child: _customers.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 80),
                Icon(Icons.people_alt_rounded,
                    color: AppColors.textPrimary.withValues(alpha: 0.2),
                    size: 48),
                const SizedBox(height: 14),
                Center(
                  child: Text('Your customers will show up here',
                      style: TextStyle(
                          color: AppColors.textMuted, fontSize: 13)),
                ),
              ],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: _customers.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) =>
                  _customerCard(_customers[index]),
            ),
    );
  }

  Widget _customerCard(_CustomerSummary c) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: AppColors.primary.withValues(alpha: 0.2),
            child: Text(_initial(c.name),
                style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 16,
                    fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.name,
                    style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700)),
                if (c.phone.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(c.phone,
                      style: TextStyle(
                          color: AppColors.textMuted, fontSize: 12)),
                ],
                const SizedBox(height: 6),
                Text(
                  '${c.totalJobs} ${c.totalJobs == 1 ? 'job' : 'jobs'} · ${c.completedJobs} completed',
                  style:
                      TextStyle(color: AppColors.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 2),
                Text(
                  'Last: ${c.lastAppliance} · ${_timeAgo(c.lastJobAt)}',
                  style: TextStyle(color: AppColors.textFaint, fontSize: 11.5),
                ),
                if (c.address.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.location_on_rounded,
                          color: AppColors.textFaint, size: 13),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          c.address,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: AppColors.textFaint, fontSize: 11.5),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (c.phone.isNotEmpty)
            Material(
              color: AppColors.primary.withValues(alpha: 0.12),
              shape: CircleBorder(
                  side: BorderSide(
                      color: AppColors.primary.withValues(alpha: 0.5))),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _call(c.phone),
                child: Padding(
                  padding: const EdgeInsets.all(9),
                  child: Icon(Icons.call_rounded,
                      size: 18, color: AppColors.primary),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ===========================================================================
// PROFILE TAB — gradient hero card, appearance, grouped account cards
// (same layout style as the user app's Profile screen)
// ===========================================================================
class _ProfileTab extends StatelessWidget {
  final String name;
  final String mobileNumber;
  final double rating;
  final String category;
  final VoidCallback onLogout;
  final VoidCallback onEditProfile;

  const _ProfileTab({
    required this.name,
    required this.mobileNumber,
    required this.rating,
    required this.category,
    required this.onLogout,
    required this.onEditProfile,
  });

  static const String _supportPhone = '1111111111';
  static const String _supportEmail = 'support@zhini.co.in';

  // -------------------------------------------------------------------------
  // ACTIONS
  // -------------------------------------------------------------------------
  Future<void> _launch(BuildContext context, Uri uri) async {
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the app')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the app')),
        );
      }
    }
  }

  void _showSupportSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Help & support',
                  style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text('How would you like to reach us?',
                  style: TextStyle(color: AppColors.textFaint, fontSize: 12)),
              const SizedBox(height: 16),
              _groupCard([
                _accountRow(
                  icon: Icons.call_rounded,
                  iconColor: AppColors.success,
                  title: 'Call us',
                  subtitle: _supportPhone,
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _launch(context, Uri(scheme: 'tel', path: _supportPhone));
                  },
                ),
                _accountRow(
                  icon: Icons.email_outlined,
                  iconColor: AppColors.primary,
                  title: 'Email us',
                  subtitle: _supportEmail,
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _launch(
                      context,
                      Uri.parse(
                          'mailto:$_supportEmail?subject=Support%20request'),
                    );
                  },
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // BUILD
  // -------------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeroCard(),

          const SizedBox(height: 24),
          _sectionHeader('APPEARANCE'),
          const SizedBox(height: 10),
          const ThemeModeToggle(),
          const SizedBox(height: 16),
          _sectionHeader('FONT SIZE'),
          const SizedBox(height: 10),
          _buildFontSizeSelector(),

          const SizedBox(height: 24),
          _sectionHeader('ACCOUNT'),
          const SizedBox(height: 10),
          _groupCard([
            _accountRow(
              icon: Icons.edit_outlined,
              iconColor: AppColors.primary,
              title: 'Edit profile',
              subtitle: 'Name, category and availability',
              onTap: onEditProfile,
            ),
          ]),

          const SizedBox(height: 24),
          _sectionHeader('SUPPORT'),
          const SizedBox(height: 10),
          _groupCard([
            _accountRow(
              icon: Icons.help_outline_rounded,
              iconColor: AppColors.primary,
              title: 'Help & support',
              subtitle: 'Call or email our team',
              onTap: () => _showSupportSheet(context),
            ),
          ]),

          const SizedBox(height: 24),
          _groupCard([
            _accountRow(
              icon: Icons.logout_rounded,
              iconColor: AppColors.danger,
              title: 'Sign out',
              titleColor: AppColors.danger,
              onTap: onLogout,
            ),
          ]),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // HERO CARD
  // -------------------------------------------------------------------------
  Widget _buildHeroCard() {
    final trimmed = name.trim();
    final hasName = trimmed.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, AppColors.primary.withValues(alpha: 0.7)],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.3),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('MY PROFILE',
                  style: TextStyle(
                      color: AppColors.onPrimary.withValues(alpha: 0.85),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.4)),
              const Spacer(),
              InkWell(
                onTap: onEditProfile,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.onPrimary.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.edit_outlined,
                          size: 13, color: AppColors.onPrimary),
                      const SizedBox(width: 5),
                      Text('Edit',
                          style: TextStyle(
                              color: AppColors.onPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.onPrimary.withValues(alpha: 0.3),
                ),
                child: CircleAvatar(
                  radius: 30,
                  backgroundColor: AppColors.onPrimary,
                  child: hasName
                      ? Text(trimmed[0].toUpperCase(),
                          style: TextStyle(
                              fontSize: 24,
                              color: AppColors.primary,
                              fontWeight: FontWeight.w800))
                      : Icon(Icons.person_rounded,
                          color: AppColors.primary, size: 28),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(hasName ? trimmed : 'Add your name',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: AppColors.onPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3)),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.phone_iphone_rounded,
                            size: 13,
                            color: AppColors.onPrimary.withValues(alpha: 0.8)),
                        const SizedBox(width: 4),
                        Text(mobileNumber,
                            style: TextStyle(
                                color:
                                    AppColors.onPrimary.withValues(alpha: 0.85),
                                fontSize: 13)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _heroChip(Icons.verified_rounded, 'Verified'),
              _heroChip(Icons.star_rounded, '$rating · $category'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroChip(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.onPrimary.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: AppColors.onPrimary),
          const SizedBox(width: 5),
          Text(text,
              style: TextStyle(
                  color: AppColors.onPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // FONT SIZE SELECTOR (same as user app)
  // -------------------------------------------------------------------------
  Widget _buildFontSizeSelector() {
    return ValueListenableBuilder<FontSizeOption>(
      valueListenable: TextScaleController.notifier,
      builder: (context, selected, _) {
        Widget chip(String label, FontSizeOption option) {
          final isSel = selected == option;
          return Expanded(
            child: GestureDetector(
              onTap: isSel ? null : () => TextScaleController.set(option),
              child: Container(
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: isSel ? AppColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSel ? AppColors.primary : AppColors.borderSubtle,
                  ),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color:
                        isSel ? AppColors.onPrimary : AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          );
        }

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: Row(
            children: [
              chip('Small', FontSizeOption.small),
              const SizedBox(width: 8),
              chip('Medium', FontSizeOption.normal),
              const SizedBox(width: 8),
              chip('Large', FontSizeOption.large),
            ],
          ),
        );
      },
    );
  }

  // -------------------------------------------------------------------------
  // SHARED UI HELPERS
  // -------------------------------------------------------------------------
  Widget _sectionHeader(String title, {Color? color}) {
    final c = color ?? AppColors.textMuted;
    return Row(
      children: [
        Container(
          width: 3,
          height: 12,
          decoration: BoxDecoration(
            color: color ?? AppColors.primary,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(title,
            style: TextStyle(
                color: c,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1)),
      ],
    );
  }

  // Rows inside one card with dividers between them.
  Widget _groupCard(List<Widget> rows) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (int i = 0; i < rows.length; i++) ...[
            rows[i],
            if (i != rows.length - 1)
              Divider(
                  height: 1,
                  indent: 62,
                  endIndent: 14,
                  color: AppColors.borderSubtle),
          ],
        ],
      ),
    );
  }

  Widget _accountRow({
    required IconData icon,
    required Color iconColor,
    required String title,
    String? subtitle,
    Color? titleColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: iconColor, size: 19),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          color: titleColor ?? AppColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle,
                        style: TextStyle(
                            color: AppColors.textMuted, fontSize: 12)),
                  ],
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded,
                color: AppColors.textFaint, size: 20),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// BOTTOM NAV BAR — Home / Jobs / Customers / Profile
// ===========================================================================
class _BottomNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const _BottomNavBar({required this.currentIndex, required this.onTap});

  @override
  Widget build(BuildContext context) {
    // Keep the nav bar readable when the user picks a large font size.
    final mq = MediaQuery.of(context);
    return MediaQuery(
      data: mq.copyWith(textScaler: mq.textScaler.clamp(maxScaleFactor: 1.1)),
      child: _buildBar(context),
    );
  }

  Widget _buildBar(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).padding.bottom > 0 ? 8 : 14, top: 10),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        border: Border(
            top: BorderSide(
                color: AppColors.textPrimary.withValues(alpha: 0.06))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _NavItem(
              icon: Icons.home_rounded,
              label: 'Home',
              index: 0,
              currentIndex: currentIndex,
              onTap: onTap),
          _NavItem(
              icon: Icons.work_rounded,
              label: 'Jobs',
              index: 1,
              currentIndex: currentIndex,
              onTap: onTap),
          _NavItem(
              icon: Icons.people_rounded,
              label: 'Customers',
              index: 2,
              currentIndex: currentIndex,
              onTap: onTap),
          _NavItem(
              icon: Icons.person_rounded,
              label: 'Profile',
              index: 3,
              currentIndex: currentIndex,
              onTap: onTap),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final int index;
  final int currentIndex;
  final ValueChanged<int> onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.index,
    required this.currentIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final selected = index == currentIndex;
    final color = selected ? AppColors.primary : AppColors.textFaint;
    return GestureDetector(
      onTap: () => onTap(index),
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 3),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color, fontSize: 10.5)),
          ],
        ),
      ),
    );
  }
}