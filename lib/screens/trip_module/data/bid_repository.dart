import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../orders/models/driver_bid.dart';

/// A driver's bid on a bid-type load.
class TripBid {
  const TripBid({
    required this.loadId,
    required this.amount,
    required this.loaderCount,
    this.loaders = const [],
  });
  final String loadId;
  final num amount;
  final int loaderCount;

  /// Name and phone of each loader the driver brings.
  final List<({String name, String phone})> loaders;
}

class BidResult {
  const BidResult({required this.sent, this.messageKey});
  final bool sent;

  /// Translation key explaining a failure.
  final String? messageKey;
}

/// Sends bids ([ApiBidRepository]); [PendingBidRepository] refuses every
/// bid, for previews without a backend.
abstract class BidRepository {
  Future<BidResult> sendBid(TripBid bid);
}

/// The bidding API: place (or re-place) a bid, list the driver's bids and
/// withdraw one.
class ApiBidRepository implements BidRepository {
  const ApiBidRepository({this.apiService});

  final ApiService? apiService;
  ApiService get _api => apiService ?? ApiService();

  static void _check(dynamic response) {
    if (response is! Map ||
        response['status'] == false ||
        response['success'] == false) {
      throw ApiException(statusCode: 0, message: 'bid_failed');
    }
  }

  /// POST /loads/{id}/bids. A new amount for the same load is a re-bid.
  @override
  Future<BidResult> sendBid(TripBid bid) async {
    try {
      final loaders = [
        for (final loader in bid.loaders) '${loader.name} ${loader.phone}',
      ];
      _check(
        await _api.post(ApiEndpoints.placeBid(bid.loadId), {
          'amount': bid.amount,
          'bidType': 'custom',
          if (bid.loaderCount > 0)
            'note': ['Loaders: ${bid.loaderCount}', ...loaders].join(', '),
        }, requiresAuth: true),
      );
      return const BidResult(sent: true);
    } on ApiException catch (error) {
      return BidResult(
        sent: false,
        messageKey: error.message.isEmpty ? 'bid_failed' : error.message,
      );
    } catch (_) {
      return const BidResult(sent: false, messageKey: 'bid_failed');
    }
  }

  /// The driver's bids still with customers (GET /bids/mine?status=pending).
  Future<List<DriverBid>> myBids({String status = 'pending'}) async {
    final response = await _api.get(
      '${ApiEndpoints.myBids}?status=$status&page=1&limit=20',
      requiresAuth: true,
    );
    _check(response);
    final data = (response as Map)['data'];
    final items = data is List
        ? data
        : data is Map
        ? (data['items'] ?? data['bids'] ?? data['results'] ?? const [])
        : const [];
    return [
      for (final item in (items as List).whereType<Map>())
        DriverBid.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  /// POST /bids/{id}/withdraw.
  Future<BidResult> withdraw(String bidId, {String? reason}) async {
    try {
      _check(
        await _api.post(ApiEndpoints.withdrawBid(bidId), {
          'reason': ?reason,
        }, requiresAuth: true),
      );
      return const BidResult(sent: true);
    } on ApiException catch (error) {
      return BidResult(
        sent: false,
        messageKey: error.message.isEmpty
            ? 'bid_withdraw_failed'
            : error.message,
      );
    } catch (_) {
      return const BidResult(sent: false, messageKey: 'bid_withdraw_failed');
    }
  }
}

class PendingBidRepository implements BidRepository {
  const PendingBidRepository();

  @override
  Future<BidResult> sendBid(TripBid bid) async =>
      const BidResult(sent: false, messageKey: 'bid_not_available');
}
