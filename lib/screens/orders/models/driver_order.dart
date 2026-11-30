import '../../driver/provider/driver_socket_provider.dart';

class DriverOrder {
  const DriverOrder({
    required this.id,
    required this.bookingReference,
    required this.route,
    required this.statusKey,
    required this.statusLabel,
    required this.amount,
    required this.vehicle,
    required this.isActive,
    required this.tripId,
    required this.rawStatus,
    required this.data,
  });

  final String id;
  final String bookingReference;
  final String route;
  final String statusKey;
  final String statusLabel;
  final String amount;
  final String vehicle;
  final bool isActive;
  final String tripId;
  final String rawStatus;
  final Map<String, dynamic> data;

  factory DriverOrder.fromJson(
    Map<String, dynamic> json, {
    bool isActive = false,
  }) {
    final load = _map(json['load']);
    final route = _map(json['route'] ?? load['route']);
    final pickup = _map(route['pickup'] ?? json['pickup'] ?? load['pickup']);
    final drop = _map(route['drop'] ?? json['drop'] ?? load['drop']);
    final shipment = _map(json['shipment'] ?? load['shipment']);
    final vehicleData = _map(
      json['vehicle'] ?? shipment['vehicle'] ?? load['vehicle'],
    );
    final fare = _map(json['fare'] ?? load['fare']);
    final rawStatus = _text(
      json['tripStatus'] ?? json['status'] ?? load['status'],
      isActive ? 'active' : 'completed',
    ).toLowerCase();
    final displayStatus = _text(
      json['uiStatus'] ?? json['status'] ?? load['uiStatus'] ?? load['status'],
      DriverSocketProvider.uiStatusForLifecycle(rawStatus),
    ).toLowerCase();
    final statusKey =
        displayStatus.contains('cancel') || displayStatus.contains('reject')
        ? 'cancelled'
        : displayStatus.contains('bid')
        ? 'bids'
        : displayStatus.contains('complete') ||
              displayStatus.contains('deliver')
        ? 'completed'
        : 'active';
    final amountValue =
        fare['amount'] ?? json['totalFare'] ?? json['amount'] ?? load['amount'];
    final unit = fare['unit']?.toString();

    return DriverOrder(
      id: _text(
        json['orderId'] ??
            json['orderId'] ??
            json['bookingId'] ??
            load['orderId'] ??
            json['loadId'] ??
            load['id'] ??
            json['tripId'] ??
            json['id'],
      ),
      bookingReference: _text(
        json['bookingReference'] ?? load['bookingReference'] ?? json['orderId'],
      ),
      route:
          '${_text(pickup['address'] ?? json['pickupAddress'])} → '
          '${_text(drop['address'] ?? json['dropAddress'])}',
      statusKey: statusKey,
      statusLabel: _statusLabel(
        DriverSocketProvider.uiStatusForLifecycle(displayStatus),
      ),
      amount: _money(amountValue, isMinor: unit == 'minor'),
      vehicle: _text(
        vehicleData['displayName'] ??
            vehicleData['name'] ??
            vehicleData['class'] ??
            json['vehicleClass'] ??
            load['vehicleClass'],
        'Vehicle details unavailable',
      ),
      isActive: statusKey == 'active',
      tripId: _text(
        json['tripId'] ??
            _map(json['trip'])['id'] ??
            (json['loadId'] == null ? json['id'] : null),
        '',
      ),
      rawStatus: rawStatus,
      data: Map<String, dynamic>.from(json),
    );
  }

  static String textValue(dynamic value, [String fallback = '—']) =>
      _text(value, fallback);

  static Map<String, dynamic> mapValue(dynamic value) => _map(value);

  static Map<String, dynamic> _map(dynamic value) => value is Map
      ? Map<String, dynamic>.from(value)
      : const <String, dynamic>{};

  static String _text(dynamic value, [String fallback = '—']) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }

  static String _statusLabel(String status) => status
      .split(RegExp(r'[_\s-]+'))
      .where((part) => part.isNotEmpty)
      .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
      .join(' ');

  static String _money(dynamic value, {required bool isMinor}) {
    final amount = num.tryParse(value?.toString() ?? '');
    if (amount == null) return '—';
    final display = isMinor ? amount / 100 : amount;
    final text = display.toStringAsFixed(display % 1 == 0 ? 0 : 2);
    return '₹$text';
  }
}
