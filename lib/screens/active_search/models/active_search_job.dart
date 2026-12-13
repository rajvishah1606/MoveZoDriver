/// What kind of job an Active Job Search item is.
enum ActiveJobKind {
  delivery,

  /// A full-truck-load delivery booked for later (`type: ftl`).
  scheduledDelivery,
  officeShifting,
  homeShifting,
}

/// One item of GET /loads/active-search: a nearby delivery or a scheduled
/// shifting request the driver can accept.
class ActiveSearchJob {
  const ActiveSearchJob({
    required this.key,
    required this.kind,
    required this.id,
    required this.requestId,
    required this.bookingId,
    required this.status,
    required this.pickup,
    required this.drop,
    this.scheduledAt,
    this.distanceKm,
    this.vehicleClass = '',
    this.deadline,
    this.fare,
    this.earning,
    this.pickupFare,
    this.dropFare,
    this.pickupArea = '',
    this.dropArea = '',
    this.tripDistanceKm,
    this.raw = const {},
  });

  /// The feed row as received.
  final Map<String, dynamic> raw;

  /// DA-01: the pickup and drop parts of the fare, when the feed has them.
  final num? pickupFare;
  final num? dropFare;

  /// DA-01: short place names ("Andheri East"), from the area / city, else
  /// the first part of the address.
  final String pickupArea;
  final String dropArea;

  /// Pickup to drop, when the feed has it.
  final double? tripDistanceKm;

  /// Unique across loads and shifting requests (`searchItemId`).
  final String key;
  final ActiveJobKind kind;

  /// Load id (deliveries are accepted by it).
  final String id;

  /// Shifting request id (shifting is accepted by it).
  final String requestId;

  /// Shown as "Request #…".
  final String bookingId;
  final String status;
  final String pickup;
  final String drop;
  final DateTime? scheduledAt;

  /// From the driver to the pickup.
  final double? distanceKm;
  final String vehicleClass;

  /// The offer expires (`offerExpiresAt`, else `searchExpiresAt`).
  final DateTime? deadline;

  /// Estimated fare in rupees, when the feed has one.
  final num? fare;

  /// What the partner earns on it, when the feed says (not the customer's
  /// total).
  final num? earning;

  /// Booked for later (not "Available Now"). DA-06: still open to a driver
  /// who is on a job.
  bool get isFutureJob =>
      kind == ActiveJobKind.scheduledDelivery ||
      (scheduledAt?.isAfter(DateTime.now()) ?? false);

  bool get isShifting =>
      kind == ActiveJobKind.officeShifting ||
      kind == ActiveJobKind.homeShifting;

  /// The id the accept endpoint takes.
  String get acceptId => isShifting ? requestId : id;

  /// "Request #…": the booking id, else the load or request id.
  String get reference => [
    bookingId,
    id,
    requestId,
  ].firstWhere((value) => value.isNotEmpty, orElse: () => '');

  /// The accepted delivery as the trip screens read it, until the trip's own
  /// details are loaded.
  Map<String, dynamic> tripData(String tripId) {
    Map<String, dynamic> stop(dynamic value, String address) => {
      if (value is Map) ...Map<String, dynamic>.from(value),
      if (address.isNotEmpty) 'address': address,
    };
    return {
      ...raw,
      'loadId': id,
      'tripId': tripId,
      'pickup': stop(raw['pickup'] ?? raw['pickupLocation'], pickup),
      'drop': stop(raw['drop'] ?? raw['dropLocation'], drop),
    }..remove('status'); // The search status, not the trip's.
  }

  static String _text(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text == 'null' ? '' : text;
  }

  /// An address given as text, or an object holding one (address,
  /// formattedAddress, label, name or city).
  static String addressOf(dynamic value) {
    if (value is String) return value.trim();
    if (value is! Map) return '';
    for (final key in const [
      'address',
      'formattedAddress',
      'label',
      'name',
      'city',
    ]) {
      final candidate = value[key];
      if (candidate is String && candidate.trim().isNotEmpty) {
        return candidate.trim();
      }
      if (candidate is Map) return addressOf(candidate);
    }
    // Nested a level deeper, e.g. {location: {formattedAddress: …}}.
    for (final nested in value.values.whereType<Map>()) {
      final address = addressOf(nested);
      if (address.isNotEmpty) return address;
    }
    return '';
  }

  static DateTime? _date(dynamic value) =>
      DateTime.tryParse(_text(value))?.toLocal();

  static double? _number(dynamic value) =>
      value is num ? value.toDouble() : double.tryParse(_text(value));

  /// Rupees from a number, or from `{amount, currency, unit}`.
  static double? _money(dynamic value) {
    if (value is! Map) return _number(value);
    final amount = _number(value['amount']);
    return amount != null && value['unit'] == 'minor' ? amount / 100 : amount;
  }

  /// A short place name for a pickup / drop value.
  static String areaOf(dynamic value) {
    if (value is Map) {
      for (final key in const ['area', 'locality', 'city', 'district']) {
        final text = _text(value[key]);
        if (text.isNotEmpty) return text;
      }
      for (final nested in value.values.whereType<Map>()) {
        final area = areaOf(nested);
        if (area.isNotEmpty) return area;
      }
    }
    return addressOf(value).split(',').first.trim();
  }

  factory ActiveSearchJob.fromJson(Map<String, dynamic> json) {
    final jobType = _text(json['jobType']).toLowerCase();
    final kind = switch (jobType) {
      'office_shifting' => ActiveJobKind.officeShifting,
      'home_shifting' => ActiveJobKind.homeShifting,
      _ =>
        _text(json['type']).toLowerCase() == 'ftl'
            ? ActiveJobKind.scheduledDelivery
            : ActiveJobKind.delivery,
    };
    final id = _text(json['id']);
    final requestId = _text(json['requestId']);
    final bookingId = _text(json['bookingId']);
    final searchItemId = _text(json['searchItemId']);
    return ActiveSearchJob(
      raw: json,
      key: searchItemId.isNotEmpty
          ? searchItemId
          : '$jobType:${[id, requestId, bookingId].firstWhere((v) => v.isNotEmpty, orElse: () => '')}',
      kind: kind,
      id: id,
      requestId: requestId,
      bookingId: bookingId,
      status: _text(json['status']),
      pickup: addressOf(json['pickup'] ?? json['pickupLocation']),
      drop: addressOf(json['drop'] ?? json['dropLocation']),
      scheduledAt: _date(json['scheduledAt']),
      distanceKm: _number(
        json['distanceFromDriverKm'] ?? json['distanceToPickupKm'],
      ),
      vehicleClass: _text(json['vehicleClass']),
      deadline: _date(json['offerExpiresAt'] ?? json['searchExpiresAt']),
      fare: _money(
        json['estimatedFare'] ??
            json['fare'] ??
            json['price'] ??
            json['amount'],
      ),
      earning: _number(
        json['estimatedEarning'] ??
            json['partnerEarning'] ??
            json['partnerAmount'] ??
            json['driverEarning'] ??
            json['estimatedPartnerAmount'] ??
            (json['fareSnapshot'] is Map
                ? (json['fareSnapshot'] as Map)['partnerAmount']
                : null),
      ),
      pickupFare: _number(
        json['pickupAmount'] ?? json['pickupFare'] ?? json['pickupEarning'],
      ),
      dropFare: _number(
        json['dropAmount'] ?? json['dropFare'] ?? json['dropEarning'],
      ),
      pickupArea: areaOf(json['pickup'] ?? json['pickupLocation']),
      dropArea: areaOf(json['drop'] ?? json['dropLocation']),
      tripDistanceKm: _number(
        json['tripDistanceKm'] ?? json['routeDistanceKm'] ?? json['distanceKm'],
      ),
    );
  }

  /// The feed's rows, one per job (later rows replace earlier duplicates).
  static List<ActiveSearchJob> listFrom(dynamic response) {
    final data = response is Map ? response['data'] : response;
    final rows = data is List
        ? data
        : data is Map && data['items'] is List
        ? data['items'] as List
        : const [];
    final unique = <String, ActiveSearchJob>{};
    for (final row in rows.whereType<Map>()) {
      final job = ActiveSearchJob.fromJson(Map<String, dynamic>.from(row));
      unique[job.key] = job;
    }
    return unique.values.toList();
  }
}
