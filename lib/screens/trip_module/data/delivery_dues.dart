import '../../../core/services/api_service.dart';
import '../../wallet/data/api_wallet_repository.dart';
import '../../wallet/data/dues_checkout.dart';
import '../../wallet/data/wallet_repository.dart';
import '../../wallet/models/wallet_models.dart';

/// How paying the driver's dues after a delivery ended.
enum DeliveryDuesOutcome {
  /// Nothing owed (or the wallet couldn't be read): carry on.
  none,

  /// Paid and confirmed (captured) by the server.
  paid,

  /// Razorpay took it, the server hasn't confirmed it yet.
  processing,

  /// Closed or failed: the dues stay in the wallet to pay later.
  notPaid,
}

/// After Complete Delivery: if the driver owes platform dues (e.g.
/// commission on a cash trip), opens Razorpay Checkout for them
/// (razorpay-driver-wallet-dues-frontend.pdf: wallet → pay-intent →
/// Checkout → verify). The delivery itself is already complete; an unpaid
/// due just stays in the wallet.
class DeliveryDues {
  DeliveryDues({WalletRepository? wallet})
    : _wallet = wallet ?? ApiWalletRepository();

  final WalletRepository _wallet;

  /// The amount owed in rupees, set by [collect].
  num amount = 0;

  Future<DeliveryDuesOutcome> collect() async {
    try {
      amount = (await _wallet.summary()).outstanding;
    } catch (_) {
      // Can't read the wallet: don't hold up the delivery.
      return DeliveryDuesOutcome.none;
    }
    if (amount <= 0) return DeliveryDuesOutcome.none;
    try {
      // The server sets the amount; Checkout offers UPI, card and more.
      final result = await _wallet.payDues(amount, PaymentMethodKind.upi);
      return result.pending
          ? DeliveryDuesOutcome.processing
          : DeliveryDuesOutcome.paid;
    } on DuesPaymentCancelled {
      return DeliveryDuesOutcome.notPaid;
    } on DuesPaymentFailed {
      return DeliveryDuesOutcome.notPaid;
    } on ApiException catch (error) {
      // 400 "No outstanding dues": settled meanwhile.
      if (error.message.toLowerCase().contains('no outstanding')) {
        return DeliveryDuesOutcome.none;
      }
      return DeliveryDuesOutcome.notPaid;
    } catch (_) {
      return DeliveryDuesOutcome.notPaid;
    }
  }
}
