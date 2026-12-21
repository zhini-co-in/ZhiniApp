// lib/main_shell.dart
import 'package:flutter/material.dart';
import 'home_tab.dart';
import 'devices_tab.dart';
import 'service_tab.dart';
import 'profile_tab.dart';
import 'scan_tab.dart';
import 'theme/app_theme.dart';
import 'theme/app_type.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'models/home_model.dart';
import 'theme/theme_controller.dart';
import 'update_service.dart';
import 'rental_screen.dart';

class MainShell extends StatefulWidget {
  final String mobileNumber;
  final String address;
  final String pincode;
  final String name;
  final String? homeId;

  const MainShell({
    super.key,
    required this.mobileNumber,
    required this.address,
    required this.pincode,
    this.name = '',
    this.homeId,
  });

  @override
  State<MainShell> createState() => _MainShellState();
}

class _Slot {
  static const home = 0;
  static const scan = 1;
  static const devices = 2;
  static const service = 3;
  static const profile = 4;
  static const rental = 5;
}

class _MainShellState extends State<MainShell> {
  final _homeTabKey = GlobalKey<HomeTabState>();
  final _serviceTabKey = GlobalKey<ServiceTabState>();
  late String _name = widget.name;
  int _currentIndex = _Slot.home;

  bool _hasHome = false;

  // Values used when ScanTab is opened.
  String? _scanHomeId;
  String _scanAddress = '';
  String _scanPincode = '';
  List<String>? _scanKnownRooms;

  // The home currently SELECTED inside HomeTab (kept in sync via
  // onSelectedHomeChanged). Used by the bottom-nav Scan button.
  String? _selectedHomeId;
  String _selectedAddress = '';
  String _selectedPincode = '';
  String? _newHomeIdToSelect;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) UpdateService.checkForUpdate(context);
  });
    _scanHomeId = widget.homeId;
    _scanAddress = widget.address;
    _scanPincode = widget.pincode;
    _scanKnownRooms = null;

    _selectedHomeId = widget.homeId;
    _selectedAddress = widget.address;
    _selectedPincode = widget.pincode;

    _hasHome = _hasRegisteredHomeInCache();
  }

  bool _hasRegisteredHomeInCache() {
    try {
      final box = Hive.box<HomeModel>('homes');
      return box.values.any((h) {
        final addr = h.toMap()['address']?.toString().trim().toLowerCase() ?? '';
        return addr.isNotEmpty && addr != 'default';
      });
    } catch (_) {
      return false;
    }
  }

  void _switchTab(int index) {
    if (!_hasHome && index == _Slot.devices) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add your home first.')),
      );
      return;
    }
    final switchingToHome = index == _Slot.home;
    setState(() => _currentIndex = index);

    if (switchingToHome) {
      final sel = _newHomeIdToSelect;
      _newHomeIdToSelect = null;
      _homeTabKey.currentState?.refresh(selectHomeId: sel);
    }
    if (index == _Slot.service) {
      _serviceTabKey.currentState?.refresh();
    }
  }

  void _onHomeStatusChanged(bool hasHome) {
    if (hasHome == _hasHome) return;
    setState(() {
      _hasHome = hasHome;
      if (!hasHome && _currentIndex == _Slot.devices) {
        _currentIndex = _Slot.home;
      }
    });
  }

  // HomeTab tells us which home is selected.
  void _onSelectedHomeChanged(String? homeId, String address, String pincode) {
    final changed = _selectedHomeId != homeId ||
        _selectedAddress != address ||
        _selectedPincode != pincode;
    _selectedHomeId = homeId;
    _selectedAddress = address;
    _selectedPincode = pincode;
    if (changed && mounted) setState(() {});
  }

  void _goToScan({
    String? homeId,
    required String address,
    required String pincode,
    List<String>? knownRooms,
  }) {
    debugPrint('📷 _goToScan homeId=$homeId address=$address pincode=$pincode');
    setState(() {
      _scanHomeId = homeId;
      _scanAddress = address;
      _scanPincode = pincode;
      _scanKnownRooms = knownRooms;
      _currentIndex = _Slot.scan;
    });
  }

  // Theme maarum bodhu (light/dark) full shell rebuild aagum.
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ThemeController.notifier,
      builder: (context, _, __) => _buildShell(context),
    );
  }

  Widget _buildShell(BuildContext context) {
    final homeTab = HomeTab(
      key: _homeTabKey,
      mobileNumber: widget.mobileNumber,
      address: widget.address,
      pincode: widget.pincode,
      name: _name,
      onNameChanged: (newName) => setState(() => _name = newName),
      onScanTap: _goToScan,
      onProfileTap: () => _switchTab(_Slot.profile),
      onHomeStatusChanged: _onHomeStatusChanged,
      onSelectedHomeChanged: _onSelectedHomeChanged,
      onOpenDevices: (_) => _switchTab(_Slot.devices),
      onOpenServices: () => _switchTab(_Slot.service),
    );

    final tabAddress =
        _selectedAddress.isNotEmpty ? _selectedAddress : widget.address;
    final tabPincode =
        _selectedPincode.isNotEmpty ? _selectedPincode : widget.pincode;

    final devicesTab = DevicesTab(
      mobileNumber: widget.mobileNumber,
      address: tabAddress,
      pincode: tabPincode,
      name: _name,
      homeId: _selectedHomeId,
      onScanTap: _goToScan,
    );

    final serviceTab = ServiceTab(
      key: _serviceTabKey,
      mobileNumber: widget.mobileNumber,
      address: tabAddress,
      pincode: tabPincode,
      name: _name,
      homeId: _selectedHomeId,
      onScanTap: _goToScan,
    );

    final profileTab = ProfileTab(
      mobileNumber: widget.mobileNumber,
      address: widget.address,
      pincode: widget.pincode,
      name: _name,
      selectedHomeId: _selectedHomeId,
      onScanTap: _goToScan,
      onNameChanged: (newName) => setState(() => _name = newName),
    );

final rentalTab = RentalScreen(
  location: tabAddress.isNotEmpty
      ? tabAddress.split(',').take(2).join(',').trim()
      : 'Your location',
  homeId: _selectedHomeId,
  mobileNumber: widget.mobileNumber,
);

    final scanSlot = _currentIndex == _Slot.scan
        ? ScanTab(
            key: ValueKey('scan_${_scanHomeId}_$_scanAddress'),
            mobileNumber: widget.mobileNumber,
            address: _scanAddress,
            pincode: _scanPincode,
            name: _name,
            homeId: _scanHomeId,
            onBack: () => _switchTab(_Slot.home),
            onHomeCreated: (newId) {
              // setState / _scanHomeId maathaadheenga. Maathina ScanTab key maari
              // rebuild aagi, save aagura nerathula state poiduum.
              _newHomeIdToSelect = newId;
            },
            initialRoom: null,
            lockRoom: false,
            knownRooms: _scanKnownRooms,
          )
        : const SizedBox.shrink();

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg,
      body: IndexedStack(
        // Theme maarina ella tab-um fresh-ah rebuild aagum.
        key: ValueKey('tabs_${ThemeController.isDark}'),
        index: _currentIndex,
        children: [
  homeTab,
  scanSlot,
  devicesTab,
  serviceTab,
  profileTab,
  rentalTab,
],
      ),
      bottomNavigationBar: KeyedSubtree(
        key: ValueKey('nav_${ThemeController.isDark}'),
        child: _buildBottomNavBar(),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────
  // BOTTOM NAV — outline icons, 24px icon, 12px label, 64px bar
  // ─────────────────────────────────────────────────────────────
  Widget _buildBottomNavBar() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        border: Border(top: BorderSide(color: AppColors.borderSubtle)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(
              MediaQuery.of(context).textScaler.scale(1.0).clamp(1.0, 1.16),
            ),
          ),
          child: SizedBox(
            height: 64,
            child: Row(
              children: [
                _navItem(icon: Icons.home_outlined, label: 'Home', slot: _Slot.home),
if (_hasHome)
  _navItem(icon: Icons.devices_other_outlined, label: 'Devices', slot: _Slot.devices),
_navItem(icon: Icons.storefront_outlined, label: 'Rental', slot: _Slot.rental),
_navItem(icon: Icons.work_outline_rounded, label: 'Services', slot: _Slot.service),
_navItem(icon: Icons.person_outline_rounded, label: 'Profile', slot: _Slot.profile),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Each tab takes equal width (Expanded) so icons are evenly aligned.
  Widget _navItem({required IconData icon, required String label, required int slot}) {
    final selected = _currentIndex == slot;
    final color = selected ? AppColors.primary : AppColors.textFaint;

    return Expanded(
      child: InkWell(
        onTap: () => _switchTab(slot),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 24, color: color),
            const SizedBox(height: AppSpace.xs),
            Text(
              label,
              maxLines: 1,
              style: (selected ? AppType.navActive : AppType.navInactive)
                  .copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }

  Widget _addDeviceButton() {
    return GestureDetector(
      onTap: () => _goToScan(
        homeId: _selectedHomeId ?? widget.homeId,
        address: _selectedAddress.isNotEmpty ? _selectedAddress : widget.address,
        pincode: _selectedPincode.isNotEmpty ? _selectedPincode : widget.pincode,
      ),
      child: SizedBox(
        width: 64,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Icon(Icons.add_rounded, color: AppColors.onPrimary, size: 26),
            ),
            const SizedBox(height: 2),
            Text(
              'Add Device',
              style: TextStyle(
                fontSize: 9.5,
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}