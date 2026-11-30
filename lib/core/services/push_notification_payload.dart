import 'dart:convert';

/// Normalizes the different wrapper shapes used by Socket.IO and FCM so both
/// transports feed the same driver request flow.
class PushNotificationPayload {
  PushNotificationPayload._();

  static Map<String, dynamic> normalize(Map<String, dynamic> source) {
    final result = <String, dynamic>{};
    final visited = <Map<dynamic, dynamic>>{};

    void merge(dynamic value) {
      value = _decodeJsonValue(value);
      if (value is! Map || visited.contains(value)) return;
      visited.add(value);
      final map = Map<String, dynamic>.from(value);
      for (final key in const [
        'data',
        'payload',
        'notificationData',
        'offer',
        'offerData',
        'request',
        'booking',
        'load',
        'trip',
      ]) {
        merge(map[key]);
      }
      result.addAll(map);
    }

    merge(source);
    final loadId = extractLoadId(source);
    if (loadId.isNotEmpty) result['loadId'] = loadId;
    return result;
  }

  static bool isLoadOffer(Map<String, dynamic> source) {
    final data = normalize(source);
    final event = _firstText([
      data['event'],
      data['type'],
      data['eventType'],
      data['notificationType'],
      data['notification_type'],
    ]).toLowerCase().replaceAll(RegExp(r'[\s._-]+'), ':');
    if (event.isEmpty) return extractLoadId(data).isNotEmpty;
    return event == 'load:offer' ||
        event == 'new:trip' ||
        event == 'new:request' ||
        event == 'load:new' ||
        event == 'trip:offer' ||
        event.contains('load:offer');
  }

  /// A load offer that says so (`event` / `type`), not one guessed from a
  /// bare `loadId`, which other job messages carry too.
  static bool isNamedLoadOffer(Map<String, dynamic> source) {
    final data = normalize(source);
    return _firstText([
          data['event'],
          data['type'],
          data['eventType'],
          data['notificationType'],
          data['notification_type'],
        ]).isNotEmpty &&
        isLoadOffer(data);
  }

  /// A notification about one of the driver's bids (accepted, rejected,
  /// outbid…), not a new request to bid on.
  static bool isBid(Map<String, dynamic> source) {
    final data = normalize(source);
    final words =
        _firstText([
              data['event'],
              data['type'],
              data['eventType'],
              data['notificationType'],
              data['notification_type'],
            ])
            // "bidRejected" reads as "bid rejected".
            .replaceAllMapped(
              RegExp('([a-z])([A-Z])'),
              (match) => '${match[1]} ${match[2]}',
            )
            .toLowerCase()
            .split(RegExp('[^a-z]+'))
            .toSet();
    return words.intersection(const {
          'bid',
          'bids',
          'bidding',
          'rebid',
          'outbid',
        }).isNotEmpty &&
        words.intersection(const {'new', 'offer', 'request'}).isEmpty;
  }

  /// Flex 15 pushes ("Flex order added"): the driver's active delivery
  /// changed and should be refreshed.
  static bool isFlex(Map<String, dynamic> source) {
    final data = normalize(source);
    final text = _firstText([
      data['event'],
      data['type'],
      data['eventType'],
      data['notificationType'],
      data['notification_type'],
    ]).toLowerCase();
    return text.contains('flex');
  }

  /// Which notification setting covers [source]: 'new_request',
  /// 'payout', 'promotion' or (anything else about a job) 'job_update'.
  static String category(Map<String, dynamic> source) {
    if (isLoadOffer(source)) return 'new_request';
    final data = normalize(source);
    final event = _firstText([
      data['event'],
      data['type'],
      data['eventType'],
      data['category'],
      data['notification_type'],
    ]).toLowerCase();
    if (const [
      'payout',
      'withdraw',
      'wallet',
      'settlement',
      'dues',
    ].any(event.contains)) {
      return 'payout';
    }
    if (const [
      'promo',
      'marketing',
      'campaign',
      'offer:discount',
    ].any(event.contains)) {
      return 'promotion';
    }
    return 'job_update';
  }

  static String extractLoadId(Map<String, dynamic> source) {
    String find(dynamic value, {bool insideLoad = false}) {
      value = _decodeJsonValue(value);
      if (value is! Map) return '';
      final map = Map<String, dynamic>.from(value);
      for (final key in const ['loadId', 'load_id']) {
        final id = map[key]?.toString().trim() ?? '';
        if (id.isNotEmpty) return id;
      }
      if (insideLoad) {
        final id = map['id']?.toString().trim() ?? '';
        if (id.isNotEmpty) return id;
      }
      for (final entry in map.entries) {
        final id = find(entry.value, insideLoad: entry.key == 'load');
        if (id.isNotEmpty) return id;
      }
      return '';
    }

    return find(source);
  }

  static dynamic _decodeJsonValue(dynamic value) {
    if (value is! String) return value;
    final text = value.trim();
    if (!(text.startsWith('{') || text.startsWith('['))) return value;
    try {
      return jsonDecode(text);
    } on FormatException {
      return value;
    }
  }

  static String _firstText(Iterable<dynamic> values) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return '';
  }
}
