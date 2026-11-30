import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';

/// Refer & Earn: the code to share and how the driver's referrals are doing.
class ReferralSummary {
  const ReferralSummary({
    this.code = '',
    this.inviteLink = '',
    this.totalEarningsPoints = 0,
    this.successfulReferrals = 0,
    this.pendingRewards = 0,
  });

  final String code;

  /// Link to share; empty until the backend sends one (then only the code
  /// is shared).
  final String inviteLink;
  final num totalEarningsPoints;
  final int successfulReferrals;
  final int pendingRewards;

  ReferralSummary withCode(String fallback) => ReferralSummary(
    code: code.isNotEmpty ? code : fallback,
    inviteLink: inviteLink,
    totalEarningsPoints: totalEarningsPoints,
    successfulReferrals: successfulReferrals,
    pendingRewards: pendingRewards,
  );
}

class ReferralRepository {
  ReferralRepository({ApiService? apiService})
    : _api = apiService ?? ApiService();
  final ApiService _api;

  /// GET /referrals/me. With no referral API yet (404), an empty summary.
  Future<ReferralSummary> summary() async {
    try {
      final response = await _api.get(
        ApiEndpoints.referrals,
        requiresAuth: true,
      );
      dynamic data = response is Map ? response['data'] ?? response : null;
      if (data is Map && data['summary'] is Map) data = data['summary'];
      if (data is! Map) return const ReferralSummary();
      String text(List<String> keys) {
        for (final key in keys) {
          final value = data[key]?.toString().trim() ?? '';
          if (value.isNotEmpty && value != 'null') return value;
        }
        return '';
      }

      num number(List<String> keys) => num.tryParse(text(keys)) ?? 0;
      return ReferralSummary(
        code: text(['referralCode', 'code']),
        inviteLink: text(['inviteLink', 'shareLink', 'link', 'url']),
        totalEarningsPoints: number([
          'totalEarningsPoints',
          'totalEarnings',
          'earnedPoints',
          'points',
        ]),
        successfulReferrals: number([
          'successfulReferrals',
          'successful',
          'completed',
        ]).toInt(),
        pendingRewards: number([
          'pendingRewards',
          'pending',
          'pendingReferrals',
        ]).toInt(),
      );
    } on ApiException catch (error) {
      if (error.statusCode == 404) return const ReferralSummary();
      rethrow;
    }
  }
}
