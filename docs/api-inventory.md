# API inventory — MovezoPartnerApp-git

Generated 2026-11-30 by MovezoApiQA/tools/app-endpoints.mjs against Swagger snapshot movezo-openapi-2026-11-30.json (468 paths).

Paths the app builds: **99**. In Swagger: **90**. Not in Swagger: **9**.

## Not found in Swagger

These calls will 404 or rely on undocumented routes. Check each with the backend team.

| Path | Used by |
|---|---|
| `/api/v3/goods-types` | ApiEndpoints.goodsTypes |
| `/api/v3/payouts/account/cheque` | ApiEndpoints.payoutAccountCheque |
| `/api/v3/pricing/estimate` | ApiEndpoints.pricingEstimate |
| `/api/v3/shifting` | lib/screens/shifting/provider/shifting_driver_provider.dart |
| `/api/v3/shifting/requests/{p}` | ApiEndpoints.acceptHomeShifting |
| `/api/v3/users/me/addresses` | ApiEndpoints.customerAddresses |
| `/api/v3/users/me/addresses/{p}` | ApiEndpoints.customerAddress |
| `/api/v3/users/me/recent-addresses` | ApiEndpoints.recentAddresses |
| `/api/v3/users/me/recent-addresses/{p}` | ApiEndpoints.recentAddress |

## Matched

| Path | Swagger methods | Used by |
|---|---|---|
| `/api/v3/auth/me` | GET | ApiEndpoints.getUserDetails |
| `/api/v3/auth/otp/request` | POST | ApiEndpoints.requestOtp |
| `/api/v3/auth/otp/resend` | POST | ApiEndpoints.resendOtp, lib/screens/otp/provider/otp_provider.dart |
| `/api/v3/auth/otp/verify` | POST | ApiEndpoints.verifyOtp |
| `/api/v3/auth/register` | POST | ApiEndpoints.registerDriver |
| `/api/v3/bids/mine` | GET | ApiEndpoints.myBids, lib/screens/trip_module/data/bid_repository.dart |
| `/api/v3/bids/{p}/withdraw` | POST | ApiEndpoints.withdrawBid |
| `/api/v3/body-types` | GET | ApiEndpoints.bodyTypes |
| `/api/v3/body-types/{p}` | GET | ApiEndpoints.bodyType |
| `/api/v3/driver/flex/opt-in` | POST DELETE | ApiEndpoints.flexOptIn |
| `/api/v3/driver/flex/orders/{p}` | GET | ApiEndpoints.flexOrder |
| `/api/v3/driver/flex/strikes` | GET POST | ApiEndpoints.flexStrikes |
| `/api/v3/driver/flex/strikes/evidence` | POST | ApiEndpoints.flexStrikeEvidence |
| `/api/v3/driver/flex/strikes/{p}/appeal` | POST | ApiEndpoints.flexStrikeAppeal |
| `/api/v3/driver/flex/terms` | GET | ApiEndpoints.flexTerms |
| `/api/v3/driver/flex/terms/accept` | POST | ApiEndpoints.flexTermsAccept |
| `/api/v3/driver/payments/trips/{p}/qr` | POST | ApiEndpoints.tripPaymentQr |
| `/api/v3/driver/payments/{p}/status` | GET | ApiEndpoints.paymentStatus |
| `/api/v3/fuel-types` | GET | ApiEndpoints.fuelTypes |
| `/api/v3/fuel-types/{p}` | GET | ApiEndpoints.fuelType |
| `/api/v3/help-and-support` | GET | ApiEndpoints.helpAndSupport |
| `/api/v3/help-and-support/{p}` | GET | ApiEndpoints.helpAndSupportItem |
| `/api/v3/loads/active-search` | GET | ApiEndpoints.activeJobSearch |
| `/api/v3/loads/history` | GET | ApiEndpoints.loadsHistory |
| `/api/v3/loads/{p}/accept` | POST | ApiEndpoints.acceptLoad |
| `/api/v3/loads/{p}/bids` | POST GET | ApiEndpoints.placeBid |
| `/api/v3/loads/{p}/offer` | GET | ApiEndpoints.loadOffer |
| `/api/v3/loads/{p}/reject` | POST | ApiEndpoints.rejectLoad |
| `/api/v3/notifications` | GET | ApiEndpoints.notifications |
| `/api/v3/notifications/read` | POST | ApiEndpoints.notificationsRead |
| `/api/v3/payouts/account` | POST GET DELETE | ApiEndpoints.payoutAccount |
| `/api/v3/payouts/account/primary` | PATCH | ApiEndpoints.payoutAccountPrimary |
| `/api/v3/payouts/account/verify` | POST | ApiEndpoints.verifyPayoutAccount |
| `/api/v3/payouts/me` | GET | ApiEndpoints.payouts |
| `/api/v3/payouts/me/dashboard/daily-performance` | GET | ApiEndpoints.dailyPerformance |
| `/api/v3/payouts/me/wallet` | GET | ApiEndpoints.wallet |
| `/api/v3/payouts/me/wallet/dues/pay-intent` | POST | ApiEndpoints.walletDuesPayIntent |
| `/api/v3/payouts/me/wallet/dues/verify` | POST | ApiEndpoints.walletDuesVerify |
| `/api/v3/payouts/me/wallet/issues` | POST | ApiEndpoints.walletIssues |
| `/api/v3/payouts/me/wallet/payout-schedule` | PUT | ApiEndpoints.walletPayoutSchedule |
| `/api/v3/payouts/me/wallet/settlements` | GET | ApiEndpoints.walletSettlements |
| `/api/v3/payouts/me/wallet/settlements/{p}` | GET | ApiEndpoints.walletSettlement |
| `/api/v3/payouts/me/wallet/transactions` | GET | ApiEndpoints.walletTransactions, lib/screens/wallet/data/api_wallet_repository.dart |
| `/api/v3/payouts/me/wallet/transactions/{p}` | GET | ApiEndpoints.walletTransaction |
| `/api/v3/payouts/me/withdrawals` | POST | ApiEndpoints.walletWithdrawals |
| `/api/v3/referrals/me` | GET | ApiEndpoints.referrals |
| `/api/v3/shifting/requests/{p}/accept` | POST | ApiEndpoints.acceptOfficeShifting |
| `/api/v3/tracking/{p}/location` | POST | ApiEndpoints.tripTrackingLocation |
| `/api/v3/tracking/{p}/share` | POST | ApiEndpoints.tripTrackingShare |
| `/api/v3/trips/active` | GET | ApiEndpoints.activeTrip |
| `/api/v3/trips/{p}` | GET | ApiEndpoints.tripDetails |
| `/api/v3/trips/{p}/call` | POST | ApiEndpoints.tripCall |
| `/api/v3/trips/{p}/cancel` | POST | ApiEndpoints.cancelTrip |
| `/api/v3/trips/{p}/complete` | POST | ApiEndpoints.completeTrip |
| `/api/v3/trips/{p}/detention` | POST | ApiEndpoints.tripDetention |
| `/api/v3/trips/{p}/epod` | POST GET | ApiEndpoints.tripEpod |
| `/api/v3/trips/{p}/epod/otp` | POST | ApiEndpoints.tripEpodOtp |
| `/api/v3/trips/{p}/epod/otp/resend` | POST | ApiEndpoints.deliveryOtpResend |
| `/api/v3/trips/{p}/epod/pdf` | GET | ApiEndpoints.tripEpodPdf |
| `/api/v3/trips/{p}/loading-checklist` | GET PUT | ApiEndpoints.loadingChecklist |
| `/api/v3/trips/{p}/otp/pickup` | POST | ApiEndpoints.pickupOtp |
| `/api/v3/trips/{p}/otp/pickup/resend` | POST | ApiEndpoints.pickupOtpResend |
| `/api/v3/trips/{p}/payment/received` | POST | ApiEndpoints.tripPaymentReceived |
| `/api/v3/trips/{p}/start` | POST | ApiEndpoints.startTrip |
| `/api/v3/trips/{p}/status` | POST | ApiEndpoints.tripStatus |
| `/api/v3/trips/{p}/stops/{p}/epod` | POST | ApiEndpoints.tripStopEpod |
| `/api/v3/trips/{p}/stops/{p}/status` | POST | ApiEndpoints.tripStopStatus |
| `/api/v3/users/me/business` | POST GET PATCH DELETE | ApiEndpoints.businessDetails |
| `/api/v3/users/me/business/gstin/verify` | POST | ApiEndpoints.verifyBusinessGstin |
| `/api/v3/users/me/delete-account/requests` | POST GET | ApiEndpoints.deleteAccountRequests |
| `/api/v3/users/me/device` | POST | ApiEndpoints.registerDriverDevice |
| `/api/v3/users/me/kyc` | POST GET PATCH | ApiEndpoints.submitKyc |
| `/api/v3/users/me/kyc/aadhaar/manual/verify` | POST | ApiEndpoints.verifyAadhaarManual |
| `/api/v3/users/me/kyc/digilocker/documents/aadhaar` | GET | ApiEndpoints.digilockerAadhaar |
| `/api/v3/users/me/kyc/digilocker/documents/driving-licence` | GET | ApiEndpoints.digilockerDrivingLicence |
| `/api/v3/users/me/kyc/digilocker/documents/pan` | GET | ApiEndpoints.digilockerPan |
| `/api/v3/users/me/kyc/digilocker/initiate` | POST | ApiEndpoints.digilockerInitiate |
| `/api/v3/users/me/kyc/digilocker/status` | GET | ApiEndpoints.digilockerStatus |
| `/api/v3/users/me/kyc/documents` | GET | ApiEndpoints.kycDocuments |
| `/api/v3/users/me/kyc/driving-license/verify` | POST | ApiEndpoints.verifyDrivingLicense |
| `/api/v3/users/me/kyc/pan/verify` | POST | ApiEndpoints.verifyPan |
| `/api/v3/users/me/location` | POST | ApiEndpoints.driverLocation |
| `/api/v3/users/me/profile` | GET PATCH | ApiEndpoints.driverProfile |
| `/api/v3/users/me/profile-image` | PATCH | ApiEndpoints.driverProfileImage |
| `/api/v3/vehicle-types` | GET | ApiEndpoints.vehicleTypes |
| `/api/v3/vehicles` | GET POST | ApiEndpoints.vehicles |
| `/api/v3/vehicles/expiring` | GET | ApiEndpoints.expiringVehicles |
| `/api/v3/vehicles/rc/verify` | POST | ApiEndpoints.verifyVehicleRc |
| `/api/v3/vehicles/{p}` | PATCH DELETE | ApiEndpoints.vehicle |
| `/api/v3/vehicles/{p}/documents` | GET POST | ApiEndpoints.vehicleDocuments |
