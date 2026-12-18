import 'package:flutter/material.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';
import 'service_ticket_card.dart';
import 'services/ticket_service.dart';
import 'billing_screen.dart';
import 'utils/whatsapp_share.dart';
import 'utils/manual_ticket_store.dart';
import 'utils/map_launcher.dart';

// ===========================================================================
// LOCAL (UI-ONLY) STAGE MODEL
// ===========================================================================
//
//   LocalStage           │ Backend call (newStatus)   │ WhatsApp
//   ───────────────────────────────────────────────────────────────
//   accepted              │ (none — already ACCEPTED)  │ backend (on accept)
//   reached                │ REACHED (notify-only)      │ backend
//   onSite                  │ IN_PROGRESS                │ Flutter
//   productTaken             │ IN_PROGRESS                │ Flutter
//   productInProgress          │ IN_PROGRESS                │ none
//   waitingForParts              │ WAITING_FOR_PARTS          │ backend
//   completed                     │ COMPLETED                  │ backend

enum LocalStage {
  accepted,
  reached,
  onSite,
  productTaken,
  productInProgress,
  waitingForParts,
  completed,
}

class _BackendStatus {
  static const reached = 'REACHED';
  static const inProgress = 'IN_PROGRESS';
  static const waitingForParts = 'WAITING_FOR_PARTS';
  static const completed = 'COMPLETED';
}

extension on LocalStage {
  String? get backendStatus {
    switch (this) {
      case LocalStage.reached:
        return null; // _goToStage la special-case (notify-only) handle aagudhu
      case LocalStage.onSite:
      case LocalStage.productTaken:
      case LocalStage.productInProgress:
        return _BackendStatus.inProgress;
      case LocalStage.waitingForParts:
        return _BackendStatus.waitingForParts;
      case LocalStage.completed:
        return _BackendStatus.completed;
      case LocalStage.accepted:
        return null;
    }
  }

  /// Which of the 4 timeline dots this stage lights up (0-3).
  int get timelineIndex {
    switch (this) {
      case LocalStage.accepted:
        return 0;
      case LocalStage.reached:
        return 1;
      case LocalStage.onSite:
      case LocalStage.productTaken:
      case LocalStage.productInProgress:
      case LocalStage.waitingForParts:
        return 2;
      case LocalStage.completed:
        return 3;
    }
  }
}

class JobDetailScreen extends StatefulWidget {
  final ServiceTicket ticket;
  const JobDetailScreen({super.key, required this.ticket});

  @override
  State<JobDetailScreen> createState() => _JobDetailScreenState();
}

class _JobDetailScreenState extends State<JobDetailScreen> {
  late LocalStage _stage;
  DateTime? _handoverTime;
  bool _updating = false;

  static Color get _bg => AppColors.scaffoldBg;
  static Color get _card => AppColors.cardBg;
  static const _accent = Color(0xFF2E7DFF);
  static const _amber = Color(0xFFFFB020);
  static const _green = Color(0xFF35D48A);

  @override
  void initState() {
    super.initState();
    _stage = _resumeLocalStageFromBackend(widget.ticket.status);
  }

  /// Best-effort guess of where the provider left off, based only on
  /// the coarse backend status (since finer detail isn't persisted).
  LocalStage _resumeLocalStageFromBackend(String backendStatus) {
    switch (backendStatus.toUpperCase()) {
      case _BackendStatus.reached:
        return LocalStage.reached;
      case _BackendStatus.inProgress:
        return LocalStage.productInProgress;
      case _BackendStatus.waitingForParts:
        return LocalStage.waitingForParts;
      case _BackendStatus.completed:
        return LocalStage.completed;
      default:
        return LocalStage.accepted;
    }
  }

  Future<void> _goToStage(LocalStage newStage, {DateTime? handoverTime}) async {
    if (_updating) return;

    // Same stage-ah thirumba tap panna duplicate call venaam
    // (handover time maathura case thavira).
    if (newStage == _stage && handoverTime == null) return;

    // REACHED: backend call notification ku mattum. Fail aanalum UI rollback aagaadhu.
    if (newStage == LocalStage.reached) {
      setState(() => _stage = LocalStage.reached);
      try {
        await TicketService.updateTicketStatus(
          ticketId: widget.ticket.id,
          newStatus: _BackendStatus.reached,
        );
      } catch (e) {
        debugPrint('REACHED notify failed (ignored): $e');
      }
      return;
    }

    final backendStatus = newStage.backendStatus;
    final previousStage = _stage;

    // Local-only transition (backend call illa)
    if (backendStatus == null) {
      setState(() {
        _stage = newStage;
        if (handoverTime != null) _handoverTime = handoverTime;
      });
      return;
    }

    setState(() {
      _updating = true;
      _stage = newStage;
      if (handoverTime != null) _handoverTime = handoverTime;
    });

    try {
      await TicketService.updateTicketStatus(
        ticketId: widget.ticket.id,
        newStatus: backendStatus,
      );

      // Backend la illaadha 2 message mattum Flutter la anupurom.
      // (Handover time mattum maathumbodhu thirumba anuppa vendaam.)
      if (previousStage != newStage &&
          (newStage == LocalStage.onSite ||
              newStage == LocalStage.productTaken)) {
        await _maybeSendWhatsApp(newStage);
      }

      if (newStage == LocalStage.completed && mounted) {
        Navigator.pop(context, 'COMPLETED');
        return;
      }
    } catch (e) {
      debugPrint('❌ Status update failed ($backendStatus): $e');
      if (mounted) {
        setState(() => _stage = previousStage); // rollback
        final reason = e.toString().replaceFirst('Exception: ', '');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: _card,
            content: Text('Could not update status: $reason',
                style: TextStyle(color: AppColors.textPrimary)),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  /// Only for messages the backend does NOT send (onSite, productTaken).
  /// reached / waitingForParts / completed -> backend anuppum.
  Future<void> _maybeSendWhatsApp(LocalStage stage) async {
    final isManual = widget.ticket.source == 'MANUAL' ||
        await ManualTicketStore.isManual(widget.ticket.id);
    if (!isManual) return;
    if (widget.ticket.customerPhone.isEmpty) return;

    String? message;
    switch (stage) {
      case LocalStage.onSite:
        message = "Hi ${widget.ticket.customerName}, your technician is now "
            "*servicing* your ${widget.ticket.appliance} on-site (Ticket ${widget.ticket.id}). 🔧";
        break;
      case LocalStage.productTaken:
        message = "Hi ${widget.ticket.customerName}, your ${widget.ticket.appliance} has been "
            "*picked up* for repair (Ticket ${widget.ticket.id}). We'll keep you updated. 📦";
        break;
      default:
        return;
    }

    await shareViaWhatsApp(phone: widget.ticket.customerPhone, message: message);
  }

  // -------------------------------------------------------------------
  // Google Maps directions
  // -------------------------------------------------------------------
  Future<void> _openMap() async {
    final t = widget.ticket;
    final destination = (t.lat != null && t.lng != null)
        ? '${t.lat},${t.lng}'
        : t.address;
    debugPrint('🗺️ Directions: lat=${t.lat}, lng=${t.lng} -> $destination');

    bool ok = false;
    try {
      ok = await openDirections(destination: destination);
    } catch (e) {
      debugPrint('Maps open failed: $e');
    }
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open Maps')),
      );
    }
  }

  Widget _buildDirectionsButton() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _openMap,
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: _accent.withValues(alpha: 0.6)),
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
          ),
          icon: const Icon(Icons.directions_rounded, color: _accent, size: 18),
          label: const Text('Get Directions',
              style: TextStyle(
                  color: _accent, fontSize: 14, fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }

  /// Date/time picker theme — app la light/dark ku match aagum.
  ThemeData _pickerTheme() {
    final dark = ThemeController.isDark;
    return dark
        ? ThemeData.dark().copyWith(
            colorScheme: const ColorScheme.dark(
                primary: _accent, surface: Color(0xFF0F2038)),
          )
        : ThemeData.light().copyWith(
            colorScheme: const ColorScheme.light(primary: _accent),
          );
  }

  Future<void> _pickHandoverTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 60)),
      builder: (context, child) => Theme(data: _pickerTheme(), child: child!),
    );
    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
      builder: (context, child) => Theme(data: _pickerTheme(), child: child!),
    );
    if (time == null || !mounted) return;

    final combined =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    await _goToStage(LocalStage.productTaken, handoverTime: combined);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        title: Text(widget.ticket.customerName,
            style: TextStyle(color: AppColors.textPrimary, fontSize: 17)),
      ),
      body: SafeArea(
        child: Column(
          children: [
            _buildTicketSummary(),
            _buildTimeline(),
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: _buildStageContent(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------------
  // Ticket summary strip
  // -------------------------------------------------------------------
  Widget _buildTicketSummary() {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _accent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.build_circle_rounded,
                color: _accent, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.ticket.appliance,
                    style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(widget.ticket.issue,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------
  // 4-stage horizontal timeline: Accepted → Reached → Working → Done
  // -------------------------------------------------------------------
  Widget _buildTimeline() {
    final stage = _stage.timelineIndex;
    final labels = const ['Accepted', 'Reached', 'Working', 'Done'];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: List.generate(labels.length * 2 - 1, (i) {
          if (i.isOdd) {
            final leftStage = i ~/ 2;
            final filled = leftStage < stage;
            return Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                color: filled ? _green : AppColors.borderSubtle,
              ),
            );
          }
          final dotIndex = i ~/ 2;
          final isDone = dotIndex < stage;
          final isCurrent = dotIndex == stage;
          return Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: isCurrent ? 16 : 12,
                height: isCurrent ? 16 : 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDone ? _green : (isCurrent ? _accent : _card),
                  border: Border.all(
                    color: isDone
                        ? _green
                        : (isCurrent ? _accent : AppColors.textDisabled),
                    width: 2,
                  ),
                ),
                child: isDone
                    ? Icon(Icons.check, size: 8, color: AppColors.onPrimary)
                    : null,
              ),
              const SizedBox(height: 6),
              Text(
                labels[dotIndex],
                style: TextStyle(
                  color: isCurrent ? AppColors.textPrimary : AppColors.textFaint,
                  fontSize: 10.5,
                  fontWeight: isCurrent ? FontWeight.w700 : FontWeight.normal,
                ),
              ),
            ],
          );
        }),
      ),
    );
  }

  // -------------------------------------------------------------------
  // Stage-specific content + actions
  // -------------------------------------------------------------------
  Widget _buildStageContent() {
    switch (_stage) {
      case LocalStage.accepted:
        return _actionScreen(
          key: 'accepted',
          icon: Icons.directions_rounded,
          iconColor: _accent,
          title: 'On your way?',
          subtitle: 'Tap once you\'ve reached the customer\'s location.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildDirectionsButton(),
              _primaryButton(
                'Reached',
                icon: Icons.location_on_rounded,
                onTap: () => _goToStage(LocalStage.reached),
              ),
            ],
          ),
        );

      case LocalStage.reached:
        return _actionScreen(
          key: 'reached',
          icon: Icons.handshake_rounded,
          iconColor: _accent,
          title: 'How will you handle this?',
          subtitle:
              'Choose whether you\'ll fix it on the spot or take the product with you.',
          child: Column(
            children: [
              _optionCard(
                icon: Icons.home_repair_service_rounded,
                color: _green,
                title: 'Service here',
                subtitle: 'Fix the appliance on-site, at the customer\'s place',
                onTap: () => _goToStage(LocalStage.onSite),
              ),
              const SizedBox(height: 12),
              _optionCard(
                icon: Icons.local_shipping_rounded,
                color: _amber,
                title: 'Taking product',
                subtitle: 'Pick it up for repair — set a handover date & time',
                onTap: _pickHandoverTime,
              ),
            ],
          ),
        );

      case LocalStage.onSite:
        return _actionScreen(
          key: 'onsite',
          icon: Icons.build_rounded,
          iconColor: _green,
          title: 'Servicing on-site',
          subtitle: 'Mark this job complete once the repair is done.',
          child: _primaryButton(
            'Complete',
            icon: Icons.check_circle_rounded,
            color: _green,
            onTap: _confirmComplete,
          ),
        );

      case LocalStage.productTaken:
      case LocalStage.productInProgress:
      case LocalStage.waitingForParts:
        return _productTakenScreen(key: 'product');

      case LocalStage.completed:
        return _actionScreen(
          key: 'completed',
          icon: Icons.verified_rounded,
          iconColor: _green,
          title: 'Job completed',
          subtitle: 'Nice work — this job is closed.',
          child: const SizedBox.shrink(),
        );
    }
  }

  Widget _productTakenScreen({required String key}) {
    return Container(
      key: ValueKey(key),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _iconHeader(
            icon: Icons.inventory_2_rounded,
            iconColor: _amber,
            title: 'Product with you',
            subtitle: 'Track repair progress until it\'s ready for handover.',
          ),
          if (_handoverTime != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Row(
                children: [
                  const Icon(Icons.event_available_rounded,
                      color: _amber, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Handover: ${_formatDateTime(_handoverTime!)}',
                      style: TextStyle(
                          color: AppColors.textSecondary, fontSize: 12.5),
                    ),
                  ),
                  TextButton(
                    onPressed: _pickHandoverTime,
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    child: const Text('Change',
                        style: TextStyle(color: _accent, fontSize: 12)),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          Text('Current progress',
              style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _toggleChip(
                  label: 'Work in progress',
                  icon: Icons.autorenew_rounded,
                  color: _accent,
                  selected: _stage == LocalStage.productInProgress ||
                      _stage == LocalStage.productTaken,
                  onTap: () => _goToStage(LocalStage.productInProgress),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _toggleChip(
                  label: 'Waiting for parts',
                  icon: Icons.hourglass_bottom_rounded,
                  color: _amber,
                  selected: _stage == LocalStage.waitingForParts,
                  onTap: () => _goToStage(LocalStage.waitingForParts),
                ),
              ),
            ],
          ),
          const SizedBox(height: 28),
          _primaryButton(
            'Complete',
            icon: Icons.check_circle_rounded,
            color: _green,
            onTap: _confirmComplete,
          ),
        ],
      ),
    );
  }

  Future<void> _confirmComplete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Mark as complete?',
            style: TextStyle(color: AppColors.textPrimary)),
        content: Text(
          'This will close the job as completed. Make sure the work is fully done.',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: TextStyle(color: AppColors.textMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Complete', style: TextStyle(color: _green)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    // Bill raise + payment collection happens here. BillingScreen itself
    // calls TicketService.addTicketBilling() and updateTicketStatus()
    // and pops with 'COMPLETED' once both succeed.
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => BillingScreen(
          ticketId: widget.ticket.id,
          ticketMongoId: widget.ticket.mongoId ?? '',
          customerName: widget.ticket.customerName,
          appliance: widget.ticket.appliance,
        ),
      ),
    );

    if (result == 'COMPLETED' && mounted) {
      setState(() => _stage = LocalStage.completed);
      // COMPLETED WhatsApp backend anuppum — inga anupna double aagum.
      Navigator.pop(context, 'COMPLETED');
    }
  }

  // -------------------------------------------------------------------
  // Reusable pieces
  // -------------------------------------------------------------------
  Widget _actionScreen({
    required String key,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required Widget child,
  }) {
    return Container(
      key: ValueKey(key),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _iconHeader(
              icon: icon,
              iconColor: iconColor,
              title: title,
              subtitle: subtitle),
          const SizedBox(height: 28),
          child,
        ],
      ),
    );
  }

  Widget _iconHeader({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(icon, color: iconColor, size: 26),
        ),
        const SizedBox(height: 14),
        Text(title,
            style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(subtitle,
            style: TextStyle(
                color: AppColors.textMuted, fontSize: 12.5, height: 1.4)),
      ],
    );
  }

  Widget _optionCard({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: _card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _updating ? null : onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Text(subtitle,
                        style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11.5,
                            height: 1.3)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: AppColors.textDisabled),
            ],
          ),
        ),
      ),
    );
  }

  Widget _toggleChip({
    required String label,
    required IconData icon,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? color.withValues(alpha: 0.15) : _card,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _updating ? null : onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: selected ? color : AppColors.borderSubtle,
                width: selected ? 1.4 : 1),
          ),
          child: Column(
            children: [
              Icon(icon,
                  color: selected ? color : AppColors.textFaint, size: 20),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: selected ? color : AppColors.textMuted,
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _primaryButton(
    String label, {
    required IconData icon,
    Color color = _accent,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: _updating ? null : onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          disabledBackgroundColor: color.withValues(alpha: 0.3),
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          elevation: 0,
        ),
        icon: _updating
            ? SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                    color: AppColors.onPrimary, strokeWidth: 2),
              )
            : Icon(icon, color: AppColors.onPrimary, size: 18),
        label: Text(label,
            style: TextStyle(
                color: AppColors.onPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w600)),
      ),
    );
  }

  String _formatDateTime(DateTime dt) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    final minute = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]}, $hour12:$minute $ampm';
  }
}