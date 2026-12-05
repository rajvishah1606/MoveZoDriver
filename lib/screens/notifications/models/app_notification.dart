import '../../../core/services/push_notification_payload.dart';
import '../data/notification_repository.dart';

/// What a notification is about: its tab, label, colour and icon.
enum NotificationType {
  shipment('notifications_tab_shipment', 'notification_shipment_update'),
  wallet('notifications_tab_wallet', 'notification_wallet'),
  promotion('notifications_tab_promotion', 'notification_promotion'),
  update('notifications_tab_update', 'notification_app_update');

  const NotificationType(this.tabKey, this.labelKey);

  /// Translation key of the tab.
  final String tabKey;

  /// Translation key of the small label on the card.
  final String labelKey;

  /// The kind for the server's `type`, e.g. "payout_processed" is wallet
  /// and "in_transit" is shipment. Anything unrecognised is an update.
  static NotificationType of(String serverType) {
    final type = serverType.toLowerCase().replaceAll(RegExp(r'[\s.:-]+'), '_');
    bool has(String pattern) => RegExp(pattern).hasMatch(type);
    if (has('support|ticket')) return update;
    if (has('wallet|payout|payment|settlement|dues|refund|cashback|withdraw')) {
      return wallet;
    }
    if (has('promo|marketing|campaign|coupon|discount|referral')) {
      return promotion;
    }
    if (has(
      'load|trip|booking|shipment|deliver|pickup|shifting|flex|driver|'
      r'(^|_)(pod|eta)($|_)|assigned|transit|arriv|reached|completed|cancel',
    )) {
      return shipment;
    }
    return update;
  }
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    this.createdAt,
    this.isRead = false,
    this.progressStep,
    this.promoCode = '',
    this.labelOverride,
    this.isBid = false,
    this.data = const {},
  });

  /// The steps of the progress track, in order (translation keys).
  static const progressStepKeys = [
    'notification_step_submitted',
    'notification_step_in_review',
    'notification_step_resolution',
    'notification_step_cancel',
  ];

  /// An item of GET /notifications: title, message, type, data and read
  /// state.
  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final data = ApiNotificationRepository.payload(json['data']);
    String text(Iterable<dynamic> values) {
      for (final value in values) {
        final text = value?.toString().trim() ?? '';
        if (text.isNotEmpty && text != 'null') return text;
      }
      return '';
    }

    final serverType = text([json['type'], data['type'], json['category']]);
    final type = NotificationType.of(serverType);
    final isTicket = RegExp('support|ticket').hasMatch(serverType);
    return AppNotification(
      id: text([json['id'], json['notificationId'], json['_id']]),
      type: type,
      isBid: PushNotificationPayload.isBid({...data, 'type': serverType}),
      data: {...data, if (serverType.isNotEmpty) 'type': serverType},
      title: text([json['title'], data['title']]),
      message: text([json['message'], json['body'], data['message']]),
      createdAt: DateTime.tryParse(
        text([json['createdAt'], json['sentAt'], json['created_at']]),
      )?.toLocal(),
      isRead:
          json['isRead'] == true ||
          json['read'] == true ||
          text([json['readAt'], json['read_at']]).isNotEmpty,
      // A support ticket's status is the progress track.
      progressStep: isTicket ? _ticketStep(text([data['status']])) : null,
      promoCode: text([
        data['promoCode'],
        data['couponCode'],
        if (type == NotificationType.promotion) data['code'],
      ]),
      // "App Update" only for the app's own releases.
      labelOverride:
          type == NotificationType.update &&
              !RegExp('app|version|release').hasMatch(serverType.toLowerCase())
          ? 'notifications_tab_update'
          : null,
    );
  }

  /// Null (no track) for a status that isn't one of the steps, including a
  /// cancelled ticket, which never reached the steps before "Cancel".
  static int? _ticketStep(String status) =>
      switch (status.toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_')) {
        'submitted' || 'open' || 'new' => 0,
        'in_review' || 'in_progress' || 'under_review' => 1,
        'resolved' || 'resolution' || 'closed' => 2,
        _ => null,
      };

  final String id;
  final NotificationType type;
  final String title;
  final String message;
  final DateTime? createdAt;
  final bool isRead;

  /// Last reached step (an index of [progressStepKeys]); null for a
  /// notification without a progress track.
  final int? progressStep;

  /// A code shown highlighted after the message; empty when there is none.
  final String promoCode;

  /// A label other than the type's own.
  final String? labelOverride;

  /// About one of the driver's bids: tapping it opens My Bids.
  final bool isBid;

  /// What the server sent with it (and its type): decides the screen a tap
  /// opens.
  final Map<String, dynamic> data;

  /// Translation key of the small label on the card.
  String get labelKey => labelOverride ?? type.labelKey;

  AppNotification withRead(bool read) => AppNotification(
    id: id,
    type: type,
    title: title,
    message: message,
    createdAt: createdAt,
    isRead: read,
    progressStep: progressStep,
    promoCode: promoCode,
    labelOverride: labelOverride,
    isBid: isBid,
    data: data,
  );
}
