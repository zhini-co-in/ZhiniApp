import 'dart:convert';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;
import '../constants/api_config.dart';
import '../service_ticket_card.dart';
import 'api_client.dart';

class TicketService {
  /// JSON + ngrok + x-auth-token / x-device-id (ApiClient la irundhu)
  static Future<Map<String, String>> _headers() async => {
        'Content-Type': 'application/json',
        'ngrok-skip-browser-warning': 'true',
        ...await ApiClient.authHeaders(),
      };

  static Future<List<ServiceTicket>> fetchProviderTickets(
      String providerMobile) async {
    final uri = Uri.parse(ApiConfig.providerTicketsUrl);
    debugPrint('🎫 Fetching tickets: $uri for $providerMobile');

    final response = await http.post(
      uri,
      headers: await _headers(),
      body: jsonEncode({'providerMobile': providerMobile}),
    );
    debugPrint('🎫 Ticket response: ${response.statusCode} ${response.body}');

    if (response.statusCode != 200) {
      throw Exception('Failed to load tickets (${response.statusCode})');
    }

    final Map<String, dynamic> body = jsonDecode(response.body);
    if (body['success'] != true) {
      throw Exception(body['message']?.toString() ?? 'Failed to load tickets');
    }

    final List<dynamic> data = body['data'] ?? [];
    return data
        .whereType<Map<String, dynamic>>()
        .map((json) => _mapToTicket(json))
        .toList();
  }

  /// Manually create a ticket (walk-in / phone-in customer request).
  /// The `source: 'MANUAL'` flag is what tells the backend to send WhatsApp
  /// updates for this ticket's lifecycle — normal/automatic tickets never
  /// set this, so they stay silent exactly as before.
  static Future<String> createManualTicket({
    required String customerName,
    required String customerPhone,
    required String address,
    required String description,
    required String providerMobile,
  }) async {
    final uri = Uri.parse(ApiConfig.createServiceTicketUrl);
    final response = await http.post(
      uri,
      headers: await _headers(),
      body: jsonEncode({
        'customerName': customerName,
        'cust_number': customerPhone,
        'address': address,
        'description': description,
        'providerMobile': providerMobile,
        'source': 'MANUAL',
      }),
    );

    final decoded = jsonDecode(response.body);
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(
          decoded['message']?.toString() ?? 'Failed to create ticket');
    }

    final data = decoded['data'] as Map<String, dynamic>?;
    return (data?['ticketId'] ?? data?['_id'] ?? '').toString();
  }

  /// Accept  -> PUT ticketRespondUrl with newStatus 'ACCEPTED'
  /// Decline -> POST rejectTicketUrl (rejectServiceTicket on the backend),
  ///            which moves the Wekan card to "Rejected", archives the
  ///            ticket in rejected-services and notifies the customer.
  static Future<void> respondToTicket({
    required String ticketId,
    required bool accepted,
    String? reason,
  }) {
    if (accepted) {
      return updateTicketStatus(ticketId: ticketId, newStatus: 'ACCEPTED');
    }
    return rejectTicket(ticketId: ticketId, reason: reason);
  }

  /// Provider declines a ticket with a reason.
  /// `ticketId` is the human-readable id (e.g. TICK-1786021057532),
  /// which is what the backend's findOne({ ticketId }) expects.
  static Future<void> rejectTicket({
    required String ticketId,
    String? reason,
  }) async {
    final cleanReason = (reason ?? '').trim();

    final response = await http.post(
      Uri.parse(ApiConfig.rejectTicketUrl),
      headers: await _headers(),
      body: jsonEncode({
        'ticketId': ticketId,
        'rejectedBy': 'PROVIDER',
        'reason': cleanReason.isNotEmpty ? cleanReason : 'No reason provided',
      }),
    );
    debugPrint('🎫 Reject response: ${response.statusCode} ${response.body}');

    if (response.statusCode != 200) {
      String msg = 'Failed to decline ticket (${response.statusCode})';
      try {
        msg = jsonDecode(response.body)['message']?.toString() ?? msg;
      } catch (_) {}
      throw Exception(msg);
    }
  }

  /// Attaches billing (product, parts, labour, GST, payment) to a ticket
  /// and marks it completed on the backend.
  ///
  /// Confirmed via Postman:
  ///   POST {ApiConfig.baseUrl}/service/billing/:ticketMongoId
  /// Body is a FLAT json object (not wrapped in {"billing": ...}), and
  /// `:ticketMongoId` is the ticket's MongoDB `_id` — NOT the human
  /// readable `ticketId` (e.g. TICK-1786021057532) used elsewhere in
  /// this file. Make sure `ticketMongoId` is the real `_id` value or
  /// the backend returns 404.
  static Future<void> addTicketBilling({
    required String ticketMongoId,
    required Map<String, dynamic> billing,
  }) async {
    final uri =
        Uri.parse('${ApiConfig.baseUrl}/service/billing/$ticketMongoId');
    debugPrint('🧾 Saving billing: $uri');

    final response = await http.post(
      uri,
      headers: await _headers(),
      body: jsonEncode(billing), // flat body — no "billing" wrapper key
    );
    debugPrint('🧾 Billing response: ${response.statusCode} ${response.body}');

    if (response.statusCode != 200 && response.statusCode != 201) {
      final decoded = jsonDecode(response.body);
      throw Exception(
          decoded['message']?.toString() ?? 'Failed to save billing');
    }
  }

  static ServiceTicket _mapToTicket(Map<String, dynamic> json) {
    final customer = json['customerDetails'] as Map<String, dynamic>? ?? {};
    final service = json['serviceDetails'] as Map<String, dynamic>? ?? {};

    final description = (service['description'] ?? '').toString();
    // "Unknown Laptop — Out of warranty. Room: Hall." style-la irundhu
    // "Unknown Laptop" ah appliance-a, baaki-yah issue-a split pannurom.
    String appliance = 'Appliance';
    String issue = description;
    if (description.contains('—')) {
      final parts = description.split('—');
      appliance = parts.first.trim();
      issue = parts.sublist(1).join('—').trim();
    }

    return ServiceTicket(
      id: (json['ticketId'] ?? json['_id'] ?? '').toString(),
      mongoId: json['_id']?.toString(),
      customerName: (customer['name'] ?? 'Customer').toString(),
      customerPhone: (customer['phone'] ?? '').toString(),
      appliance: appliance.isNotEmpty ? appliance : 'Appliance',
      issue: issue.isNotEmpty ? issue : description,
      address: (customer['address'] ?? '').toString(),
      distanceKm: _asDouble(json['distanceKm']),
      urgency: _mapUrgency(json['urgency'] ?? json['priority']),
      postedAt: DateTime.tryParse((json['createdAt'] ?? '').toString()) ??
          DateTime.now(),
      status: (json['status'] ?? 'NEW').toString().toUpperCase(),
            source: (json['source'] ?? 'APP').toString().toUpperCase(),
      lat: _asNullableDouble(customer['lat'] ?? json['lat']),
      lng: _asNullableDouble(customer['lng'] ?? json['lng']),
    );
  }

  static Future<void> updateTicketStatus({
    required String ticketId,
    required String newStatus,
  }) async {
    final response = await http.put(
      Uri.parse(ApiConfig.ticketRespondUrl),
      headers: await _headers(),
      body: jsonEncode({'ticketId': ticketId, 'newStatus': newStatus}),
    );
    if (response.statusCode != 200) {
      String msg = 'Failed to update status (${response.statusCode})';
      try {
        msg = jsonDecode(response.body)['message']?.toString() ?? msg;
      } catch (_) {}
      throw Exception(msg);
    }
  }

  static double _asDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? 0.0;
    return 0.0;
  }
    static double? _asNullableDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  static TicketUrgency _mapUrgency(dynamic value) {
    final v = value?.toString().toLowerCase() ?? '';
    if (v.contains('high') || v.contains('urgent')) return TicketUrgency.high;
    if (v.contains('low')) return TicketUrgency.low;
    return TicketUrgency.medium;
  }
}