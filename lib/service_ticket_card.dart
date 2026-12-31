// lib/service_ticket_card.dart
//
// Incoming appliance-repair "ticket" cards for the Service Provider
// Dashboard. Tickets are fetched live from the backend (wekan-services).

import 'package:flutter/material.dart';
import 'theme/app_theme.dart';
import 'job_detail_screen.dart';
import 'services/ticket_service.dart';
import 'utils/whatsapp_share.dart';
import 'utils/manual_ticket_store.dart';
import 'widgets/rating_sheet.dart';

// ---------------------------------------------------------------------
// MODEL
// ---------------------------------------------------------------------
enum TicketUrgency { high, medium, low }

class ServiceTicket {
  final String id;
  final String? mongoId;
  final String customerName;
  final String customerPhone;
  final String appliance;
  final String issue;
  final String address;
  final double distanceKm;
  final TicketUrgency urgency;
  final DateTime postedAt;
  final String status;
  final String source; // "manual" or "app"
  final double? lat;
  final double? lng;

  ServiceTicket({
    required this.id,
    this.mongoId,
    required this.customerName,
    required this.customerPhone,
    required this.appliance,
    required this.issue,
    required this.address,
    required this.distanceKm,
    required this.urgency,
    required this.postedAt,
    this.status = 'NEW',
    this.source = 'app',
    this.lat,
    this.lng,
  });

  ServiceTicket copyWith({String? status}) {
    return ServiceTicket(
      id: id,
      mongoId: mongoId,
      customerName: customerName,
      customerPhone: customerPhone,
      appliance: appliance,
      issue: issue,
      address: address,
      distanceKm: distanceKm,
      urgency: urgency,
      postedAt: postedAt,
      status: status ?? this.status,
      source: source,
      lat: lat,
      lng: lng,
    );
  }
}

// ---------------------------------------------------------------------
// REJECT REASON SHEET
// Own StatefulWidget so the TextEditingController is disposed safely
// (after the sheet's close animation finishes).
// Pops the chosen reason (String) or null if the provider goes back.
// ---------------------------------------------------------------------
class _RejectReasonSheet extends StatefulWidget {
  final String customerName;

  const _RejectReasonSheet({required this.customerName});

  @override
  State<_RejectReasonSheet> createState() => _RejectReasonSheetState();
}

class _RejectReasonSheetState extends State<_RejectReasonSheet> {
  static const _reasons = [
    'Too far from my location',
    'Not available at that time',
    'I don\'t service this appliance',
    'Spare parts not available',
    'Other',
  ];

  String? _selected;
  final TextEditingController _otherCtrl = TextEditingController();

  @override
  void dispose() {
    _otherCtrl.dispose();
    super.dispose();
  }

  bool get _isOther => _selected == 'Other';

  bool get _canSubmit =>
      _selected != null && (!_isOther || _otherCtrl.text.trim().isNotEmpty);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Why are you declining?',
                style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text('${widget.customerName} will be notified',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _reasons.map((r) {
                final sel = _selected == r;
                return ChoiceChip(
                  label: Text(r),
                  selected: sel,
                  onSelected: (_) => setState(() => _selected = r),
                  selectedColor: AppColors.primary,
                  backgroundColor: AppColors.cardBgAlt,
                  labelStyle: TextStyle(
                      color: sel ? AppColors.onPrimary : AppColors.textSecondary,
                      fontSize: 12.5),
                );
              }).toList(),
            ),
            if (_isOther) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _otherCtrl,
                maxLines: 2,
                maxLength: 150,
                onChanged: (_) => setState(() {}),
                style: TextStyle(color: AppColors.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Type your reason',
                  hintStyle: TextStyle(color: AppColors.textDisabled),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context), // returns null
                    child: Text('Back',
                        style: TextStyle(color: AppColors.textSecondary)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _canSubmit
                        ? () => Navigator.pop(
                            context, _isOther ? _otherCtrl.text.trim() : _selected)
                        : null,
                    style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.danger),
                    child: const Text('Decline'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------
// SECTION WIDGET — "New requests" + "In progress" lists
// ---------------------------------------------------------------------
class IncomingTicketsSection extends StatefulWidget {
  final bool isAvailable;
  final String providerMobile;

  const IncomingTicketsSection({
    super.key,
    required this.isAvailable,
    required this.providerMobile,
  });

  @override
  State<IncomingTicketsSection> createState() => _IncomingTicketsSectionState();
}

class _IncomingTicketsSectionState extends State<IncomingTicketsSection> {
  List<ServiceTicket> _newTickets = [];
  List<ServiceTicket> _acceptedTickets = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadTickets();
  }

  Future<void> _loadTickets() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final tickets =
          await TicketService.fetchProviderTickets(widget.providerMobile);
      if (!mounted) return;
      setState(() {
        _newTickets = tickets.where((t) => t.status == 'NEW').toList();
        // Anything still "in flight" (accepted, actively being worked,
        // or waiting on parts) stays visible under "In progress" here.
        // COMPLETED / REJECTED tickets drop off this list — they show
        // up in the Jobs tab instead.
        _acceptedTickets = tickets
            .where((t) =>
                t.status == 'ACCEPTED' ||
                t.status == 'IN_PROGRESS' ||
                t.status == 'WAITING_FOR_PARTS')
            .toList();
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

  /// Shows the reason sheet. Returns the reason, or null if dismissed.
  Future<String?> _askRejectReason(ServiceTicket ticket) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true, // sheet rises above the keyboard
      backgroundColor: AppColors.cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _RejectReasonSheet(customerName: ticket.customerName),
    );
  }

  Future<void> _respond(ServiceTicket ticket, bool accepted) async {
    // Decline -> ask for a reason first. Dismissed sheet = do nothing,
    // the card stays exactly where it is.
    String? reason;
    if (!accepted) {
      reason = await _askRejectReason(ticket);
      if (reason == null || !mounted) return;
    }

    // Optimistic update — card moves immediately.
    setState(() {
      _newTickets.removeWhere((t) => t.id == ticket.id);
      if (accepted) {
        _acceptedTickets.add(ticket.copyWith(status: 'ACCEPTED'));
      }
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.cardBgAlt,
        content: Text(
          accepted
              ? 'Accepted ${ticket.customerName}\'s ${ticket.appliance} request ✅'
              : 'Declined ${ticket.customerName}\'s request',
          style: TextStyle(color: AppColors.textPrimary),
        ),
        duration: const Duration(seconds: 2),
      ),
    );

    try {
      await TicketService.respondToTicket(
        ticketId: ticket.id,
        accepted: accepted,
        reason: reason,
      );
      debugPrint(
          '🎫 respondToTicket finished for ${ticket.id}, accepted=$accepted, reason=$reason');

      if (accepted) {
        final isManual = await ManualTicketStore.isManual(ticket.id);
        if (isManual) {
          await shareViaWhatsApp(
            phone: ticket.customerPhone,
            message:
                'Hi ${ticket.customerName}, your ${ticket.appliance} service request '
                '(Ticket ${ticket.id}) has been accepted ✅. We\'ll be in touch soon!',
          );
        }
      }
    } catch (e) {
      debugPrint('⚠️ respondToTicket failed: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.cardBgAlt,
          content: Text(
            'Couldn\'t update the ticket. Please try again.',
            style: TextStyle(color: AppColors.textPrimary),
          ),
          duration: const Duration(seconds: 3),
        ),
      );
      _loadTickets(); // sync back with backend state
    }
  }

  Future<void> _startJob(ServiceTicket ticket) async {
    // JobDetailScreen updates the backend status itself as the provider
    // moves through Reached → on-site/product-taken → working/waiting
    // → complete. It only pops a value when the job is fully COMPLETED;
    // any other exit (back button mid-flow) pops null.
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => JobDetailScreen(ticket: ticket)),
    );

    if (!mounted) return;

    if (result == 'COMPLETED') {
      // Job is done — drop it from "In progress" here. It now shows
      // up under the Jobs tab's Completed filter (fetched from backend).
      setState(() {
        _acceptedTickets.removeWhere((t) => t.id == ticket.id);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.cardBgAlt,
          content: Text(
            '${ticket.customerName}\'s job marked as completed ✅',
            style: TextStyle(color: AppColors.textPrimary),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
      // Job complete aana mattum rating kekkum
      await showRatingSheet(context,
          ticketId: ticket.id,
          reviewedBy: 'PROVIDER',
          title: 'Rate ${ticket.customerName}');
    } else {
      // Provider may have moved it to IN_PROGRESS / WAITING_FOR_PARTS
      // without fully completing — refresh from backend to reflect the
      // real current status instead of guessing locally.
      _loadTickets();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 36),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: Center(
          child: CircularProgressIndicator(
              color: AppColors.primary, strokeWidth: 2),
        ),
      );
    }

    if (_error != null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
        ),
        child: Column(
          children: [
            Icon(Icons.error_outline_rounded,
                color: AppColors.danger, size: 28),
            const SizedBox(height: 8),
            Text('Couldn\'t load requests',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            const SizedBox(height: 4),
            Text(_error!,
                textAlign: TextAlign.center,
                style:
                    TextStyle(color: AppColors.textDisabled, fontSize: 10.5)),
            const SizedBox(height: 10),
            TextButton(
              onPressed: _loadTickets,
              child: Text('Retry', style: TextStyle(color: AppColors.primary)),
            ),
          ],
        ),
      );
    }

    // Toggle OFF -> New requests only
    // Toggle ON  -> New requests + In progress
    final showAccepted = widget.isAvailable && _acceptedTickets.isNotEmpty;

    if (_newTickets.isEmpty && !showAccepted) {
      return _emptyState();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_newTickets.isNotEmpty)
          _ticketList(_newTickets, isInProgress: false),
        if (showAccepted) ...[
          const SizedBox(height: 20),
          Text('In progress',
              style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          _ticketList(_acceptedTickets, isInProgress: true),
        ],
        if (_newTickets.isEmpty) ...[
          const SizedBox(height: 12),
          _emptyState(),
        ],
      ],
    );
  }

  Widget _ticketList(List<ServiceTicket> list, {required bool isInProgress}) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final ticket = list[index];
          return TweenAnimationBuilder<double>(
            key: ValueKey(ticket.id),
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 300),
            builder: (context, value, child) => Opacity(
              opacity: value,
              child: Transform.translate(
                  offset: Offset(0, (1 - value) * 12), child: child),
            ),
            child: TicketCard(
              ticket: ticket,
              isInProgress: isInProgress,
              onAccept: () => _respond(ticket, true),
              onReject: () => _respond(ticket, false),
              onStart: () => _startJob(ticket),
            ),
          );
        },
      ),
    );
  }

  Widget _emptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 36),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        children: [
          Icon(Icons.inbox_rounded,
              color: AppColors.textPrimary.withValues(alpha: 0.2), size: 34),
          const SizedBox(height: 10),
          Text('No requests right now',
              style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
          const SizedBox(height: 2),
          Text('New tickets will show up here',
              style: TextStyle(color: AppColors.textDisabled, fontSize: 11)),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------
// TICKET CARD
// ---------------------------------------------------------------------
class TicketCard extends StatelessWidget {
  final ServiceTicket ticket;
  final bool isInProgress;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final VoidCallback onStart;

  const TicketCard({
    super.key,
    required this.ticket,
    this.isInProgress = false,
    required this.onAccept,
    required this.onReject,
    required this.onStart,
  });

  static const Map<String, IconData> _applianceIcons = {
    'fridge': Icons.kitchen_rounded,
    'refrigerator': Icons.kitchen_rounded,
    'washing machine': Icons.local_laundry_service_rounded,
    'ac': Icons.ac_unit_rounded,
    'geyser': Icons.hot_tub_rounded,
    'mixer grinder': Icons.blender_rounded,
    'mixer': Icons.blender_rounded,
    'tv': Icons.tv_rounded,
    'router': Icons.router_rounded,
    'laptop': Icons.laptop_rounded,
  };

  IconData get _icon {
    final key = ticket.appliance.toLowerCase();
    for (final e in _applianceIcons.entries) {
      if (key.contains(e.key)) return e.value;
    }
    return Icons.build_circle_rounded;
  }

  (Color, String) get _urgencyMeta {
    switch (ticket.urgency) {
      case TicketUrgency.high:
        return (AppColors.danger, 'Urgent');
      case TicketUrgency.medium:
        return (AppColors.warning, 'Moderate');
      case TicketUrgency.low:
        return (AppColors.success, 'Low priority');
    }
  }

  String get _timeAgo {
    final diff = DateTime.now().difference(ticket.postedAt);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  String get _statusLabel {
    switch (ticket.status) {
      case 'IN_PROGRESS':
        return 'IN PROGRESS';
      case 'WAITING_FOR_PARTS':
        return 'WAITING FOR PARTS';
      default:
        return 'ACCEPTED';
    }
  }

  Color get _statusColor {
    switch (ticket.status) {
      case 'IN_PROGRESS':
        return AppColors.success;
      case 'WAITING_FOR_PARTS':
        return AppColors.warning;
      default:
        return AppColors.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final (urgencyColor, urgencyLabel) = _urgencyMeta;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderSubtle),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.25),
              blurRadius: 10,
              offset: const Offset(0, 4)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: urgencyColor),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(_icon, color: AppColors.primary, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(ticket.appliance,
                                  style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700)),
                              const SizedBox(height: 2),
                              Text(ticket.customerName,
                                  style: TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 12)),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: urgencyColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                    color: urgencyColor.withValues(alpha: 0.5)),
                              ),
                              child: Text(urgencyLabel,
                                  style: TextStyle(
                                      color: urgencyColor,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700)),
                            ),
                            const SizedBox(height: 6),
                            Text(_timeAgo,
                                style: TextStyle(
                                    color: AppColors.textDisabled,
                                    fontSize: 10)),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(ticket.issue,
                        style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12.5,
                            height: 1.35)),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(Icons.location_on_rounded,
                            color: AppColors.textFaint, size: 14),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            ticket.address,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: AppColors.textFaint, fontSize: 11.5),
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (ticket.distanceKm > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color:
                                  AppColors.textPrimary.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '${ticket.distanceKm.toStringAsFixed(1)} km',
                              style: TextStyle(
                                  color: AppColors.textMuted, fontSize: 10.5),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (isInProgress) ...[
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: _statusColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                  color: _statusColor.withValues(alpha: 0.5)),
                            ),
                            child: Text(
                              _statusLabel,
                              style: TextStyle(
                                  color: _statusColor,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: onStart,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                            elevation: 0,
                          ),
                          icon: Icon(Icons.play_arrow_rounded,
                              size: 18, color: AppColors.textPrimary),
                          label: Text(
                            ticket.status == 'ACCEPTED' ? 'Start' : 'Open job',
                            style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ] else ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          _CircleActionButton(
                              icon: Icons.close_rounded,
                              color: AppColors.danger,
                              onTap: onReject),
                          const SizedBox(width: 12),
                          _CircleActionButton(
                              icon: Icons.check_rounded,
                              color: AppColors.primary,
                              onTap: onAccept,
                              filled: true),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------
// Small round icon-only action button used for Accept / Reject.
// ---------------------------------------------------------------------
class _CircleActionButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool filled;

  const _CircleActionButton({
    required this.icon,
    required this.color,
    required this.onTap,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: filled ? color : color.withValues(alpha: 0.12),
      shape: CircleBorder(
          side: BorderSide(color: color.withValues(alpha: filled ? 0 : 0.5))),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(icon,
              size: 20, color: filled ? AppColors.textPrimary : color),
        ),
      ),
    );
  }
}