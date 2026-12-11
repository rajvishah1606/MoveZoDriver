// lib/core/constants/api_endpoints.dart
class ApiEndpoints {
  static const String baseUrl = 'https://api.movezo.in/api/v3';

  static const String socketBaseUrlLink = 'https://api.movezo.in';

  static const String imageBaseUrl =
      'https://movezo-s3-live.s3.ap-south-1.amazonaws.com/';
  //
  // static const String baseUrl =
  //     'https://jailhouse-quickly-undecided.ngrok-free.dev/api/v3';
  // static const String socketBaseUrlLink =
  //     'https://jailhouse-quickly-undecided.ngrok-free.dev';

  static String get socketBaseUrl {
    final apiUri = Uri.parse(socketBaseUrlLink);
    return Uri(
      scheme: apiUri.scheme,
      host: apiUri.host,
      port: apiUri.hasPort ? apiUri.port : null,
    ).toString();
  }

  // Flex 15 (Wait & Save) driver APIs.
  static const String flexTerms = '$baseUrl/driver/flex/terms';
  static const String flexTermsAccept = '$baseUrl/driver/flex/terms/accept';
  static const String flexOptIn = '$baseUrl/driver/flex/opt-in';
  static String flexOrder(String loadId) =>
      '$baseUrl/driver/flex/orders/$loadId';
  static const String flexStrikes = '$baseUrl/driver/flex/strikes';
  static const String flexStrikeEvidence =
      '$baseUrl/driver/flex/strikes/evidence';
  static String flexStrikeAppeal(String strikeId) =>
      '$baseUrl/driver/flex/strikes/$strikeId/appeal';

  static const String requestOtp = '$baseUrl/auth/otp/request';
  static const String registerDriver = '$baseUrl/auth/register';
  static const String resendOtp = '$baseUrl/auth/otp/resend';
  static const String verifyOtp = '$baseUrl/auth/otp/verify';
  static const String getUserDetails = '$baseUrl/auth/me';
  static const String driverProfile = '$baseUrl/users/me/profile';
  static const String driverProfileImage = '$baseUrl/users/me/profile-image';
  static const String driverLocation = '$baseUrl/users/me/location';

  /// Trip GPS feed: drives the location and ETA in the customer's tracking.
  static String tripTrackingLocation(String tripId) =>
      '$baseUrl/tracking/$tripId/location';

  /// POST `{expiresInHours}`: a no-login tracking link for the trip.
  static String tripTrackingShare(String tripId) =>
      '$baseUrl/tracking/${Uri.encodeComponent(tripId)}/share';

  /// Web page that shows a shared trip (`/t/{token}`).
  static const String publicTrackingPage = 'https://movezo.in/t';
  static const String registerDriverDevice = '$baseUrl/users/me/device';

  /// PUT: Job Alerts / Offer Alerts / payout preferences.
  static const String notificationPreferences =
      '$baseUrl/notifications/preferences';

  /// GET: a page of the account's notifications.
  static String notifications({
    int page = 1,
    int limit = 20,
    bool unreadOnly = false,
  }) => Uri.parse('$baseUrl/notifications')
      .replace(
        queryParameters: {
          'page': '$page',
          'limit': '$limit',
          if (unreadOnly) 'unreadOnly': 'true',
        },
      )
      .toString();

  /// POST `{"notificationIds": [...]}` (or `{"all": true}`): marks them read.
  static const String notificationsRead = '$baseUrl/notifications/read';
  static const String submitKyc = '$baseUrl/users/me/kyc';
  static const String digilockerInitiate = '$submitKyc/digilocker/initiate';
  static const String digilockerStatus = '$submitKyc/digilocker/status';
  static const String digilockerAadhaar =
      '$submitKyc/digilocker/documents/aadhaar';
  static const String digilockerPan = '$submitKyc/digilocker/documents/pan';
  static const String digilockerDrivingLicence =
      '$submitKyc/digilocker/documents/driving-licence';

  /// Which KYC documents (Aadhaar, PAN, licence) are stored, with the path
  /// to fetch each.
  static const String kycDocuments = '$submitKyc/documents';
  static const String verifyPan = '$submitKyc/pan/verify';

  /// Manual Aadhaar: the e-Aadhaar PDF (multipart `document`, up to 10 MB)
  /// is checked by Surepass, else stored for admin review.
  static const String verifyAadhaarManual = '$submitKyc/aadhaar/manual/verify';
  static const String verifyDrivingLicense =
      '$submitKyc/driving-license/verify';
  static const String payoutAccount = '$baseUrl/payouts/account';

  /// Penny-drop check of the saved bank account (or UPI ID) with Surepass.
  static const String verifyPayoutAccount = '$payoutAccount/verify';

  /// Sets the primary payout account (PATCH, body `{method, accountId?}`).
  /// TODO(backend): placeholder path and body until the API is confirmed.
  static const String payoutAccountPrimary = '$payoutAccount/primary';

  /// Proposed backend route (not yet deployed): the optional cancelled
  /// cheque / passbook photo of the saved bank account (multipart `file`).
  static const String payoutAccountCheque = '$payoutAccount/cheque';

  /// T+1 payout status and history, to hold account changes while a
  /// settlement is being paid out.
  static const String payouts = '$baseUrl/payouts/me';
  // Driver wallet (movezo-driver-wallet-implementation.pdf). Amounts are in
  // INR paise.
  static const String wallet = '$baseUrl/payouts/me/wallet';
  static const String walletTransactions = '$wallet/transactions';
  static String walletTransaction(String id) =>
      '$walletTransactions/${Uri.encodeComponent(id)}';
  static const String walletPayoutSchedule = '$wallet/payout-schedule';
  static const String walletSettlements = '$wallet/settlements';
  static String walletSettlement(String id) =>
      '$walletSettlements/${Uri.encodeComponent(id)}';
  static const String walletIssues = '$wallet/issues';
  static const String walletDuesPayIntent = '$wallet/dues/pay-intent';
  static const String walletDuesVerify = '$wallet/dues/verify';
  // Customer fare collection by Razorpay QR on a completed trip
  // (razorpay-driver-qr-frontend.pdf). Driver V3 token routes. The QR is
  // created/reused by trip ID (the server picks the amount); status is read by
  // the MoveZo payment UUID that the QR response returns.
  static String tripPaymentQr(String tripId) =>
      '$baseUrl/driver/payments/trips/${Uri.encodeComponent(tripId)}/qr';
  static String paymentStatus(String paymentId) =>
      '$baseUrl/driver/payments/${Uri.encodeComponent(paymentId)}/status';

  /// POST (bodyless): the driver confirms the customer's payment was
  /// received.
  static String tripPaymentReceived(String tripId) =>
      '$baseUrl/trips/${Uri.encodeComponent(tripId)}/payment/received';

  /// Socket.IO namespace for payment confirmation events.
  static String get realtimeSocketUrl => '$socketBaseUrl/realtime';
  static const String walletWithdrawals = '$baseUrl/payouts/me/withdrawals';

  /// Refer & Earn: the driver's referral code, invite link, stats and
  /// referrals. TODO(backend): placeholder path until the API exists.
  static const String referrals = '$baseUrl/referrals/me';
  static const String dailyPerformance =
      '$baseUrl/payouts/me/dashboard/daily-performance';
  static const String vehicles = '$baseUrl/vehicles';
  static const String vehicleTypes = '$baseUrl/vehicle-types?page=1&limit=20';
  static const String fuelTypes = '$baseUrl/fuel-types';
  static const String bodyTypes = '$baseUrl/body-types';
  static String fuelType(String id) => '$fuelTypes/${Uri.encodeComponent(id)}';
  static String bodyType(String id) => '$bodyTypes/${Uri.encodeComponent(id)}';
  // RC verification is temporarily disabled.
  static const String verifyVehicleRc = '$vehicles/rc/verify';
  static const String expiringVehicles = '$vehicles/expiring';
  static String vehicle(String id) => '$vehicles/$id';
  static String vehicleDocuments(String id) => '$vehicles/$id/documents';
  static const String businessDetails = '$baseUrl/users/me/business';
  static const String verifyBusinessGstin = '$businessDetails/gstin/verify';
  static const String customerAddresses = '$baseUrl/users/me/addresses';
  static String customerAddress(String id) => '$customerAddresses/$id';
  static const String recentAddresses = '$baseUrl/users/me/recent-addresses';
  static const String pricingEstimate = '$baseUrl/pricing/estimate';
  static const String goodsTypes = '$baseUrl/goods-types';
  static String recentAddress(String id) => '$recentAddresses/$id';
  static String get logout => '$baseUrl/auth/logout';

  // Settings: published legal documents (the terms need the access token,
  // the privacy policy is public) and the driver's account deletion requests
  // (DP-24).
  static String get termsAndConditions => '$baseUrl/terms-and-conditions';

  /// GET: Help & Support topics for drivers (V3 driver token).
  static const String helpAndSupport = '$baseUrl/help-and-support';

  /// GET: one Help & Support topic (V3 driver token).
  static String helpAndSupportItem(String id) =>
      '$helpAndSupport/${Uri.encodeComponent(id)}';

  /// GET: the published (active, not deleted) privacy policies. Public.
  static String get privacyPolicy => '${_versionBase('v3')}/privacy-policy';

  /// GET: one published privacy policy; 404 when missing or inactive.
  static String privacyPolicyById(String id) =>
      '$privacyPolicy/${Uri.encodeComponent(id)}';
  static const String deleteAccountRequests =
      '$baseUrl/users/me/delete-account/requests';
  static String loadOffer(String loadId) => '$baseUrl/loads/$loadId/offer';
  // Bidding: the driver's open bids, placing/re-placing one, withdrawing.
  static const String myBids = '$baseUrl/bids/mine';
  static String placeBid(String loadId) =>
      '$baseUrl/loads/${Uri.encodeComponent(loadId)}/bids';
  static String withdrawBid(String bidId) =>
      '$baseUrl/bids/${Uri.encodeComponent(bidId)}/withdraw';
  static String acceptLoad(String loadId) => '$baseUrl/loads/$loadId/accept';

  /// Active Job Search: nearby deliveries and scheduled shifting requests
  /// the driver can accept (optional lat, lng and radiusKm).
  static const String activeJobSearch = '$baseUrl/loads/active-search';
  static String acceptOfficeShifting(String requestId) =>
      '$baseUrl/shifting/requests/${Uri.encodeComponent(requestId)}/accept';
  static String acceptHomeShifting(String requestId) =>
      '$baseUrl/shifting/requests/${Uri.encodeComponent(requestId)}'
      '/home-shifting/accept';
  static String rejectLoad(String loadId) => '$baseUrl/loads/$loadId/reject';
  static String tripStatus(String tripId) => '$baseUrl/trips/$tripId/status';

  /// Raises an SOS alert for the trip: category and current location.
  static String tripSos(String tripId) => '$baseUrl/trips/$tripId/sos';

  /// Driver cancels an accepted trip (bodyless POST). Allowed while
  /// assigned / arriving_pickup, or at_pickup before the pickup OTP; the
  /// backend then suspends the driver for 1 hour.
  static String cancelTrip(String tripId) =>
      '$baseUrl/trips/${Uri.encodeComponent(tripId)}/cancel';
  static const String activeTrip = '$baseUrl/trips/active';
  static String loadsHistory({
    String status = 'active',
    int page = 1,
    int limit = 20,
  }) => Uri.parse('$baseUrl/loads/history')
      .replace(
        queryParameters: {'status': status, 'page': '$page', 'limit': '$limit'},
      )
      .toString();

  /// GET: one trip, including its fare details.
  static String tripDetails(String tripId) =>
      '$baseUrl/trips/${Uri.encodeComponent(tripId)}';
  static String tripCall(String tripId) => '$baseUrl/trips/$tripId/call';
  static String pickupOtp(String tripId) => '$baseUrl/trips/$tripId/otp/pickup';
  static String pickupOtpV2(String tripId) =>
      '${_versionBase('v3')}/trips/$tripId/otp/pickup';
  static String pickupOtpResend(String tripId) =>
      '$baseUrl/trips/$tripId/otp/pickup/resend';
  static String loadingChecklist(String tripId) =>
      '$baseUrl/trips/$tripId/loading-checklist';
  static String startTrip(String tripId) => '$baseUrl/trips/$tripId/start';
  static String tripStopStatus(String tripId, String stopId) =>
      '$baseUrl/trips/$tripId/stops/$stopId/status';

  static String tripStopEpod(String tripId, String stopId) =>
      '$baseUrl/trips/$tripId/stops/$stopId/epod';
  static String tripEpod(String tripId) => '$baseUrl/trips/$tripId/epod';

  /// GET: the invoice / proof of delivery as a PDF.
  static String tripEpodPdf(String tripId) =>
      '$baseUrl/trips/${Uri.encodeComponent(tripId)}/epod/pdf';
  static String tripEpodOtp(String tripId) => '$baseUrl/trips/$tripId/epod/otp';
  static String deliveryOtpResend(String tripId) =>
      '$baseUrl/trips/$tripId/epod/otp/resend';

  static String completeTrip(String tripId) =>
      '$baseUrl/trips/$tripId/complete';
  static String tripDetention(String tripId) =>
      '$baseUrl/trips/$tripId/detention';

  static String _versionBase(String version) {
    final uri = Uri.parse(baseUrl);
    return Uri(
      scheme: uri.scheme,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: '/api/$version',
    ).toString();
  }
}
