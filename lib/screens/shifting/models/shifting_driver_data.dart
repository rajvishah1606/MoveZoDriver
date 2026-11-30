import '../../trip_module/models/trip_offer_data.dart';

enum ShiftingFlowStage {
  request,
  pickup,
  loading,
  transit,
  delivery,
  completed,
  cancelled,
  unknown,
}

/// Shifting IDs must never be used with standalone load/trip endpoints.
class ShiftingDriverData {
  ShiftingDriverData(this.raw, {required this.home});
  final Map<String, dynamic> raw;
  final bool home;

  /// Only an explicitly linked trip may use standalone trip APIs.
  String? get tripId {
    final trip = raw['trip'];
    final value =
        raw['tripId'] ?? (trip is Map ? trip['tripId'] ?? trip['id'] : null);
    final id = int.tryParse(value?.toString() ?? '');
    return id != null && id > 0 ? id.toString() : null;
  }

  String get requestId => (raw['requestId'] ?? '').toString();
  String get bookingId => (raw['bookingId'] ?? raw['id'] ?? '').toString();
  String get key => '${home ? 'home' : 'office'}:$bookingId';
  String get status => (raw['status'] ?? '').toString().trim().toLowerCase();
  ShiftingFlowStage get flowStage => switch (status) {
    'searching_driver' || 'confirmed' => ShiftingFlowStage.request,
    'driver_assigned' ||
    'driver_arriving' ||
    'arrived' ||
    'assigned' ||
    'arriving_pickup' ||
    'at_pickup' => ShiftingFlowStage.pickup,
    'loading' => ShiftingFlowStage.loading,
    'in_transit' => ShiftingFlowStage.transit,
    'arrived_at_drop' || 'at_drop' || 'unloading' => ShiftingFlowStage.delivery,
    'completed' => ShiftingFlowStage.completed,
    'cancelled' || 'unavailable' => ShiftingFlowStage.cancelled,
    _ => ShiftingFlowStage.unknown,
  };
  int get progressStep => switch (flowStage) {
    ShiftingFlowStage.request => 0,
    ShiftingFlowStage.pickup || ShiftingFlowStage.loading => 1,
    ShiftingFlowStage.transit => 2,
    ShiftingFlowStage.delivery => 3,
    ShiftingFlowStage.completed => 4,
    _ => 0,
  };
  String get screenTitle => switch (flowStage) {
    ShiftingFlowStage.pickup => 'Direction to Pick-up',
    ShiftingFlowStage.loading => 'Loading Checklist',
    ShiftingFlowStage.transit => 'Live Tracking',
    ShiftingFlowStage.delivery => 'Delivery Verification',
    ShiftingFlowStage.completed => 'Delivered',
    ShiftingFlowStage.cancelled => 'Cancelled',
    _ => title,
  };
  String get title => home ? 'Home Shifting' : 'Office Shifting';
  String get vehicleLabel => details.vehicleType;
  String get inventoryLabel {
    final inventory = raw['inventory'];
    final items = inventory is List
        ? inventory
        : inventory is Map && inventory['items'] is List
        ? inventory['items'] as List
        : const [];
    return items
        .whereType<Map>()
        .where(
          (item) => (num.tryParse(item['quantity']?.toString() ?? '') ?? 0) > 0,
        )
        .map((item) => (item['name'] ?? item['code'] ?? '').toString())
        .where((name) => name.isNotEmpty)
        .join(', ');
  }

  String get statusLabel => switch (status) {
    'driver_assigned' || 'assigned' => 'Assigned',
    'driver_arriving' || 'arriving_pickup' => 'Arriving at pickup',
    'arrived' || 'at_pickup' => 'Arrived at pickup',
    'loading' => 'Loading',
    'in_transit' => 'In Transit',
    'arrived_at_drop' || 'at_drop' => 'Arrived',
    'unloading' => 'Unloading',
    'completed' => 'Delivered',
    'cancelled' => 'Cancelled',
    'searching_driver' => 'New Request',
    _ => status,
  };
  String get nextActionLabel => switch (nextStatus) {
    'driver_arriving' || 'arriving_pickup' => 'Arriving at pickup',
    'arrived' || 'at_pickup' => 'I Have Arrived at Pickup',
    'loading' => 'Start Loading',
    'in_transit' => 'Start Trip',
    'arrived_at_drop' || 'at_drop' => 'Arrived At Drop Location?',
    'unloading' => 'Start Unloading',
    'completed' => 'Complete Delivery',
    _ => '',
  };
  DateTime? get expiresAt => DateTime.tryParse(
    (raw['expiresAt'] ?? raw['offerExpiresAt'] ?? '').toString(),
  );
  bool get expired => expiresAt != null && !expiresAt!.isAfter(DateTime.now());
  bool get terminal =>
      const ['completed', 'cancelled', 'unavailable'].contains(status);
  TripOfferData get details => TripOfferData({
    ...raw,
    'receiver':
        raw['receiver'] ??
        raw['destinationContact'] ??
        (raw['details'] is Map
            ? (raw['details'] as Map)['destinationContact']
            : null),
    'flowType': home ? 'instant' : 'office_shifting',
    'amount': raw['amount'] ?? raw['estimatedFare'],
    'distanceFromDriverKm':
        raw['distanceFromDriverKm'] ?? raw['distanceToPickupKm'],
    'loaderCount': raw['loaderCount'] ?? raw['requiredLabourCount'],
    'pickupAt': raw['pickupAt'] ?? raw['moveDate'],
    'goodsType':
        raw['goodsType'] ?? (inventoryLabel.isEmpty ? null : inventoryLabel),
  });
  List<String> get stages => home
      ? const [
          'driver_assigned',
          'driver_arriving',
          'arrived',
          'loading',
          'in_transit',
          'arrived_at_drop',
          'completed',
        ]
      : const [
          'assigned',
          'arriving_pickup',
          'at_pickup',
          'loading',
          'in_transit',
          'at_drop',
          'unloading',
          'completed',
        ];
  String? get nextStatus {
    final index = stages.indexOf(status);
    return index >= 0 && index < stages.length - 1 ? stages[index + 1] : null;
  }
}
