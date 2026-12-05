import 'dart:async';
import 'dart:convert';

import 'package:razorpay_flutter/razorpay_flutter.dart';

/// The Razorpay order the server created for the driver's current dues
/// (POST /payouts/me/wallet/dues/pay-intent). The server sets the amount.
class DuesOrder {
  const DuesOrder({
    required this.orderId,
    required this.amountPaise,
    required this.keyId,
    this.currency = 'INR',
  });

  final String orderId;
  final int amountPaise;

  /// Razorpay public key (RAZORPAY_KEY_ID) the server returns for Checkout.
  final String keyId;
  final String currency;
}

/// What Checkout returns, sent to POST .../dues/verify as is.
class DuesPayment {
  const DuesPayment({
    required this.orderId,
    required this.paymentId,
    required this.signature,
  });

  final String orderId;
  final String paymentId;
  final String signature;
}

/// The driver closed Checkout without paying.
class DuesPaymentCancelled implements Exception {
  const DuesPaymentCancelled();
}

/// Checkout reported a failure (network, invalid options…).
class DuesPaymentFailed implements Exception {
  const DuesPaymentFailed([this.message]);
  final String? message;
}

/// Collects a dues payment; swapped for a fake in tests.
abstract class DuesCheckout {
  /// Completes with the signed payment, or throws [DuesPaymentCancelled] /
  /// [DuesPaymentFailed].
  Future<DuesPayment> pay(DuesOrder order, {String? contact, String? email});
}

/// The readable part of Checkout's failure message, which can be plain text
/// or JSON ({"error": {"description": …}}); null when there is none.
String? checkoutFailureReason(String? message) {
  var text = message?.trim() ?? '';
  if (text.startsWith('{')) {
    try {
      final json = jsonDecode(text) as Map;
      final error = json['error'] is Map ? json['error'] as Map : json;
      text = error['description']?.toString().trim() ?? '';
    } on FormatException {
      text = '';
    }
  }
  return text.isEmpty || text == 'undefined' ? null : text;
}

/// Razorpay Standard Checkout (razorpay_flutter).
class RazorpayDuesCheckout implements DuesCheckout {
  const RazorpayDuesCheckout();

  @override
  Future<DuesPayment> pay(DuesOrder order, {String? contact, String? email}) {
    final razorpay = Razorpay();
    final result = Completer<DuesPayment>();
    razorpay
      ..on(Razorpay.EVENT_PAYMENT_SUCCESS, (PaymentSuccessResponse response) {
        if (result.isCompleted) return;
        final paymentId = response.paymentId ?? '';
        final signature = response.signature ?? '';
        if (paymentId.isEmpty || signature.isEmpty) {
          result.completeError(const DuesPaymentFailed());
          return;
        }
        result.complete(
          DuesPayment(
            orderId: response.orderId ?? order.orderId,
            paymentId: paymentId,
            signature: signature,
          ),
        );
      })
      ..on(Razorpay.EVENT_PAYMENT_ERROR, (PaymentFailureResponse response) {
        if (result.isCompleted) return;
        result.completeError(
          response.code == Razorpay.PAYMENT_CANCELLED
              ? const DuesPaymentCancelled()
              : DuesPaymentFailed(checkoutFailureReason(response.message)),
        );
      })
      // An external wallet hands the payment off; the server's
      // payment.captured webhook clears the dues when it completes.
      ..on(Razorpay.EVENT_EXTERNAL_WALLET, (ExternalWalletResponse _) {
        if (!result.isCompleted) {
          result.completeError(const DuesPaymentFailed());
        }
      });
    razorpay.open({
      'key': order.keyId,
      'order_id': order.orderId,
      'amount': order.amountPaise,
      'currency': order.currency,
      'name': 'Movezo',
      'description': 'Pay outstanding platform dues',
      'retry': {'enabled': true},
      'prefill': {'contact': ?contact, 'email': ?email},
      // The driver's number is already filled in: it can't be changed.
      if (contact != null) 'readonly': {'contact': true},
      // UPI first; card and net banking stay below it.
      'config': {
        'display': {
          'blocks': {
            'upi': {
              'name': 'Pay using UPI',
              'instruments': [
                {'method': 'upi'},
              ],
            },
            'other': {
              'name': 'Other payment methods',
              'instruments': [
                {'method': 'card'},
                {'method': 'netbanking'},
              ],
            },
          },
          'sequence': ['block.upi', 'block.other'],
          'preferences': {'show_default_blocks': false},
        },
      },
    });
    return result.future.whenComplete(razorpay.clear);
  }
}
