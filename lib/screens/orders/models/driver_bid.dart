import '../../trip_module/models/trip_offer_data.dart';

/// One of the driver's own bids on a customer request (GET /bids/mine).
class DriverBid {
  const DriverBid({
    required this.id,
    required this.loadId,
    required this.amount,
    required this.status,
    required this.pickup,
    required this.drop,
    this.closesAt,
    this.placedAt,
    this.data = const {},
  });

  final String id;
  final String loadId;

  /// Rupees.
  final num amount;

  /// pending, won, lost or withdrawn.
  final String status;
  final String pickup;
  final String drop;

  /// When bidding on the request closes.
  final DateTime? closesAt;
  final DateTime? placedAt;
  final Map<String, dynamic> data;

  /// Still with the customer: can be re-bid or withdrawn.
  bool get isOpen =>
      status == 'pending' &&
      (closesAt == null || closesAt!.isAfter(DateTime.now()));

  String get amountLabel => '₹${TripOfferData.formatAmount(amount)}';

  /// "23 h", "45 min", or null once closed / when unknown.
  String? closesIn({DateTime? now}) {
    final left = closesAt?.difference(now ?? DateTime.now());
    if (left == null || left.isNegative) return null;
    if (left.inHours >= 1) return '${left.inHours} h';
    return '${left.inMinutes.clamp(1, 59)} min';
  }

  factory DriverBid.fromJson(Map<String, dynamic> json) {
    final load = _map(json['load']);
    final route = _map(json['route'] ?? load['route']);
    final pickup = _map(route['pickup'] ?? json['pickup'] ?? load['pickup']);
    final drop = _map(route['drop'] ?? json['drop'] ?? load['drop']);
    return DriverBid(
      id: _text(json['id'] ?? json['bidId']),
      loadId: _text(json['loadId'] ?? load['id']),
      amount: _amount(json),
      status: _text(json['status'], 'pending').toLowerCase(),
      pickup: _text(pickup['address'] ?? json['pickupAddress']),
      drop: _text(drop['address'] ?? json['dropAddress']),
      closesAt: _date(
        json['closesAt'] ??
            json['biddingClosesAt'] ??
            json['expiresAt'] ??
            load['biddingClosesAt'] ??
            load['bidExpiresAt'] ??
            load['expiresAt'],
      ),
      placedAt: _date(json['updatedAt'] ?? json['createdAt']),
      data: json,
    );
  }

  /// `amount` in rupees; minor units when the response says so.
  static num _amount(Map<String, dynamic> json) {
    final minor = json['amountMinor'] ?? json['amountPaise'];
    if (minor != null) return (num.tryParse(minor.toString()) ?? 0) / 100;
    final amount = num.tryParse(json['amount']?.toString() ?? '') ?? 0;
    return json['unit'] == 'minor' || json['currencyUnit'] == 'minor'
        ? amount / 100
        : amount;
  }

  static Map<String, dynamic> _map(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : const {};

  static String _text(dynamic value, [String fallback = '']) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty || text == 'null' ? fallback : text;
  }

  static DateTime? _date(dynamic value) =>
      DateTime.tryParse(value?.toString() ?? '')?.toLocal();
}
