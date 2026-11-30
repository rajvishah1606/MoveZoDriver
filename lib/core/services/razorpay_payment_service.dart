import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../constants/api_endpoints.dart';
import 'api_service.dart';
import 'shared_preferences.dart';

/// Server payment status for a trip's Razorpay QR
/// (razorpay-driver-qr-frontend.pdf §4: PAID, PENDING, EXPIRED, CANCELLED).
enum TripPaymentStatus { pending, paid, expired, cancelled }

TripPaymentStatus _parseStatus(String value) {
  switch (value.trim().toUpperCase()) {
    case 'PAID':
    case 'CAPTURED':
      return TripPaymentStatus.paid;
    case 'EXPIRED':
    case 'CLOSED':
      return TripPaymentStatus.expired;
    case 'CANCELLED':
    case 'CANCELED':
      return TripPaymentStatus.cancelled;
    default:
      return TripPaymentStatus.pending;
  }
}

/// A server-created, fixed-amount, single-use Razorpay UPI QR for a trip.
class RazorpayTripQr {
  const RazorpayTripQr({
    required this.paymentId,
    required this.status,
    this.tripId,
    this.imageUrl = '',
    this.qrStatus = '',
    this.amount,
    this.currency = 'INR',
    this.expiresAt,
    this.message,
  });

  /// MoveZo payment UUID (not the trip ID, QR ID or Razorpay payment ID).
  final String paymentId;
  final TripPaymentStatus status;
  final String? tripId;

  /// Empty when the payment was already collected (no QR is issued).
  final String imageUrl;

  /// Razorpay QR state, e.g. `active` / `closed`.
  final String qrStatus;

  /// Minor units (paise).
  final num? amount;
  final String currency;
  final String? expiresAt;
  final String? message;

  bool get isPaid => status == TripPaymentStatus.paid;

  /// The QR can no longer be paid; a new one must be created.
  bool get isExpired {
    if (status == TripPaymentStatus.expired ||
        status == TripPaymentStatus.cancelled) {
      return true;
    }
    if (qrStatus.isNotEmpty && qrStatus.toLowerCase() != 'active') return true;
    final expiry = DateTime.tryParse(expiresAt ?? '');
    return expiry != null && !expiry.isAfter(DateTime.now());
  }

  /// No more polling is needed.
  bool get isTerminal => isPaid || isExpired;

  RazorpayTripQr copyWith({
    TripPaymentStatus? status,
    String? qrStatus,
    num? amount,
    String? currency,
    String? expiresAt,
  }) => RazorpayTripQr(
    paymentId: paymentId,
    tripId: tripId,
    imageUrl: imageUrl,
    status: status ?? this.status,
    qrStatus: qrStatus ?? this.qrStatus,
    amount: amount ?? this.amount,
    currency: currency ?? this.currency,
    expiresAt: expiresAt ?? this.expiresAt,
    message: message,
  );
}

/// Customer fare collection by the driver's server-issued Razorpay QR. The
/// server picks the amount and is the only source of truth for success.
class RazorpayPaymentService {
  RazorpayPaymentService({ApiService? api}) : _api = api ?? ApiService();

  final ApiService _api;

  /// PDF §2: creates a QR for [tripId] or reuses the active one. The app
  /// sends no amount or payment ID. Returns a PAID result (no image) when
  /// the payment was already collected.
  Future<RazorpayTripQr> createTripQr(String tripId) async {
    if (tripId.trim().isEmpty) {
      throw ApiException(statusCode: 0, message: 'Trip ID is missing');
    }
    final response = await _api.post(
      ApiEndpoints.tripPaymentQr(tripId),
      const <String, dynamic>{},
      requiresAuth: true,
    );
    final data = _dataMap(response);
    final paymentId = _text(data['paymentId']);
    final alreadyPaid = data['alreadyPaid'] == true;
    final status = _parseStatus(
      _text(data['paymentStatus'] ?? data['status'], 'PENDING'),
    );
    if (alreadyPaid || status == TripPaymentStatus.paid) {
      return RazorpayTripQr(
        paymentId: paymentId,
        tripId: tripId,
        status: TripPaymentStatus.paid,
        message: _text(data['message']),
      );
    }

    final imageUrl = _text(data['imageUrl']);
    if (paymentId.isEmpty || imageUrl.isEmpty) {
      throw ApiException(
        statusCode: 0,
        message: 'Payment API did not return a QR. Please try again.',
      );
    }
    return RazorpayTripQr(
      paymentId: paymentId,
      tripId: _text(data['tripId'], tripId),
      imageUrl: _absoluteUrl(imageUrl),
      status: status,
      // In the QR response `status` is the QR state (e.g. "active").
      qrStatus: _text(data['qrStatus'] ?? data['status']),
      amount: num.tryParse(_text(data['amount'])),
      currency: _text(data['currency'], 'INR'),
      expiresAt: _text(data['expiresAt']),
    );
  }

  /// PDF §4: authoritative status (reconciled with Razorpay server-side).
  Future<RazorpayTripQr> paymentStatus(RazorpayTripQr current) async {
    final response = await _api.get(
      ApiEndpoints.paymentStatus(current.paymentId),
      requiresAuth: true,
    );
    final data = _dataMap(response);
    final paid = data['alreadyPaid'] == true;
    return current.copyWith(
      status: paid
          ? TripPaymentStatus.paid
          : _parseStatus(_text(data['status'], 'PENDING')),
      qrStatus: _text(data['qrStatus'], current.qrStatus),
      amount: num.tryParse(_text(data['amount'])) ?? current.amount,
      currency: _text(data['currency'], current.currency),
      expiresAt: _text(data['expiresAt'], current.expiresAt ?? ''),
    );
  }

  /// Internal API QR URLs require the same bearer token as the JSON endpoints.
  /// External Razorpay URLs are loaded directly by the widget.
  Future<Uint8List?> loadQrImageBytes(String imageUrl) async {
    final uri = Uri.tryParse(imageUrl);
    final base = Uri.parse(ApiEndpoints.baseUrl);
    if (uri == null || uri.host != base.host) return null;
    return _api.getPrivateDocument(
      imageUrl,
      accept: 'image/png,image/jpeg,image/*',
      maxBytes: 2 * 1024 * 1024,
    );
  }

  String _absoluteUrl(String value) {
    final uri = Uri.tryParse(value);
    if (uri?.hasScheme == true) return value;
    final base = Uri.parse(ApiEndpoints.baseUrl);
    final root = Uri(
      scheme: base.scheme,
      host: base.host,
      port: base.hasPort ? base.port : null,
    );
    return root.resolve(value.startsWith('/') ? value : '/$value').toString();
  }

  static Map<String, dynamic> _map(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

  static Map<String, dynamic> _dataMap(dynamic value) {
    final root = _map(value);
    final data = _map(root['data']);
    return {...root, ...data};
  }

  static String _text(dynamic value, [String fallback = '']) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }
}

/// PDF §5: Socket.IO `/realtime` connection for one payment. Events are only
/// hints — the caller must re-read REST status before showing success.
class PaymentRealtimeSocket {
  io.Socket? _socket;

  Future<void> connect({
    required String paymentId,
    required VoidCallback onPaymentEvent,
  }) async {
    disconnect();
    final token = (await AppPreferences.getAccessToken())?.trim() ?? '';
    if (token.isEmpty || paymentId.isEmpty) return;
    final socket = io.io(
      ApiEndpoints.realtimeSocketUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setExtraHeaders({'Authorization': 'Bearer $token'})
          .setAuth({'token': token})
          .disableAutoConnect()
          .enableForceNew()
          .enableReconnection()
          .setReconnectionDelay(1000)
          .setReconnectionDelayMax(5000)
          .build(),
    );
    _socket = socket;
    // Re-join after every (re)connect: rooms do not survive a reconnect.
    socket.onConnect((_) {
      socket.emit('payment:join', {'paymentId': paymentId});
      // Catch anything missed while disconnected.
      onPaymentEvent();
    });
    socket.on('payment.collected', (_) => onPaymentEvent());
    socket.on('payment:status', (_) => onPaymentEvent());
    socket.onConnectError((error) {
      if (kDebugMode) debugPrint('[Payment Socket] connect_error: $error');
    });
    socket.connect();
  }

  void disconnect() {
    final socket = _socket;
    if (socket == null) return;
    socket.clearListeners();
    socket.disconnect();
    socket.dispose();
    _socket = null;
  }
}
