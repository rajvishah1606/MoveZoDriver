import 'push_notification_payload.dart';

/// Words for each server event, used when the push or socket event brings no
/// title or message of its own. Keys are the event names with every
/// separator as "_" ("payment.collected" is payment_collected).
/// `load:offer` and `load:new` have the request popup and banner instead,
/// and `flex.hold_tick` repeats too often to announce.
const _eventTexts = <String, (String, String)>{
  'load_queued': ('Job queued', 'A job was added to your queue.'),
  'load_accepted': ('Request accepted', 'This request has been accepted.'),
  'load_unavailable': (
    'Request unavailable',
    'This request is no longer available.',
  ),
  'load_cancelled': ('Job cancelled', 'This job has been cancelled.'),
  'bid_new': ('New bid', 'There is a new bid update.'),
  'bid_updated': ('Bid updated', 'A bid has been updated.'),
  'bid_withdrawn': ('Bid withdrawn', 'A bid has been withdrawn.'),
  'bid_accepted': ('Bid accepted', 'Your bid has been accepted.'),
  'bid_rejected': ('Bid not accepted', 'Your bid was not accepted.'),
  'trip_status': ('Trip update', 'Your trip has been updated.'),
  'trip_next_activated': ('Next trip started', 'Your next trip is now active.'),
  'payment_collected': ('Payment collected', 'A trip payment was collected.'),
  'payout_update': ('Payout update', 'Your payout has been updated.'),
  'dues_cleared': ('Dues cleared', 'Your outstanding dues are cleared.'),
  'flex_job_offer': ('New Flex job', 'A Flex job is waiting for you.'),
  'flex_order_added': (
    'Flex order added',
    'An order was added to your delivery.',
  ),
  'flex_matched': ('Flex order matched', 'A matching order was found.'),
  'flex_pair_changed': (
    'Flex orders changed',
    'Your paired orders have changed.',
  ),
  'flex_send_now': ('Start delivery', 'Send the Flex delivery now.'),
  'flex_hold_started': ('Flex hold started', 'Waiting for a matching order.'),
  'flex_window_expired': (
    'Flex window ended',
    'The Flex matching window has ended.',
  ),
  'flex_zone_warning': ('Flex zone warning', 'Check your delivery zone.'),
  'flex_strike': ('Flex strike', 'A strike was added to your account.'),
  'shifting_request': (
    'New shifting request',
    'Open Movezo Partner to respond.',
  ),
  'shifting_accepted': (
    'Shifting job accepted',
    'The shifting job was accepted.',
  ),
  'shifting_unavailable': (
    'Shifting job unavailable',
    'This shifting job is no longer available.',
  ),
  'shifting_cancelled': (
    'Shifting job cancelled',
    'This shifting job has been cancelled.',
  ),
  'shifting_status': ('Shifting update', 'Your shifting job has been updated.'),
  'vehicle_rc_approved': ('RC approved', 'Your vehicle RC has been approved.'),
  'vehicle_rc_rejected': (
    'RC rejected',
    'Your vehicle RC was rejected. Open it to see why.',
  ),
  'driver_kyc_approved': ('KYC approved', 'Your KYC has been approved.'),
  'driver_kyc_rejected': (
    'KYC rejected',
    'Your KYC was rejected. Update your details and submit again.',
  ),
  // The push never carries the text, so the popup only points to the chat.
  'chat_message': (
    'New message from your customer',
    'Open the trip chat to read it.',
  ),
};

/// A known server event, with what identifies one occurrence of it.
class DriverEvent {
  const DriverEvent._(this.name, this.title, this.message, this.key);

  /// Normalised, e.g. `bid_accepted`; home shifting counts as shifting.
  final String name;
  final String title;
  final String message;

  /// The same for the socket event and the push about it, so only one shows.
  final String key;

  /// A request waiting for an answer: it rings like a new request.
  bool get isShiftingRequest => name == 'shifting_request';

  static String _normalize(Object? value) => '${value ?? ''}'
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[\s.:_-]+'), '_')
      .replaceFirst('home_shifting_', 'shifting_');

  /// The event [data] is about, from [event] (a socket event's name) or the
  /// push's own `event` / `type`; null when it isn't one listed above.
  static DriverEvent? of(Map<String, dynamic> data, {String? event}) {
    final values = PushNotificationPayload.normalize(data);
    var name = [
      event,
      values['event'],
      values['type'],
      values['eventType'],
      values['notificationType'],
    ].map(_normalize).firstWhere(_eventTexts.containsKey, orElse: () => '');
    if (name.isEmpty) return null;
    // `payout:update` with type `dues_cleared`.
    if (name == 'payout_update' &&
        _normalize(values['type']) == 'dues_cleared') {
      name = 'dues_cleared';
    }
    String first(List<String> keys) {
      for (final key in keys) {
        final text = values[key]?.toString().trim() ?? '';
        if (text.isNotEmpty && text != 'null') return text;
      }
      return '';
    }

    final id = first(const [
      'bidId',
      'vehicleId',
      'messageId',
      'tripId',
      'payoutId',
      'paymentId',
      'shipmentId',
      'requestId',
      'loadId',
      'jobId',
      'orderId',
      'id',
    ]);
    final status = first(const ['status', 'tripStatus', 'uiStatus']);
    var (title, message) = _eventTexts[name]!;
    final said = first(const ['message', 'body']);
    if (said.isNotEmpty) {
      message = said;
    } else if (status.isNotEmpty &&
        const {
          'trip_status',
          'payout_update',
          'shifting_status',
        }.contains(name)) {
      message = 'Status: ${status.replaceAll('_', ' ').toLowerCase()}.';
    }
    final heading = first(const ['title']);
    return DriverEvent._(
      name,
      heading.isEmpty ? title : heading,
      message,
      '$name|$id|${status.toLowerCase()}',
    );
  }
}

/// A notification to show as a popup while the app is open. New requests
/// have their own popup, with Accept and Decline.
class PushNotice {
  const PushNotice({
    required this.id,
    required this.title,
    required this.message,
    required this.category,
    this.event = '',
    this.data = const {},
  });

  /// What the notification carried, to open the screen it is about.
  final Map<String, dynamic> data;

  /// The listed server event this is (e.g. `load_cancelled`), when it is one.
  final String event;

  /// The push's message id, so one delivery shows once.
  final String id;
  final String title;
  final String message;

  /// From [PushNotificationPayload.category].
  final String category;

  /// A listed server event gets its words when the push has none. Null when
  /// there is nothing to read (a silent sync message), or for a shifting
  /// request, which opens its own screen from the socket.
  static PushNotice? from({
    required Map<String, dynamic> data,
    String? messageId,
    String? title,
    String? body,
  }) {
    final values = PushNotificationPayload.normalize(data);
    String first(Iterable<dynamic> options) {
      for (final option in options) {
        final text = option?.toString().trim() ?? '';
        if (text.isNotEmpty) return text;
      }
      return '';
    }

    final event = first([values['event'], values['type']]).toLowerCase();
    if (event.contains('shifting') && event.contains('request')) return null;
    final known = DriverEvent.of(data);
    final heading = first([title, values['title'], known?.title]);
    final message = first([
      body,
      values['body'],
      values['message'],
      known?.message,
    ]);
    if (heading.isEmpty && message.isEmpty) return null;
    return PushNotice(
      id: first([messageId, values['notificationId'], '$heading|$message']),
      title: heading,
      message: message,
      category: PushNotificationPayload.category(values),
      event: known?.name ?? '',
      data: data,
    );
  }
}
