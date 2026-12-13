import 'dart:math' as math;
import 'package:intl/intl.dart';
import '../../../core/utils/image_url_utils.dart';
import '../../../core/utils/vehicle_type_label.dart';
import '../../vehicle/vehicle_capability.dart';

enum TripFlowType { instant, scheduled, officeShifting }

class TripGeoPoint {
  const TripGeoPoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;
}

/// One stop between the pickup and the final drop of a multi-stop booking.
class TripStop {
  const TripStop({
    required this.id,
    required this.address,
    this.status = '',
    this.point,
    this.action = '',
    this.receiverName = '',
    this.receiverPhone = '',
    this.floor = '',
    this.instructions = '',
    this.completedAt,
  });

  /// The server's stop id; empty when it sent none (nothing to update).
  final String id;
  final String address;

  /// `arrived`, `servicing`, `completed`, `skipped`, or anything else for a
  /// stop not reached yet.
  final String status;
  final TripGeoPoint? point;

  /// `load`/`pickup`, `unload`/`drop`, or `load_unload`.
  final String action;

  /// This stop's own contact and handover details; empty when not sent.
  final String receiverName;
  final String receiverPhone;
  final String floor;
  final String instructions;

  /// When the server closed this stop (local time), if it says.
  final DateTime? completedAt;

  bool get isDone => status == 'completed' || status == 'skipped';
  bool get isArrived => status == 'arrived' || status == 'servicing';

  TripStop withStatus(String status) => TripStop(
    id: id,
    address: address,
    status: status,
    point: point,
    action: action,
    receiverName: receiverName,
    receiverPhone: receiverPhone,
    floor: floor,
    instructions: instructions,
    completedAt: completedAt,
  );
}

class TripOfferData {
  TripOfferData(Map<String, dynamic> source) : raw = _normalize(source);
  final Map<String, dynamic> raw;

  /// Merge sparse socket updates without losing existing nested trip details.
  static Map<String, dynamic> mergeData(
    Map<String, dynamic> previous,
    Map<String, dynamic> update,
  ) {
    final result = Map<String, dynamic>.from(previous);
    for (final entry in update.entries) {
      if (entry.value == null) continue;
      final old = result[entry.key];
      result[entry.key] = old is Map && entry.value is Map
          ? mergeData(
              Map<String, dynamic>.from(old),
              Map<String, dynamic>.from(entry.value as Map),
            )
          : entry.value;
    }
    return result;
  }

  static Map<String, dynamic> _normalize(Map<String, dynamic> source) {
    final normalized = <String, dynamic>{};
    final visited = <Map<dynamic, dynamic>>{};

    void merge(dynamic value) {
      if (value is! Map || visited.contains(value)) return;
      visited.add(value);
      final map = Map<String, dynamic>.from(value);
      for (final key in const [
        'data',
        'payload',
        'booking',
        'request',
        'trip',
        'load',
        'offerData',
      ]) {
        merge(map[key]);
      }
      normalized.addAll(map);
    }

    merge(source);
    return normalized;
  }

  Map<String, dynamic> _map(dynamic value) => value is Map
      ? Map<String, dynamic>.from(value)
      : const <String, dynamic>{};

  String _text(dynamic value, [String fallback = '—']) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }

  String get loadId => _text(raw['loadId'], '');
  Map<String, dynamic> get route => _map(raw['route']);
  Map<String, dynamic> get pickup =>
      _map(route['pickup'] is Map ? route['pickup'] : raw['pickup']);
  Map<String, dynamic> get drop =>
      _map(route['drop'] is Map ? route['drop'] : raw['drop']);
  Map<String, dynamic> get shipment => _map(raw['shipment']);
  Map<String, dynamic> get schedule => _map(raw['schedule']);
  Map<String, dynamic> get customer =>
      _map(raw['customer'] ?? raw['shipper'] ?? raw['user']);
  Map<String, dynamic> get receiver {
    var result = <String, dynamic>{};
    for (final value in [
      drop['recipient'],
      drop['receiver'],
      raw['recipient'],
      raw['receiver'],
    ]) {
      result = mergeData(result, _map(value));
    }
    return result;
  }

  Map<String, dynamic> get epod =>
      _map(raw['epod'] ?? raw['proofOfDelivery'] ?? raw['proof_of_delivery']);
  Map<String, dynamic> get delivery =>
      _map(raw['delivery'] ?? epod['delivery']);

  List<Map<String, dynamic>> get stops {
    final value = raw['stops'] ?? route['stops'] ?? shipment['stops'];
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  /// The stops between the pickup and the final drop of a multi-stop
  /// booking, in order. Pickup and drop entries in the list are left out.
  List<TripStop> get deliveryStops {
    num order(Map<String, dynamic> stop) =>
        num.tryParse('${stop['sequence'] ?? stop['order'] ?? ''}') ?? 0;
    String text(dynamic value) => value?.toString().trim() ?? '';
    final ends = {text(pickup['address']), text(drop['address'])};
    final listed = value(raw['stops'] ?? route['stops'] ?? shipment['stops']);
    final sorted = [...listed.indexed]
      ..sort((a, b) {
        final bySequence = order(a.$2).compareTo(order(b.$2));
        return bySequence != 0 ? bySequence : a.$1.compareTo(b.$1);
      });
    // A whole route starts with the loading point and ends at the final drop.
    final between =
        sorted.length > 1 &&
            text(sorted.first.$2['action']).toLowerCase() == 'load'
        ? sorted.sublist(1, sorted.length - 1)
        : sorted;
    return [
      for (final (_, stop) in between)
        if (!const {
          'pickup',
          'drop',
          'dropoff',
        }.contains(text(stop['type'] ?? stop['stopType']).toLowerCase()))
          if (text(
                stop['address'] ??
                    stop['formattedAddress'] ??
                    stop['name'] ??
                    _map(stop['location'])['address'],
              )
              case final address
              when address.isNotEmpty && !ends.contains(address))
            TripStop(
              id: text(
                stop['stopId'] ??
                    stop['id'] ??
                    stop['tripStopId'] ??
                    stop['stop_id'] ??
                    stop['_id'] ??
                    stop['uuid'],
              ),
              address: address,
              status: text(stop['status'] ?? stop['stopStatus']).toLowerCase(),
              point: _geoPoint(stop),
              action: text(stop['action']).toLowerCase(),
              receiverName: _stopField(
                stop,
                const ['receiverName', 'recipientName', 'contactName'],
                const ['fullName', 'name'],
              ),
              receiverPhone: _stopField(
                stop,
                const [
                  'receiverPhone',
                  'recipientPhone',
                  'contactPhone',
                  'contactNumber',
                ],
                const ['phone', 'phoneNumber', 'mobileNumber'],
              ),
              floor: _stopField(stop, const ['floor', 'floorNumber']),
              instructions: _stopField(stop, const [
                'instructions',
                'stopInstructions',
                'notes',
              ]),
              completedAt: DateTime.tryParse(
                text(stop['completedAt']),
              )?.toLocal(),
            ),
    ];
  }

  /// The first of [keys] on the stop or its `location`, else the first of
  /// [contactKeys] on its receiver. Never the booking's own receiver.
  static String _stopField(
    Map<String, dynamic> stop,
    List<String> keys, [
    List<String> contactKeys = const [],
  ]) {
    Map<dynamic, dynamic> map(dynamic value) => value is Map ? value : const {};
    final contact = map(
      stop['receiver'] ?? stop['recipient'] ?? stop['contact'],
    );
    for (final value in [
      for (final key in keys) stop[key],
      for (final key in contactKeys) contact[key],
      for (final key in keys) contact[key],
      for (final key in keys) map(stop['location'])[key],
    ]) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return '';
  }

  List<String> get stopAddresses => [
    for (final stop in deliveryStops) stop.address,
  ];

  /// A list of stops, each a map or just its address.
  static List<Map<String, dynamic>> value(dynamic list) => list is! List
      ? const []
      : [
          for (final item in list)
            if (item is Map)
              Map<String, dynamic>.from(item)
            else if (item is String)
              {'address': item},
        ];

  /// Two-wheeler and bicycle jobs: one rider, no truck and no crew.
  bool get isTwoWheelerJob => const {
    'vehicle_type_two_wheeler',
    'vehicle_type_bicycle',
  }.contains(vehicleTypeKey(vehicleClass));

  /// Whether the job vehicle is a truck.
  bool get isTruckJob => vehicleTypeKey(vehicleClass) == 'vehicle_type_truck';

  String get activeStopId {
    final currentStop = _map(raw['currentStop'] ?? raw['activeStop']);
    final direct =
        raw['stopId'] ??
        raw['currentStopId'] ??
        currentStop['stopId'] ??
        currentStop['id'] ??
        drop['stopId'] ??
        drop['id'];
    final directText = direct?.toString().trim() ?? '';
    if (directText.isNotEmpty) return directText;
    if (stops.isEmpty) return '';
    final deliveryStops = stops.where((stop) {
      final type = (stop['type'] ?? stop['stopType'])?.toString().toLowerCase();
      return type == 'drop' || type == 'dropoff' || type == 'delivery';
    });
    final stop = deliveryStops.isNotEmpty ? deliveryStops.last : stops.last;
    return _text(stop['stopId'] ?? stop['id'], '');
  }

  String get pickupAddress => _text(pickup['address']);
  String get dropAddress => _text(drop['address']);

  /// Short place names for a route label ("Ahmedabad → Surat"): the city
  /// (or area) when sent, else the first part of the address.
  String get pickupPlace => _place(pickup);
  String get dropPlace => _place(drop);

  String _place(Map<String, dynamic> point) {
    for (final key in const ['city', 'area', 'locality', 'district']) {
      final value = _text(point[key]);
      // _text gives '—' for a missing value.
      if (value.isNotEmpty && value != '—') return value;
    }
    return _text(point['address']).split(',').first.trim();
  }

  TripGeoPoint? get pickupPoint => _geoPoint(
    pickup,
    fallbackLatitude: raw['pickupLat'] ?? raw['pickupLatitude'],
    fallbackLongitude:
        raw['pickupLng'] ?? raw['pickupLon'] ?? raw['pickupLongitude'],
  );
  TripGeoPoint? get dropPoint => _geoPoint(
    drop,
    fallbackLatitude: raw['dropLat'] ?? raw['dropLatitude'],
    fallbackLongitude: raw['dropLng'] ?? raw['dropLon'] ?? raw['dropLongitude'],
  );

  List<TripGeoPoint> get routePoints {
    final geometry = _map(route['geometry']);
    final coordinates =
        geometry['coordinates'] ?? route['coordinates'] ?? raw['routePoints'];
    if (coordinates is! List) return const [];
    return coordinates
        .map(_geoPointFromCoordinates)
        .whereType<TripGeoPoint>()
        .toList();
  }

  String get customerName => _text(
    customer['fullName'] ??
        customer['name'] ??
        raw['customerName'] ??
        raw['shipperName'],
    'Customer',
  );
  String get customerPhone => _text(
    customer['phone'] ??
        customer['phoneNumber'] ??
        customer['mobileNumber'] ??
        customer['mobile'] ??
        raw['customerPhone'] ??
        raw['customerMobile'],
    '',
  );

  /// The customer ticked "Use my number" for the receiver (explicit flag).
  bool get _receiverIsCustomerFlag {
    for (final value in [
      receiver['useMyNumber'],
      receiver['isSelf'],
      raw['useMyNumber'],
      raw['receiverIsCustomer'],
    ]) {
      if (value is bool) return value;
      if (value is String && (value == 'true' || value == 'false')) {
        return value == 'true';
      }
    }
    return false;
  }

  /// The receiver the customer entered with the drop location (falls back to
  /// the customer when they chose themselves).
  String get receiverName => _text(
    receiver['fullName'] ??
        receiver['name'] ??
        drop['receiverName'] ??
        drop['contactName'] ??
        drop['contactPerson'] ??
        drop['name'] ??
        raw['receiverName'] ??
        raw['recipientName'] ??
        (_receiverIsCustomerFlag ? customerName : null),
    '—',
  );
  String get receiverPhone => _text(
    receiver['phone'] ??
        receiver['phoneNumber'] ??
        receiver['mobileNumber'] ??
        drop['receiverPhone'] ??
        drop['contactPhone'] ??
        drop['phone'] ??
        drop['phoneNumber'] ??
        drop['mobileNumber'] ??
        raw['receiverPhone'] ??
        raw['recipientPhone'] ??
        (_receiverIsCustomerFlag ? customerPhone : null),
    '',
  );

  /// A pending request from the customer to change the drop address, or
  /// empty when there is none.
  Map<String, dynamic> get addressChangeRequest {
    final request = _map(
      raw['addressChangeRequest'] ??
          raw['dropAddressChangeRequest'] ??
          raw['addressChange'],
    );
    final status = request['status']?.toString().toLowerCase();
    if (request.isEmpty ||
        (status != null && status != 'pending' && status != 'requested')) {
      return const {};
    }
    return request;
  }

  /// True when the customer chose their own number as the receiver's
  /// ("Use my Number" at booking). Uses an explicit server flag when present,
  /// otherwise compares the receiver and customer phone numbers.
  bool get receiverUsesCustomerNumber {
    for (final value in [
      receiver['useMyNumber'],
      receiver['isSelf'],
      raw['useMyNumber'],
      raw['receiverIsCustomer'],
    ]) {
      if (value is bool) return value;
      if (value is String && (value == 'true' || value == 'false')) {
        return value == 'true';
      }
    }
    String digits(String phone) {
      final d = phone.replaceAll(RegExp(r'\D'), '');
      return d.length > 10 ? d.substring(d.length - 10) : d;
    }

    final receiverDigits = digits(receiverPhone);
    return receiverDigits.isNotEmpty && receiverDigits == digits(customerPhone);
  }

  String get deliveryOtp => _text(
    raw['deliveryOtp'] ??
        raw['receiverOtp'] ??
        raw['dropOtp'] ??
        delivery['otp'] ??
        epod['deliveryOtp'] ??
        epod['otp'],
    '',
  );
  String get invoiceNumber => _text(
    raw['invoiceNumber'] ??
        _map(raw['invoice'])['invoiceNumber'] ??
        _map(raw['invoice'])['number'],
    orderId,
  );
  String get deliveryTimeLabel {
    final value =
        raw['completedAt'] ??
        raw['deliveredAt'] ??
        raw['deliveryTime'] ??
        delivery['completedAt'] ??
        epod['completedAt'] ??
        epod['capturedAt'];
    final parsed = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (parsed == null) return _text(value, 'Just now');
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hour = parsed.hour == 0
        ? 12
        : parsed.hour > 12
        ? parsed.hour - 12
        : parsed.hour;
    final minute = parsed.minute.toString().padLeft(2, '0');
    final period = parsed.hour >= 12 ? 'PM' : 'AM';
    return '${parsed.day} ${months[parsed.month - 1]} ${parsed.year}, '
        '$hour:$minute $period';
  }

  String get customerImage => ImageUrlUtils.resolve(
    customer['profileImageKey'] ??
        customer['profileImageUrl'] ??
        customer['imageUrl'] ??
        customer['avatar'],
  );
  String get orderId => _text(
    raw['orderId'] ??
        raw['bookingReference'] ??
        raw['bookingId'] ??
        raw['loadId'],
  );

  /// For display: "cash" → "Cash", "upi" → "UPI".
  String get paymentMethod {
    final text = _text(
      raw['paymentMethod'] ??
          _map(raw['payment'])['method'] ??
          shipment['paymentMethod'],
      '—',
    );
    if (text.toLowerCase() == 'upi') return 'UPI';
    return text
        .split(RegExp(r'[_\s]+'))
        .where((word) => word.isNotEmpty)
        .map((word) => word[0].toUpperCase() + word.substring(1).toLowerCase())
        .join(' ');
  }

  String get customerRating => _text(
    customer['rating'] ??
        customer['averageRating'] ??
        customer['ratingAverage'] ??
        raw['customerRating'],
    '—',
  );
  String get instructions => _text(
    shipment['instructions'] ??
        shipment['specialInstructions'] ??
        raw['instructions'] ??
        raw['specialInstructions'] ??
        receiver['instructions'],
    '',
  );

  /// The booking's own instructions, without the final receiver's (which
  /// don't apply at an intermediate stop).
  String get bookingInstructions => _text(
    shipment['instructions'] ??
        shipment['specialInstructions'] ??
        raw['instructions'] ??
        raw['specialInstructions'],
    '',
  );

  /// A server timestamp in local time, if present.
  DateTime? timestamp(String key) =>
      DateTime.tryParse(raw[key]?.toString() ?? '')?.toLocal();
  DateTime? get acceptedAt =>
      timestamp('acceptedAt') ?? timestamp('assignedAt');
  DateTime? get startedAt => timestamp('startedAt');
  DateTime? get completedAt => timestamp('completedAt');

  /// The server's trip duration: from `startedAt` to the trip's end (elapsed
  /// until now while active). Null before the trip started. A scheduled
  /// pickup time is not part of it.
  int? get serverDurationMinutes {
    final value = num.tryParse('${raw['durationMinutes'] ?? ''}');
    return value == null || value < 0 ? null : value.round();
  }

  /// The server's estimated arrival, from the remaining `etaMinutes`.
  DateTime? get estimatedArrivalAt => timestamp('estimatedArrivalAt');

  /// The driver has reached the pickup (at pickup or later): cancelling now
  /// suspends the account, before that it does not.
  bool get reachedPickup {
    if (pickupArrivedAt != null) return true;
    final status = '${raw['tripStatus'] ?? raw['status'] ?? ''}'
        .toLowerCase()
        .replaceAll(RegExp(r'[\s-]+'), '_');
    return const {
      'at_pickup',
      'arrived_pickup',
      'pickup_arrived',
      'picked_up',
      'in_transit',
      'at_drop',
      'at_destination',
    }.contains(status);
  }

  /// When the driver arrived at the pickup, if the server sent it.
  DateTime? get pickupArrivedAt => DateTime.tryParse(
    (raw['arrivedAtPickup'] ??
                raw['pickupArrivedAt'] ??
                pickup['arrivedAt'] ??
                pickup['reachedAt'])
            ?.toString() ??
        '',
  )?.toLocal();

  /// When the driver reached the drop, as "h:mm AM/PM" in IST (the server sends
  /// `arrivalTime` / `destinationArrivedAt` in UTC).
  String get arrivalTimeLabel {
    final value =
        raw['arrivalTime'] ??
        raw['destinationArrivedAt'] ??
        raw['reachedAt'] ??
        raw['arrivedAtDrop'] ??
        delivery['arrivalTime'] ??
        delivery['reachedAt'] ??
        delivery['arrivedAt'] ??
        drop['arrivedAt'] ??
        raw['arrivedAt'];
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return _text(value);
    return istClock(date);
  }

  /// The time a "Pick-Up Time" shows: the server's `arrivalTime` (IST,
  /// with AM / PM) once there is one, else the scheduled pickup time.
  String get pickupTimeShown {
    final arrival = arrivalTimeLabel;
    return arrival.isEmpty || arrival == '—' ? pickupTimeLabel : arrival;
  }

  /// "9:05 AM" in India Standard Time (UTC+5:30), whatever the phone's zone.
  static String istClock(DateTime at) {
    final ist = at.toUtc().add(const Duration(hours: 5, minutes: 30));
    final hour = ist.hour % 12 == 0 ? 12 : ist.hour % 12;
    final minute = ist.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${ist.hour >= 12 ? 'PM' : 'AM'}';
  }

  /// L-7: "Collect Rs X from the sender at pickup" / "from the receiver at
  /// delivery". Empty until the backend sends both the amount and the payer.
  String get collectLine {
    final pay = _map(raw['payment']);
    final amountRaw =
        pay['collectAmount'] ?? raw['collectAmount'] ?? pay['amountToCollect'];
    final payerRaw =
        (pay['payer'] ??
                raw['payer'] ??
                pay['collectFrom'] ??
                raw['collectFrom'])
            ?.toString()
            .toLowerCase()
            .trim();
    final amount = num.tryParse(amountRaw?.toString() ?? '');
    if (amount == null || amount <= 0 || payerRaw == null) return '';
    final text = amount == amount.roundToDouble()
        ? amount.toInt().toString()
        : amount.toStringAsFixed(2);
    if (payerRaw == 'sender' || payerRaw == 'pickup') {
      return 'Collect Rs $text from the sender at pickup';
    }
    if (payerRaw == 'receiver' ||
        payerRaw == 'delivery' ||
        payerRaw == 'drop') {
      return 'Collect Rs $text from the receiver at delivery';
    }
    return '';
  }

  String get statusLabel {
    final value = _text(raw['tripStatus'] ?? raw['status'], '—');
    return value
        .split(RegExp(r'[_\s-]+'))
        .map(
          (word) => word.isEmpty
              ? word
              : '${word[0].toUpperCase()}${word.substring(1)}',
        )
        .join(' ');
  }

  TripFlowType get flowType {
    // The backend's own load type (instant, ftl or scheduled). A trip's
    // internal type (standalone) names no booking type and is ignored.
    final loadType = raw['type']?.toString().toLowerCase().trim() ?? '';
    final values = <dynamic>[
      loadType,
      raw['flowType'],
      raw['serviceType'],
      raw['bookingType'],
      raw['loadType'],
      raw['category'],
      shipment['serviceType'],
      shipment['bookingType'],
    ];
    final normalized = values
        .map((item) => item?.toString().toLowerCase().trim() ?? '')
        .where((item) => item.isNotEmpty);
    if (normalized.any((item) => item.contains('office'))) {
      return TripFlowType.officeShifting;
    }
    if (normalized.any((item) => item.contains('schedule'))) {
      return TripFlowType.scheduled;
    }
    if (loadType == 'instant' || loadType == 'ftl') return TripFlowType.instant;
    // A type that says instant wins; else the backend's scheduledAt, set
    // only on a scheduled booking, marks one.
    if (normalized.any((item) => item.contains('instant'))) {
      return TripFlowType.instant;
    }
    if (raw['scheduledAt'] != null) return TripFlowType.scheduled;
    // /trips/active names no booking type: a pickup time in its `schedule`
    // block (null on an instant trip) is what marks a scheduled one.
    if (schedule['pickupAt'] != null || schedule['scheduledAt'] != null) {
      return TripFlowType.scheduled;
    }
    return TripFlowType.instant;
  }

  bool get isScheduled => flowType == TripFlowType.scheduled;

  /// The server offers this as the one trip queued behind the driver's
  /// current trip (`willQueue`); it filters the 1 km rule, not the app.
  bool get willQueue =>
      raw['willQueue'] == true || raw['willQueue']?.toString() == 'true';

  /// The trip this one waits behind (`queuedBehindTripId`).
  String get queuedBehindTripId => _text(raw['queuedBehindTripId'], '');

  /// DA-19: response window for a scheduled request.
  static const scheduledResponseSeconds = 120;
  bool get isOfficeShifting => flowType == TripFlowType.officeShifting;

  /// Scheduled truck jobs and office moves: every checklist item and 2 to 4
  /// photos are needed. Other jobs keep them optional.
  bool get needsFullChecklist =>
      isOfficeShifting ||
      (isScheduled &&
          VehicleCapability.isLargeTruck(
            labels: [vehicleClass],
            capacityKg: vehicleCapacityKg,
          ));

  String get requestTitle => switch (flowType) {
    TripFlowType.scheduled => 'New Schedule Request',
    TripFlowType.officeShifting => 'New Office Shifting Request',
    TripFlowType.instant => 'New Request',
  };

  String get requestBadge => requestTitle;

  dynamic get _scheduledValue =>
      raw['scheduledAt'] ??
      raw['scheduleAt'] ??
      raw['pickupAt'] ??
      pickup['scheduledAt'] ??
      pickup['pickupAt'] ??
      schedule['scheduledAt'] ??
      schedule['pickupAt'];

  /// The scheduled pickup time, local.
  DateTime? get scheduledAt {
    final value = _scheduledValue;
    return value == null
        ? null
        : DateTime.tryParse(value.toString())?.toLocal();
  }

  /// The end of the pickup slot, when the booking has a window.
  DateTime? get scheduledWindowEnd {
    final slot = _map(
      raw['timeSlot'] ??
          raw['pickupSlot'] ??
          raw['pickupWindow'] ??
          raw['slot'] ??
          pickup['slot'] ??
          schedule['slot'],
    );
    final value =
        raw['pickupWindowEnd'] ??
        raw['scheduledEndAt'] ??
        raw['slotEnd'] ??
        raw['slotEndAt'] ??
        pickup['windowEnd'] ??
        schedule['pickupWindowEnd'] ??
        schedule['windowEnd'] ??
        schedule['slotEnd'] ??
        schedule['endAt'] ??
        slot['end'] ??
        slot['endAt'] ??
        slot['endTime'] ??
        slot['to'];
    return value == null
        ? null
        : DateTime.tryParse(value.toString())?.toLocal();
  }

  /// "2:15 PM" (12-hour clock).
  static String clockLabel(DateTime time) {
    final hour = time.hour == 0
        ? 12
        : time.hour > 12
        ? time.hour - 12
        : time.hour;
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${time.hour >= 12 ? 'PM' : 'AM'}';
  }

  /// DA-19: "Fri, 26 Sep".
  String? get scheduledDateLabel {
    final at = scheduledAt;
    if (at == null) return null;
    return DateFormat('EEE, d MMM').format(at);
  }

  /// DA-19: "2:15 PM – 4:15 PM", or the start time alone.
  String? get scheduledSlotLabel {
    final at = scheduledAt;
    if (at == null) return null;
    final end = scheduledWindowEnd;
    return end == null || !end.isAfter(at)
        ? clockLabel(at)
        : '${clockLabel(at)} – ${clockLabel(end)}';
  }

  String get scheduledAtLabel {
    final value = _scheduledValue;
    if (value == null) return 'Schedule to be confirmed';
    final parsed = DateTime.tryParse(value.toString())?.toLocal();
    if (parsed == null) return _text(value);
    const weekDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hour = parsed.hour == 0
        ? 12
        : parsed.hour > 12
        ? parsed.hour - 12
        : parsed.hour;
    final minute = parsed.minute.toString().padLeft(2, '0');
    final period = parsed.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period • ${weekDays[parsed.weekday - 1]}, '
        '${parsed.day} ${months[parsed.month - 1]}';
  }

  String get pickupTimeLabel {
    final value =
        pickup['time'] ??
        pickup['pickupTime'] ??
        raw['pickupTime'] ??
        _scheduledValue;
    if (value == null) return '—';
    final parsed = DateTime.tryParse(value.toString())?.toLocal();
    if (parsed == null) return _text(value);
    final hour = parsed.hour == 0
        ? 12
        : parsed.hour > 12
        ? parsed.hour - 12
        : parsed.hour;
    final minute = parsed.minute.toString().padLeft(2, '0');
    final period = parsed.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period';
  }

  /// "Today - 3:45 PM" (or "Tomorrow - …" / "12 Nov - …"); just the time
  /// when it can't be parsed.
  String get pickupDayTimeLabel {
    final value =
        pickup['time'] ??
        pickup['pickupTime'] ??
        raw['pickupTime'] ??
        _scheduledValue;
    final parsed = value == null
        ? null
        : DateTime.tryParse(value.toString())?.toLocal();
    if (parsed == null) return pickupTimeLabel;
    final now = DateTime.now();
    final days = DateTime(
      parsed.year,
      parsed.month,
      parsed.day,
    ).difference(DateTime(now.year, now.month, now.day)).inDays;
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final day = days == 0
        ? 'Today'
        : days == 1
        ? 'Tomorrow'
        : '${parsed.day} ${months[parsed.month - 1]}';
    return '$day - $pickupTimeLabel';
  }

  /// "Up to 500 kg", or empty when the weight isn't known.
  String get upToWeightLabel {
    final text = weight;
    if (text == '—' || text.trim().isEmpty) return '';
    final number = text.replaceAll(
      RegExp(r'\s*kgs?\s*$', caseSensitive: false),
      '',
    );
    return 'Up to $number kg';
  }

  String get weight {
    final goods = _map(shipment['goods']);
    final value =
        shipment['weight'] ??
        shipment['weightKg'] ??
        goods['weight'] ??
        goods['weightKg'] ??
        raw['estimatedWeightKg'] ??
        raw['weight'] ??
        raw['weightKg'];
    final text = _text(value);
    if (text == '—' || text.toLowerCase().contains('kg')) return text;
    return '$text KG';
  }

  int get loaderCount {
    final value =
        raw['loaderCount'] ??
        raw['loadersRequired'] ??
        shipment['loaderCount'] ??
        shipment['loadersRequired'] ??
        shipment['loaders'];
    if (value is bool) return value ? 1 : 0;
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  bool get requiresLoader => loaderCount > 0 || loaderDetails.isNotEmpty;

  /// DA-09: the job is from a Flex 15-referred customer (a visual
  /// distinction only; earnings are unchanged).
  bool get isFlex15 {
    final customer = _map(raw['customer']);
    bool flag(dynamic value) =>
        value == true || '$value'.toLowerCase() == 'true';
    if (flag(raw['isFlex15']) ||
        flag(raw['flex15']) ||
        flag(customer['isFlex15']) ||
        flag(customer['flex15'])) {
      return true;
    }
    for (final value in [
      raw['referralProgram'],
      raw['program'],
      raw['customerProgram'],
      customer['referralProgram'],
      customer['program'],
    ]) {
      final key = '$value'.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
      if (key == 'flex15') return true;
    }
    return false;
  }

  /// DA-22: what cancelling this accepted job costs the partner, as the
  /// backend sends it: (reward points, fee formatted without ₹). Either may
  /// be null.
  ({int? points, String? fee}) get driverCancellationPenalty {
    final penalty = _map(
      raw['cancellationPenalty'] ?? raw['driverCancellationPenalty'],
    );
    final points = int.tryParse(
      '${penalty['rewardPoints'] ?? penalty['points'] ?? raw['cancellationRewardPoints'] ?? ''}',
    );
    final fee = num.tryParse(
      '${penalty['fee'] ?? penalty['amount'] ?? raw['driverCancellationFee'] ?? ''}',
    );
    final minor = penalty['unit'] == 'minor';
    return (
      points: points,
      fee: fee == null ? null : _formatAmount(minor ? fee / 100 : fee),
    );
  }

  /// DA-21: the customer booked Loading Help (show the Unload Checklist).
  bool get hasLoadingHelp =>
      requiresLoader ||
      raw['loadingHelp'] == true ||
      shipment['loadingHelp'] == true;

  /// DA-21: the receiver signs instead of giving the delivery OTP (large
  /// orders). Decided by the backend.
  bool get requiresSignature {
    final method =
        (raw['deliveryVerification'] ??
                raw['deliveryVerificationMethod'] ??
                shipment['deliveryVerification'])
            ?.toString()
            .toLowerCase();
    return method == 'signature' || raw['requiresSignature'] == true;
  }

  /// DA-21: the customer pays on delivery (cash / UPI to the driver).
  bool get isPayOnDelivery {
    final payment = _map(raw['payment']);
    final method = _text(
      raw['paymentMethod'] ??
          raw['paymentType'] ??
          payment['method'] ??
          payment['type'] ??
          payment['collectionMethod'] ??
          shipment['paymentMethod'],
      '—',
    ).toLowerCase().replaceAll(RegExp('[^a-z]'), '');
    return const {
      'cash',
      'cod',
      'cashondelivery',
      'payondelivery',
      'pod',
      'upiondelivery',
      'upi',
      'razorpayqr',
      'qr',
    }.contains(method);
  }

  String get _paymentStatus => _text(
    _map(raw['payment'])['status'] ??
        _map(raw['payment'])['paymentStatus'] ??
        raw['paymentStatus'],
    '',
  ).toLowerCase();

  /// The server says the payment is done.
  bool get isPaymentSettled => const {
    'paid',
    'captured',
    'settled',
    'succeeded',
    'complete',
    'collected',
    'received',
  }.contains(_paymentStatus);

  /// The server says the payment is still outstanding.
  bool get isPaymentPending => const {
    'pending',
    'due',
    'unpaid',
    'created',
    'authorized',
    'processing',
  }.contains(_paymentStatus);

  /// Be tolerant of API casing/nesting. Explicitly paid or prepaid trips must
  /// not be charged again; otherwise completed trips are sent to collection.
  bool get needsPostDeliveryPayment {
    if (isPaymentSettled) return false;
    if (isPayOnDelivery || isPaymentPending) return true;

    final payment = _map(raw['payment']);
    final method = _text(
      raw['paymentMethod'] ??
          raw['paymentType'] ??
          payment['method'] ??
          payment['type'],
      '',
    ).toLowerCase().replaceAll(RegExp('[^a-z]'), '');
    if (const {'online', 'prepaid', 'card', 'netbanking'}.contains(method)) {
      return false;
    }
    // A missing method/status is not proof that the customer has paid. Show
    // the server-backed collection screen and let the payment API decide.
    return true;
  }

  /// DA-21: what the driver earns on this trip (formatted, no ₹): the
  /// receivable from the fare breakdown or payout, else the fare.
  String get driverEarning => earningOrNull ?? fare;

  /// What the partner earns, when the server says (never the customer's
  /// total); null otherwise. Scheduled jobs carry it as the partner share of
  /// the fare snapshot.
  String? get earningOrNull {
    final fareData = _map(raw['fare']);
    final breakdown = _map(raw['fareBreakdown'] ?? fareData['breakdown']);
    final payout = _map(raw['payout'] ?? raw['driverPayout']);
    final snapshot = _map(
      raw['fareSnapshot'] ?? fareData['snapshot'] ?? fareData['fareSnapshot'],
    );
    final value =
        breakdown['driverReceivableAmount'] ??
        raw['driverEarning'] ??
        raw['driverReceivableAmount'] ??
        raw['partnerEarning'] ??
        raw['partnerAmount'] ??
        raw['estimatedEarning'] ??
        raw['estimatedPartnerAmount'] ??
        fareData['partnerAmount'] ??
        snapshot['partnerAmount'] ??
        snapshot['driverEarning'] ??
        payout['amount'];
    final amount = num.tryParse('${value ?? ''}');
    if (amount == null) return null;
    final minor =
        fareData['unit'] == 'minor' ||
        raw['amountUnit'] == 'minor' ||
        payout['unit'] == 'minor';
    return _formatAmount(minor ? amount / 100 : amount);
  }

  /// The customer asked for bids instead of a fixed fare.
  bool get isBidRequest => [
    raw['shipmentType'],
    raw['pricingMode'],
    raw['bookingType'],
    shipment['type'],
  ].any((value) => value?.toString().toLowerCase().contains('bid') == true);

  /// The driver's earlier bid on this load, if any (for a re-bid).
  num? get previousBid {
    final bid = _map(raw['myBid'] ?? raw['driverBid']);
    return num.tryParse('${bid['amount'] ?? raw['previousBid'] ?? ''}');
  }

  /// The bid can no longer be changed.
  bool get isBidClosed =>
      const {'rejected', 'cancelled', 'canceled', 'expired', 'lost'}.contains(
        '${_map(raw['myBid'])['status'] ?? raw['bidStatus'] ?? ''}'
            .toLowerCase(),
      );

  List<Map<String, dynamic>> get loaderDetails {
    final value = raw['loaderDetails'] ?? shipment['loaderDetails'];
    if (value is List) {
      return value
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    if (value is Map) return [Map<String, dynamic>.from(value)];
    return const [];
  }

  Map<String, dynamic> get gateAccess => _map(
    raw['gateAccess'] ??
        raw['siteContact'] ??
        shipment['gateAccess'] ??
        shipment['siteContact'],
  );

  String get gateContactName => _text(
    gateAccess['fullName'] ?? gateAccess['name'] ?? gateAccess['contactName'],
    'Not provided',
  );

  String get gateContactPhone =>
      _text(gateAccess['phone'] ?? gateAccess['mobileNumber'], '');

  List<Map<String, dynamic>> get crewMembers {
    final value = raw['crew'] ?? raw['crewMembers'] ?? shipment['crew'];
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  String loaderNameAt(int index) {
    if (index < 0 || index >= loaderDetails.length) {
      return 'Loader ${index + 1}';
    }
    final loader = loaderDetails[index];
    return _text(loader['fullName'] ?? loader['name'], 'Loader ${index + 1}');
  }

  String loaderPhoneAt(int index) {
    if (index < 0 || index >= loaderDetails.length) return '';
    final loader = loaderDetails[index];
    return _text(loader['phone'] ?? loader['mobileNumber'], '');
  }

  String get vehicleClass {
    final vehicle = _map(raw['vehicle'] ?? shipment['vehicle']);
    return _text(
      vehicle['vehicleClass'] ??
          vehicle['name'] ??
          vehicle['model'] ??
          vehicle['class'] ??
          shipment['vehicleClass'] ??
          raw['vehicleClass'],
    );
  }

  /// The vehicle type to show ("Two Wheeler", "Bicycle", "Truck"…);
  /// [vehicleClass] stays the raw code for matching.
  String get vehicleType => vehicleTypeLabel(vehicleClass);

  /// The job vehicle's capacity in kg, if the offer carries it.
  num? get vehicleCapacityKg {
    final value = _map(raw['vehicle'] ?? shipment['vehicle'])['capacityKg'];
    return value is num ? value : num.tryParse(value?.toString() ?? '');
  }

  String get vehicleCapacity {
    final vehicle = _map(raw['vehicle'] ?? shipment['vehicle']);
    final capacity = vehicle['capacityKg'];
    return capacity == null ? '' : 'Up to $capacity kg';
  }

  String get goodsType {
    final goods = _map(shipment['goods']);
    return _text(
      goods['type'] ??
          goods['name'] ??
          shipment['goodsType'] ??
          raw['goodsType'],
    );
  }

  /// The most time to answer a new request, however long the server allows.
  static const newRequestResponseSeconds = 10;

  /// Scheduled and bid requests keep their longer window: a bid needs an
  /// amount typed in.
  bool get hasShortResponseWindow => !isScheduled && !isBidRequest;

  int get remainingSeconds {
    final offer = _map(raw['offer']);
    final sent = int.tryParse(offer['remainingSeconds']?.toString() ?? '');
    if (hasShortResponseWindow) {
      return sent == null || sent > newRequestResponseSeconds
          ? newRequestResponseSeconds
          : sent;
    }
    // DA-19: scheduled jobs get a 2-minute response window when the
    // server does not say.
    return sent ?? (isScheduled ? scheduledResponseSeconds : 22);
  }

  /// The vehicle to accept with: always the one the driver is online with,
  /// never one picked from the request. [vehicleId] only while none is known.
  String vehicleIdFor(String? onlineVehicleId) =>
      onlineVehicleId == null || onlineVehicleId.isEmpty
      ? vehicleId
      : onlineVehicleId;

  /// The request lists vehicles that can take it, and [id] isn't one.
  bool excludesVehicle(String? id) {
    final eligible = raw['eligibleVehicles'];
    return id != null &&
        eligible is List &&
        eligible.isNotEmpty &&
        !eligible.any(
          (vehicle) => vehicle is Map && vehicle['id']?.toString() == id,
        );
  }

  String get vehicleId {
    final recommended = raw['recommendedVehicleId']?.toString() ?? '';
    if (recommended.isNotEmpty) return recommended;
    final vehicles = raw['eligibleVehicles'];
    if (vehicles is List && vehicles.isNotEmpty && vehicles.first is Map) {
      return (vehicles.first as Map)['id']?.toString() ?? '';
    }
    return '';
  }

  String get fare {
    final invoice = _map(raw['invoice'] ?? raw['gstInvoice']);
    final fareData = _map(raw['fare']);
    final breakdown = _map(raw['fareBreakdown'] ?? fareData['breakdown']);
    // The issued invoice is authoritative after delivery, not the old quote.
    final invoiceMajor = num.tryParse('${invoice['totalAmountMajor']}');
    if (invoiceMajor != null) return _formatAmount(invoiceMajor);
    final invoiceTotal = num.tryParse('${invoice['totalAmount']}');
    if (invoiceTotal != null) {
      return _formatAmount(
        invoice['unit'] == 'minor' ? invoiceTotal / 100 : invoiceTotal,
      );
    }
    final breakdownTotal = num.tryParse('${breakdown['totalAmount']}');
    if (breakdownTotal != null) {
      return _formatAmount(
        fareData['unit'] == 'minor' || raw['amountUnit'] == 'minor'
            ? breakdownTotal / 100
            : breakdownTotal,
      );
    }
    // The driver trip's own total (already after any coupon).
    final fareTotal = num.tryParse('${fareData['totalAmount']}');
    if (fareTotal != null) {
      return _formatAmount(
        fareData['unit'] == 'minor' ? fareTotal / 100 : fareTotal,
      );
    }
    final details = _fareDetails;
    final detailsTotal = num.tryParse('${details['totalFare']}');
    if (detailsTotal != null) {
      return _formatAmount(
        details['unit'] == 'minor' ? detailsTotal / 100 : detailsTotal,
      );
    }
    final fare = _map(raw['fare']);
    final pricing = _map(raw['pricing']);
    final payout = _map(raw['payout'] ?? raw['driverPayout']);
    final payment = _map(raw['payment']);
    final explicitAmount =
        raw['amount'] ??
        raw['totalAmount'] ??
        raw['totalFare'] ??
        raw['estimatedAmount'] ??
        raw['driverAmount'] ??
        payout['amount'] ??
        payment['amount'] ??
        pricing['amount'];
    final value = explicitAmount ?? fare['amount'];
    final amount = num.tryParse(value?.toString() ?? '');
    if (amount == null) return _text(value);
    final unit =
        (raw['amountUnit'] ??
                payout['unit'] ??
                payment['unit'] ??
                pricing['unit'] ??
                fare['unit'])
            ?.toString()
            .toLowerCase();
    final display = unit == 'minor' ? amount / 100 : amount;
    return display.toStringAsFixed(display % 1 == 0 ? 0 : 2);
  }

  /// The trip API's `fareDetails`; empty when absent or marked unavailable.
  Map<String, dynamic> get _fareDetails {
    final details = _map(raw['fareDetails']);
    return details['available'] == false ? const {} : details;
  }

  /// Fare breakdown row names, by the server's field name.
  static const _fareLabels = {
    'tripFare': 'Trip Fare',
    'baseFare': 'Base Fare',
    'distanceFare': 'Distance Fare',
    'distanceCharge': 'Distance Fare',
    'fuel': 'Fuel Charge',
    'fuelCharge': 'Fuel Charge',
    'toll': 'Toll Charge',
    'tollCharge': 'Toll Charge',
    'weightCharge': 'Weight Charge',
    'goodsHandlingCharge': 'Goods Handling',
    'fragileHandlingCharge': 'Fragile Handling',
    'loaderCharge': 'Loader Charge',
    'extraStopCharge': 'Extra Stops',
    'extraStopsCharge': 'Extra Stops',
    'additionalStopCharge': 'Extra Stops',
    'multiStopCharge': 'Extra Stops',
    'stopCharge': 'Extra Stops',
    'stopsCharge': 'Extra Stops',
    'extra_stop_charge': 'Extra Stops',
    'extra_stops': 'Extra Stops',
    'protectionCharge': 'Protection Charge',
    'insuranceCharge': 'Protection Charge',
    'commission': 'Platform',
    'platform': 'Platform',
    'platformFee': 'Platform',
    'platformCharge': 'Platform',
    'movezoFee': 'MoveZo Fee',
    'convenienceFee': 'Convenience Fee',
    'gst': 'GST',
    'gstAmount': 'GST',
    'smartReturn': 'Smart Return Saver',
    'smartReturnDiscount': 'Smart Return Saver',
    'returnCredit': 'Smart Return Saver',
    'waitAndSave': 'Wait and Save Discount',
    'waitAndSaveDiscount': 'Wait and Save Discount',
    'capacityShare': 'Capacity Share Discount',
    'capacityShareDiscount': 'Capacity Share Discount',
    'ecoDelivery': 'Eco Delivery Discount',
    'ecoDeliveryDiscount': 'Eco Delivery Discount',
    'discount': 'Discount',
  };

  /// Numbers in a breakdown that are not charges of their own.
  static final _notACharge = RegExp(
    r'(^total|total$|totalamount|totalfare|payable|receivable|earning|'
    r'withouttax|rate$|percent$|minutes$|km$|kg$|id$|count$|version$)',
    caseSensitive: false,
  );

  /// The rows of the fare breakdown, in rupees (savings are negative): the
  /// trip API's `fareBreakdown.items`, else its `fareDetails`, else a keyed
  /// breakdown or fare snapshot. Empty when the server sent none; nothing is
  /// calculated on the device.
  List<({String label, num amount})> get fareLines {
    final lines = _withStopCharge(_fareLinesWithoutCoupon);
    final discount = couponDiscount;
    if (lines.isEmpty || discount <= 0) return lines;
    // The server's own coupon row is kept; else one is added.
    if (lines.any((line) => line.label.toLowerCase().contains('coupon'))) {
      return lines;
    }
    final code = couponCode;
    return [
      ...lines,
      (label: code.isEmpty ? 'Coupon' : 'Coupon $code', amount: -discount),
    ];
  }

  /// Adds the extra-stop charge as its own row when the server sent it
  /// outside the listed rows (and none of them is a stop row), just before
  /// the platform and tax rows. Nothing is calculated on the device.
  List<({String label, num amount})> _withStopCharge(
    List<({String label, num amount})> lines,
  ) {
    if (lines.isEmpty ||
        lines.any((line) => line.label.toLowerCase().contains('stop'))) {
      return lines;
    }
    final fareData = _map(raw['fare']);
    final minor = fareData['unit'] == 'minor' || raw['amountUnit'] == 'minor';
    num? charge;
    for (final source in [
      _map(raw['fareBreakdown']),
      _map(fareData['breakdown']),
      _fareDetails,
      fareData,
      _map(raw['pricing']),
      _map(raw['fareSnapshot'] ?? fareData['snapshot']),
    ]) {
      for (final key in const [
        'extraStopCharge',
        'extraStopsCharge',
        'additionalStopCharge',
        'multiStopCharge',
        'stopCharge',
        'stopsCharge',
        'extraStopChargePaise',
        'stopChargePaise',
      ]) {
        final value = num.tryParse('${source[key] ?? ''}');
        if (value == null || value <= 0) continue;
        charge = key.endsWith('Paise')
            ? value / 100
            : (minor ? value / 100 : value);
        break;
      }
      if (charge != null) break;
    }
    if (charge == null) return lines;
    final at = lines.indexWhere((line) {
      final label = line.label.toLowerCase();
      return label.contains('platform') ||
          label.contains('gst') ||
          label.contains('fee');
    });
    return [...lines]..insert(at < 0 ? lines.length : at, (
      label: 'Extra Stops',
      amount: charge,
    ));
  }

  /// The coupon the trip was booked with (`fare.promoCode`).
  Map<String, dynamic> get _promo {
    final fareData = _map(raw['fare']);
    final promo = _map(fareData['promoCode'] ?? raw['promoCode']);
    return promo['applied'] == false ? const {} : promo;
  }

  String get couponCode => _text(_promo['code'], '');

  /// Coupon savings in rupees; 0 when no coupon applies. The total is
  /// already after it: it is shown as its own row, never taken off again.
  num get couponDiscount {
    final fareData = _map(raw['fare']);
    final value = num.tryParse(
      '${_promo['discountAmount'] ?? fareData['discountAmount'] ?? raw['discountAmount'] ?? ''}',
    );
    if (value == null || value <= 0) return 0;
    return fareData['unit'] == 'minor' ? value / 100 : value;
  }

  /// The total before the coupon (`fare.totalAmountBeforePromo`), when a
  /// coupon applies.
  String? get fareBeforePromo {
    if (couponDiscount <= 0) return null;
    final fareData = _map(raw['fare']);
    final value = num.tryParse('${fareData['totalAmountBeforePromo'] ?? ''}');
    if (value == null) return null;
    return _formatAmount(fareData['unit'] == 'minor' ? value / 100 : value);
  }

  List<({String label, num amount})> get _fareLinesWithoutCoupon {
    final fareData = _map(raw['fare']);
    final pricing = _map(raw['pricing']);
    final details = _fareDetails;
    final minor = fareData['unit'] == 'minor' || raw['amountUnit'] == 'minor';

    final fromItems = _itemLines();
    if (fromItems.isNotEmpty) return fromItems;

    final fromDetails = _detailLines(details);
    if (fromDetails.isNotEmpty) return fromDetails;

    final snapshot = _map(
      raw['fareSnapshot'] ?? fareData['snapshot'] ?? fareData['fareSnapshot'],
    );
    // Explicit breakdowns show every charge they list; snapshots and pricing
    // also hold rates and settings, so only known charges are read from them.
    for (final (source, listAll) in [
      (details['breakdown'], true),
      (raw['fareBreakdown'], true),
      (fareData['breakdown'], true),
      (pricing['breakdown'], true),
      (snapshot['breakdown'], true),
      (snapshot, false),
      (pricing, false),
    ]) {
      final map = _map(source);
      final lines = _breakdownLines(
        map,
        minor: minor || map['unit'] == 'minor',
        listAll: listAll,
      );
      if (lines.isNotEmpty) return lines;
    }
    return const [];
  }

  /// Whether the server listed every row of the fare (`items` or
  /// `fareDetails`), so none needs adding.
  bool get hasCompleteFare =>
      _itemLines().isNotEmpty || _detailLines(_fareDetails).isNotEmpty;

  /// `fareBreakdown.items`: `{code, label, amount}` rows, as the server
  /// names and orders them.
  List<({String label, num amount})> _itemLines() {
    final fareData = _map(raw['fare']);
    for (final source in [raw['fareBreakdown'], fareData['breakdown']]) {
      final breakdown = _map(source);
      final items = breakdown['items'];
      if (breakdown['available'] == false || items is! List) continue;
      final scale = fareData['unit'] == 'minor' ? 100 : 1;
      final rows = [
        for (final item in items.map(_map))
          (
            code: _text(item['code'], ''),
            label: _text(item['label'] ?? item['code'], ''),
            amount: (num.tryParse('${item['amount'] ?? ''}') ?? 0) / scale,
          ),
      ];
      final corrections = scale == 1
          ? _paiseDistanceFare(rows, breakdown['totalAmount'])
          : const <String, num>{};
      final lines = <({String label, num amount})>[];
      for (final row in rows) {
        final amount = corrections[row.code] ?? row.amount;
        if (amount == 0 || row.label.isEmpty) continue;
        lines.add((label: row.label, amount: amount));
      }
      if (lines.isNotEmpty) return lines;
    }
    return const [];
  }

  /// TODO(backend): GET /trips/{id} sends `distance_fare` in paise inside a
  /// rupee breakdown (2292 for ₹22.92), with a huge negative `fare_adjustment`
  /// hiding it. Returns the two corrected amounts, by item code, only when the
  /// mistake is certain: the adjustment is bigger than the whole fare, and
  /// reading the distance fare as paise leaves it a rounding amount (under
  /// ₹1). The total never changes; correct data is left as sent.
  Map<String, num> _paiseDistanceFare(
    List<({String code, String label, num amount})> rows,
    dynamic total,
  ) {
    num? of(String code) {
      for (final row in rows) {
        if (row.code == code) return row.amount;
      }
      return null;
    }

    final distance = of('distance_fare');
    final adjustment = of('fare_adjustment');
    final fare = num.tryParse('${total ?? ''}');
    if (distance == null || adjustment == null || fare == null) {
      return const {};
    }
    final rupees = distance / 100;
    // Cents avoid floating point leftovers such as 0.0700000001.
    final rest = ((adjustment + distance - rupees) * 100).round() / 100;
    if (adjustment >= 0 || -adjustment <= fare || rest.abs() >= 1) {
      return const {};
    }
    return {'distance_fare': rupees, 'fare_adjustment': rest};
  }

  List<({String label, num amount})> _detailLines(
    Map<String, dynamic> details,
  ) {
    final scale = details['unit'] == 'minor' ? 100 : 1;
    num? read(List<String> keys) {
      for (final key in keys) {
        final value = num.tryParse('${details[key] ?? ''}');
        if (value != null) return value / scale;
      }
      return null;
    }

    final trip = read(const ['tripFare', 'baseFare']);
    final fee = read(const ['movezoFee', 'platformFee', 'convenienceFee']);
    final tax = _map(details['tax']);
    final taxAmount = tax.isEmpty
        ? read(const ['tax', 'gst', 'serviceTax'])
        : num.tryParse('${tax['amount'] ?? ''}');
    return [
      if (trip != null) (label: 'Trip Fare', amount: trip),
      if (fee != null) (label: 'MoveZo Fee', amount: fee),
      if (taxAmount != null)
        (
          label: _taxLabel(tax),
          amount: tax.isEmpty ? taxAmount : taxAmount / scale,
        ),
    ];
  }

  String _taxLabel(Map<String, dynamic> tax) {
    final type = _text(tax['type'], 'GST');
    final rate = num.tryParse('${tax['ratePercent'] ?? tax['rate'] ?? ''}');
    return rate == null ? type : '$type (${formatAmount(rate)}%)';
  }

  List<({String label, num amount})> _breakdownLines(
    Map<String, dynamic> source, {
    required bool minor,
    required bool listAll,
  }) {
    final lines = <String, num>{};
    void add(String key, dynamic value, {bool saving = false}) {
      var name = key;
      var scale = minor ? 100 : 1;
      if (name.endsWith('Paise')) {
        name = name.substring(0, name.length - 'Paise'.length);
        scale = 100;
      }
      if (_notACharge.hasMatch(name)) return;
      final known = _fareLabels[name];
      if (known == null && !listAll) return;
      var amount = num.tryParse('${value ?? ''}');
      if (amount == null || amount == 0) return;
      amount = amount / scale;
      if (saving ||
          name.toLowerCase().contains('discount') ||
          name == 'returnCredit') {
        amount = -amount.abs();
      }
      final words = name
          .replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}')
          .replaceAll('_', ' ');
      final label =
          known ??
          (words.isEmpty
              ? words
              : '${words[0].toUpperCase()}${words.substring(1)}');
      lines.putIfAbsent(label, () => amount!);
    }

    for (final entry in source.entries) {
      if (entry.key == 'discounts') {
        for (final saving in _map(entry.value).entries) {
          add(saving.key, saving.value, saving: true);
        }
      } else if (entry.key == 'tax' && entry.value is Map) {
        final tax = _map(entry.value);
        final amount = num.tryParse('${tax['amount'] ?? ''}');
        if (amount != null && amount != 0) {
          lines[_taxLabel(tax)] = minor ? amount / 100 : amount;
        }
      } else {
        add(entry.key, entry.value);
      }
    }
    return [
      for (final line in lines.entries) (label: line.key, amount: line.value),
    ];
  }

  /// DA-08: the fare split into the pickup and drop parts (formatted, no
  /// ₹), when the backend sends both; null otherwise, and the popups show
  /// the total alone. Never derived on the device.
  ({String pickup, String drop})? get fareSplit {
    final fareData = _map(raw['fare']);
    final sources = [
      _map(raw['fareBreakdown'] ?? fareData['breakdown']),
      fareData,
      _map(raw['payout'] ?? raw['driverPayout']),
      _map(raw['pricing']),
      raw,
    ];
    num? find(List<String> keys) {
      for (final source in sources) {
        for (final key in keys) {
          final value = num.tryParse('${source[key] ?? ''}');
          if (value != null) {
            final minor =
                source['unit'] == 'minor' ||
                fareData['unit'] == 'minor' ||
                raw['amountUnit'] == 'minor';
            return minor ? value / 100 : value;
          }
        }
      }
      return null;
    }

    final pickup = find(const [
      'pickupAmount',
      'pickupFare',
      'pickupEarning',
      'pickupCharge',
    ]);
    final drop = find(const [
      'dropAmount',
      'dropFare',
      'dropEarning',
      'dropCharge',
    ]);
    if (pickup == null || drop == null) return null;
    return (pickup: _formatAmount(pickup), drop: _formatAmount(drop));
  }

  String _formatAmount(num value) => formatAmount(value);

  /// Indian grouping, paise only when present: 1420 -> "1,420",
  /// 125000.5 -> "1,25,000.50".
  /// Server-calculated waiting charge from the completed trip's fare
  /// snapshot (driver-trip-waiting-time-frontend.html): pickup arrival to
  /// trip start, and drop arrival to completion. Null when not present.
  /// Display only: never recalculated from the app's waiting timer.
  ({int pickupMinutes, int dropMinutes, num chargeRupees})? get waitingCharge {
    final fare = _map(raw['fare']);
    for (final source in [
      _map(raw['fareSnapshot']),
      _map(fare['snapshot']),
      _map(fare['fareSnapshot']),
      fare,
      raw,
    ]) {
      final addon = _map(_map(source['addons'])['waiting']);
      final paise = num.tryParse(
        (source['waitingChargePaise'] ??
                addon['amountPaise'] ??
                addon['chargePaise'] ??
                '')
            .toString(),
      );
      final pickupMin = int.tryParse(
        (source['pickupWaitingMinutes'] ?? addon['pickupMinutes'] ?? '')
            .toString(),
      );
      final dropMin = int.tryParse(
        (source['dropWaitingMinutes'] ?? addon['dropMinutes'] ?? '').toString(),
      );
      if (paise == null && pickupMin == null && dropMin == null) continue;
      return (
        pickupMinutes: pickupMin ?? 0,
        dropMinutes: dropMin ?? 0,
        chargeRupees: (paise ?? 0) / 100,
      );
    }
    return null;
  }

  static String formatAmount(num value) => NumberFormat(
    value % 1 == 0 ? '#,##,##0' : '#,##,##0.00',
    'en_IN',
  ).format(value);

  String get distance {
    final value = raw['distanceFromDriverKm'] ?? route['distanceKm'];
    return _kmText(value);
  }

  String get tripDistance {
    final value =
        route['tripDistanceKm'] ??
        route['distanceKm'] ??
        raw['tripDistanceKm'] ??
        raw['distanceKm'];
    return _kmText(value);
  }

  /// "4.2 KM": one decimal, whatever precision the server sends.
  static String _kmText(dynamic value) {
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty) return '—';
    final km = double.tryParse(text);
    return '${km == null ? text : km.toStringAsFixed(1)} KM';
  }

  /// [tripDistance], else (order history sends no distance) the
  /// straight-line pickup-to-drop distance, marked approximate ("≈ 4.3 KM").
  String get orderDistance {
    final given = tripDistance;
    if (given != '—') return given;
    final from = pickupPoint;
    final to = dropPoint;
    if (from == null || to == null) return '—';
    final km = straightLineKm(from, to);
    return '≈ ${km < 10 ? km.toStringAsFixed(1) : km.round()} KM';
  }

  /// Great-circle (haversine) distance between two points, in km.
  static double straightLineKm(TripGeoPoint a, TripGeoPoint b) {
    const earthRadiusKm = 6371.0;
    double rad(double degrees) => degrees * math.pi / 180;
    final dLat = rad(b.latitude - a.latitude);
    final dLng = rad(b.longitude - a.longitude);
    final h =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(a.latitude)) *
            math.cos(rad(b.latitude)) *
            math.pow(math.sin(dLng / 2), 2);
    return 2 * earthRadiusKm * math.asin(math.sqrt(h));
  }

  // --- The two legs of a request: the driver to the pickup, then the
  // pickup to the drop (offer: route.pickup.distanceFromDriverKm and
  // route.tripDistanceKm).

  /// Average speed of a truck in city traffic, for leg times the backend
  /// doesn't send.
  static const double averageSpeedKmh = 23.3;

  /// Driver to pickup, in km.
  double? get pickupLegKm => _double(
    pickup['distanceFromDriverKm'] ??
        route['distanceFromDriverKm'] ??
        raw['distanceFromDriverKm'],
  );

  /// Pickup to drop, in km.
  double? get tripLegKm => _double(
    route['tripDistanceKm'] ??
        route['distanceKm'] ??
        raw['tripDistanceKm'] ??
        raw['distanceKm'],
  );

  /// Driver to pickup, in minutes: the backend's ETA, else estimated.
  int? get pickupLegMinutes => _minutes(
    pickup['etaMinutes'] ??
        pickup['durationMinutes'] ??
        route['pickupEtaMinutes'] ??
        raw['etaToPickupMinutes'],
    pickupLegKm,
  );

  /// Pickup to drop, in minutes: the backend's duration, else estimated.
  int? get tripLegMinutes => _minutes(
    route['tripDurationMinutes'] ??
        route['durationMinutes'] ??
        raw['tripDurationMinutes'],
    tripLegKm,
  );

  int? _minutes(dynamic given, double? km) {
    final minutes = _double(given);
    if (minutes != null) return minutes.round();
    if (km == null) return null;
    return (km * 60 / averageSpeedKmh).ceil();
  }

  /// Both legs together, when both are known.
  double? get totalKm => pickupLegKm == null || tripLegKm == null
      ? null
      : pickupLegKm! + tripLegKm!;
  int? get totalMinutes => pickupLegMinutes == null || tripLegMinutes == null
      ? null
      : pickupLegMinutes! + tripLegMinutes!;

  /// "48 m", "2 km", "9.7 km", "11.7 km".
  static String kmLabel(double km) {
    if (km < 1) return '${(km * 1000).round()} m';
    final rounded = (km * 10).round() / 10;
    return '${rounded % 1 == 0 ? rounded.toStringAsFixed(0) : rounded.toStringAsFixed(1)} km';
  }

  /// "6 min", "1 h 5 min".
  static String minutesLabel(int minutes) => minutes < 60
      ? '$minutes min'
      : '${minutes ~/ 60} h${minutes % 60 == 0 ? '' : ' ${minutes % 60} min'}';

  /// "2 km · 6 min" (or just the km).
  static String legLabel(double? km, int? minutes) => [
    if (km != null) kmLabel(km),
    if (minutes != null) minutesLabel(minutes),
  ].join(' · ');

  TripGeoPoint? _geoPoint(
    Map<String, dynamic> value, {
    dynamic fallbackLatitude,
    dynamic fallbackLongitude,
  }) {
    final location = _map(value['location']);
    final latitude = _double(
      value['lat'] ??
          value['latitude'] ??
          location['lat'] ??
          location['latitude'] ??
          fallbackLatitude,
    );
    final longitude = _double(
      value['lng'] ??
          value['lon'] ??
          value['longitude'] ??
          location['lng'] ??
          location['lon'] ??
          location['longitude'] ??
          fallbackLongitude,
    );
    if (latitude != null && longitude != null) {
      return _validGeoPoint(latitude, longitude);
    }
    return _geoPointFromCoordinates(
      value['coordinates'] ?? location['coordinates'],
    );
  }

  TripGeoPoint? _geoPointFromCoordinates(dynamic value) {
    if (value is Map) {
      return _geoPoint(Map<String, dynamic>.from(value));
    }
    if (value is! List || value.length < 2) return null;
    // GeoJSON coordinates are always [longitude, latitude].
    final longitude = _double(value[0]);
    final latitude = _double(value[1]);
    if (latitude == null || longitude == null) return null;
    return _validGeoPoint(latitude, longitude);
  }

  TripGeoPoint? _validGeoPoint(double latitude, double longitude) {
    if (latitude < -90 || latitude > 90) return null;
    if (longitude < -180 || longitude > 180) return null;
    return TripGeoPoint(latitude, longitude);
  }

  double? _double(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  List<String> get mediaUrls {
    final media =
        shipment['mediaKeys'] ?? // <-- NEW API response
        epod['media'] ??
        epod['files'] ??
        epod['images'] ??
        delivery['media'] ??
        delivery['files'] ??
        shipment['media'] ??
        shipment['files'] ??
        shipment['images'] ??
        raw['mediaKeys'] ?? // optional fallback
        raw['media'] ??
        raw['uploadedMedia'] ??
        raw['files'] ??
        raw['images'];

    if (media is! List) {
      return const [];
    }

    return media
        .map(ImageUrlUtils.resolve)
        .where((url) => url.isNotEmpty)
        .toList();
  }

  String get deliveryLocationLabel {
    final location = _map(epod['location'] ?? delivery['location']);
    final coordinates = location['coordinates'];
    final latitude = _double(
      raw['latitude'] ?? epod['latitude'] ?? delivery['latitude'],
    );
    final longitude = _double(
      raw['longitude'] ?? epod['longitude'] ?? delivery['longitude'],
    );
    if (latitude != null && longitude != null) {
      return '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';
    }
    if (coordinates is List && coordinates.length >= 2) {
      final lng = _double(coordinates[0]);
      final lat = _double(coordinates[1]);
      if (lat != null && lng != null) {
        return '${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}';
      }
    }
    return dropAddress;
  }

  String get signatureUrl => ImageUrlUtils.resolve(
    raw['signatureUrl'] ??
        raw['signature'] ??
        epod['signatureUrl'] ??
        epod['signature'] ??
        delivery['signatureUrl'],
  );
}
