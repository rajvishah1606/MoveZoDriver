import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'dart:async';
// HIDDEN(upi): UPI QR collection, to be finished later.
// import 'dart:typed_data';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/widgets/movezo_confirm_sheet.dart';
import '../../driver/provider/daily_performance_provider.dart';
import '../../wallet/provider/wallet_provider.dart';
import '../../../core/constants/color_constant.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/routes/app_pages.dart';
import '../../../core/services/api_service.dart';
// HIDDEN(upi): UPI QR collection, to be finished later.
// import '../../../core/services/razorpay_payment_service.dart';
import '../../../core/services/shared_preferences.dart';
import '../../../core/services/trip_details_service.dart';
import '../models/trip_offer_data.dart';
import '../provider/trip_provider.dart';
import 'pickup_direction_screen.dart';
import '../widgets/trip_components.dart';
import '../widgets/payment_fare_card.dart';
// HIDDEN(upi): UPI QR collection, to be finished later.
// import '../widgets/razorpay_qr_card.dart';
import 'package:movezodriver/core/constants/common_font.dart';
// HIDDEN(upi): UPI QR collection, to be finished later.
// import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';

class PostDeliveryPaymentScreen extends StatefulWidget {
  const PostDeliveryPaymentScreen({
    super.key,
    required this.tripId,
    required this.offerData,
    this.proofPath,
    this.onReceived,
    this.loadTripDetails,
    this.markReceived,
    // HIDDEN(upi): UPI QR collection, to be finished later.
    // this.paymentService,
    this.locked = false,
  });
  final String tripId;
  final Map<String, dynamic> offerData;
  final String? proofPath;

  /// Right after a delivery: the driver stays here until they tap
  /// "Received" (no back button or back gesture).
  final bool locked;

  /// DA-21: after the cash / UPI is collected (the earnings summary).
  /// Home when not set.
  final VoidCallback? onReceived;

  /// Reads the trip for its fare details; the trip API by default (tests
  /// pass their own).
  final Future<Map<String, dynamic>?> Function(String tripId)? loadTripDetails;

  /// Tells the server the payment was received; the trip API by default
  /// (tests pass their own). Throws when it is not accepted.
  final Future<void> Function(String tripId)? markReceived;

  // HIDDEN(upi): UPI QR collection, to be finished later.
  // /// The QR payment API; the real one by default (tests pass their own).
  // final RazorpayPaymentService? paymentService;

  /// How long "Payment received" shows before Home opens.
  static const redirectDelay = Duration(seconds: 5);

  @override
  State<PostDeliveryPaymentScreen> createState() =>
      _PostDeliveryPaymentScreenState();
}

// HIDDEN(upi): UPI QR collection, to be finished later.
// class _PostDeliveryPaymentScreenState extends State<PostDeliveryPaymentScreen>
// with WidgetsBindingObserver {
class _PostDeliveryPaymentScreenState extends State<PostDeliveryPaymentScreen> {
  // HIDDEN(upi): UPI QR collection, to be finished later.
  // /// Status poll interval while the QR sheet is open (PDF §5: 3-5 seconds)...
  // static const _pollEvery = Duration(seconds: 4);

  // /// ...backed off to this after repeated network failures.
  // static const _pollBackoff = Duration(seconds: 20);
  // static const _failuresBeforeBackoff = 3;

  // late final RazorpayPaymentService _service;
  // final _socket = PaymentRealtimeSocket();
  // RazorpayTripQr? _qr;
  // Uint8List? _qrImageBytes;
  // Timer? _statusTimer;
  // int _pollFailures = 0;
  // String? _paymentError;
  // bool _loadingQr = false;
  // bool _refreshing = false;
  bool _paid = false;
  // HIDDEN(upi): UPI QR collection, to be finished later.
  // bool _sheetOpen = false;
  // StateSetter? _sheetSetState;
  // String? _joinedPaymentId;

  /// The trip's fare fields, loaded when the screen was opened without a
  /// breakdown (order history only carries the total).
  Map<String, dynamic> _fareData = const {};

  static const _fareKeys = [
    'fare',
    'pricing',
    'fareDetails',
    'fareBreakdown',
    'fareSnapshot',
    'invoice',
    'gstInvoice',
  ];

  Map<String, dynamic> get _offerData =>
      TripOfferData.mergeData(widget.offerData, _fareData);

  Future<void> _loadFareDetails() async {
    try {
      final details = await (widget.loadTripDetails ?? fetchTripDetails)(
        widget.tripId,
      );
      if (details == null) return;
      final trip = TripOfferData(details).raw;
      _update(
        () => _fareData = {
          for (final key in _fareKeys)
            if (trip[key] != null) key: trip[key],
        },
      );
    } catch (error) {
      // The total still shows; only the breakdown stays unavailable.
      debugPrint('[Payment] fare details unavailable: $error');
    }
  }

  @override
  void initState() {
    super.initState();
    // HIDDEN(upi): UPI QR collection, to be finished later.
    // WidgetsBinding.instance.addObserver(this);
    // _service = widget.paymentService ?? RazorpayPaymentService();
    _paid = _alreadyServerConfirmedPaid;
    // HIDDEN(upi): UPI QR collection, to be finished later.
    // if (!_paid) _loadQr();
    if (!TripOfferData(widget.offerData).hasCompleteFare) {
      unawaited(_loadFareDetails());
    }
  }

  bool get _alreadyServerConfirmedPaid {
    final data = TripOfferData(widget.offerData).raw;
    final payment = data['payment'] is Map
        ? Map<String, dynamic>.from(data['payment'] as Map)
        : const <String, dynamic>{};
    final status =
        (payment['status'] ??
                payment['paymentStatus'] ??
                data['paymentStatus'] ??
                '')
            .toString()
            .toUpperCase();
    return status == 'PAID';
  }

  // HIDDEN(upi): UPI QR collection, to be finished later.
  // @override
  // void dispose() {
  // WidgetsBinding.instance.removeObserver(this);
  // _statusTimer?.cancel();
  // _socket.disconnect();
  // super.dispose();
  // }

  /// Updates the screen and, when open, the QR sheet.
  void _update(VoidCallback fn) {
    if (!mounted) return;
    setState(fn);
    // HIDDEN(upi): UPI QR collection, to be finished later.
    // _sheetSetState?.call(() {});
  }

  // HIDDEN(upi): UPI QR collection, to be finished later.
  // /// PDF §5: on resume, refresh the status before showing a final state.
  // @override
  // void didChangeAppLifecycleState(AppLifecycleState state) {
  // if (state == AppLifecycleState.resumed && !_paid && _qr != null) {
  // _pollFailures = 0;
  // unawaited(_refreshStatus());
  // } else if (state == AppLifecycleState.paused) {
  // _statusTimer?.cancel();
  // }
  // }

  // /// PDF §2: creates the trip QR, or reuses the live one. Also the retry
  // /// after an error or expiry: the backend issues a new QR once the old one
  // /// is inactive. Never runs twice at once.
  // Future<void> _loadQr() async {
  // if (_loadingQr || _paid) return;
  // _statusTimer?.cancel();
  // _update(() {
  // _loadingQr = true;
  // _paymentError = null;
  // _qrImageBytes = null;
  // });
  // try {
  // final qr = await _service.createTripQr(widget.tripId);
  // if (!mounted) return;
  // _update(() {
  // _qr = qr;
  // _paid = qr.isPaid;
  // });
  // _joinPaymentRoom(qr.paymentId);
  // if (!qr.isPaid) {
  // try {
  // final bytes = await _service.loadQrImageBytes(qr.imageUrl);
  // if (bytes != null) _update(() => _qrImageBytes = bytes);
  // } catch (_) {
  // // Fall back to loading the URL directly.
  // }
  // }
  // _pollFailures = 0;
  // _schedulePoll();
  // } catch (error) {
  // _update(() => _paymentError = _errorText(error));
  // // 409: the trip/payment state changed server-side; re-read it.
  // if (error is ApiException && error.statusCode == 409 && _qr != null) {
  // unawaited(_refreshStatus());
  // }
  // } finally {
  // _update(() => _loadingQr = false);
  // }
  // }

  // /// PDF §5: join the payment room by the MoveZo payment UUID.
  // void _joinPaymentRoom(String paymentId) {
  // if (paymentId.isEmpty || paymentId == _joinedPaymentId || _paid) return;
  // _joinedPaymentId = paymentId;
  // unawaited(
  // _socket.connect(
  // paymentId: paymentId,
  // onPaymentEvent: () {
  // // Events are hints only: confirm with REST before showing success.
  // _pollFailures = 0;
  // unawaited(_refreshStatus());
  // },
  // ),
  // );
  // }

  // /// Polls while the sheet is visible; stops on a terminal status or close.
  // void _schedulePoll() {
  // _statusTimer?.cancel();
  // final qr = _qr;
  // if (!mounted || !_sheetOpen || _paid || qr == null || qr.isTerminal) {
  // return;
  // }
  // _statusTimer = Timer(
  // _pollFailures >= _failuresBeforeBackoff ? _pollBackoff : _pollEvery,
  // _refreshStatus,
  // );
  // }

  // Future<void> _refreshStatus() async {
  // final current = _qr;
  // if (current == null || _paid || _refreshing) return;
  // _refreshing = true;
  // try {
  // final updated = await _service.paymentStatus(current);
  // _pollFailures = 0;
  // _update(() {
  // _qr = updated;
  // _paid = updated.isPaid;
  // });
  // if (_paid) {
  // _statusTimer?.cancel();
  // _socket.disconnect();
  // }
  // } catch (_) {
  // // A transient poll failure must not dismiss or invalidate the QR.
  // _pollFailures++;
  // } finally {
  // _refreshing = false;
  // }
  // _schedulePoll();
  // }

  // /// The server's message for API errors, else a generic one.
  // static String _errorText(Object error) {
  // if (error is ApiException) {
  // if (error.statusCode == 502 || error.statusCode == 503) {
  // return 'Payment service is unavailable right now. Please try again.';
  // }
  // if (error.message.trim().isNotEmpty) return error.message;
  // }
  // return 'Unable to create payment QR.';
  // }

  // /// PDF §3: after reopening, fetch the status before creating/replacing
  // /// a QR. The sheet stays open after a scan — a scan is not payment.
  // Future<void> _openQrSheet() async {
  // _sheetOpen = true;
  // _pollFailures = 0;
  // if (_qr != null && !_paid) {
  // await _refreshStatus();
  // if (mounted && _qr!.isExpired) unawaited(_loadQr());
  // } else if (_qr == null && !_loadingQr) {
  // unawaited(_loadQr());
  // } else {
  // _schedulePoll();
  // }
  // if (!mounted) return;
  // await showModalBottomSheet<void>(
  // context: context,
  // isScrollControlled: true,
  // shape: const RoundedRectangleBorder(
  // borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
  // ),
  // builder: (sheetContext) => SafeArea(
  // child: Padding(
  // padding: const EdgeInsets.fromLTRB(25, 20, 25, 24),
  // child: StatefulBuilder(
  // builder: (context, setSheetState) {
  // _sheetSetState = setSheetState;
  // return SingleChildScrollView(
  // child: Column(
  // mainAxisSize: MainAxisSize.min,
  // crossAxisAlignment: CrossAxisAlignment.start,
  // children: [
  // Row(
  // children: [
  // const Expanded(
  // child: Column(
  // crossAxisAlignment: CrossAxisAlignment.start,
  // children: [
  // AppLocalizedText(
  // 'Pay with QR code',
  // style: TextStyle(
  // fontSize: 18,
  // fontWeight: FontWeight.w700,
  // ),
  // ),
  // SizedBox(height: 2),
  // AppLocalizedText(
  // 'Ask the customer to scan the QR below with any UPI app.',
  // style: TextStyle(
  // fontSize: Fonts.sizeRegular,
  // color: Color(0xFF707780),
  // ),
  // ),
  // ],
  // ),
  // ),
  // IconButton(
  // onPressed: () => Navigator.pop(sheetContext),
  // icon: const Icon(Icons.close),
  // ),
  // ],
  // ),
  // const SizedBox(height: 8),
  // _qrContent(sheetContext),
  // ],
  // ),
  // );
  // },
  // ),
  // ),
  // ),
  // );
  // _sheetSetState = null;
  // _sheetOpen = false;
  // _statusTimer?.cancel();
  // }

  // HIDDEN(upi): UPI QR collection, to be finished later.
  // /// Amount in paise from the server, else the trip fare.
  // String get _amountText {
  // final amount = _qr?.amount;
  // if (amount == null) {
  // final fare = TripOfferData(_offerData).fare;
  // return fare == '—' ? '—' : '₹$fare';
  // }
  // final rupees = amount / 100;
  // return NumberFormat.currency(
  // locale: 'en_IN',
  // symbol: '₹',
  // decimalDigits: amount % 100 == 0 ? 0 : 2,
  // ).format(rupees);
  // }
  /// The trip fare.
  String get _amountText {
    final fare = TripOfferData(_offerData).fare;
    return fare == '—' ? '—' : '₹$fare';
  }

  bool _submitting = false;

  /// The "did you receive it?" question is open.
  bool _asking = false;

  static Future<void> _postReceived(String tripId) async {
    final response = await ApiService().post(
      ApiEndpoints.tripPaymentReceived(tripId),
      const <String, dynamic>{},
      requiresAuth: true,
    );
    if (response is Map && response['status'] == false) {
      throw ApiException(
        statusCode: 0,
        message: response['message']?.toString() ?? '',
      );
    }
  }

  /// "Received": the driver's confirmation goes to the server, then the
  /// success dialog shows for a moment and Home opens. On a failure the
  /// driver stays here to try again.
  Future<void> _receive() async {
    if (_submitting || _asking) return;
    // A QR payment the server confirmed needs no question.
    if (!_paid) {
      _asking = true;
      final confirmed = await showMovezoConfirmSheet(
        context,
        title: 'pay_ask_title',
        message: 'pay_ask_body'.tr(args: [_amountText]),
        confirmLabel: 'pay_ask_yes',
        cancelLabel: 'pay_ask_no',
      );
      _asking = false;
      if (!confirmed || !mounted) return;
    }
    setState(() => _submitting = true);
    try {
      await (widget.markReceived ?? _postReceived)(widget.tripId);
    } catch (error) {
      // A payment the server already confirmed (QR) needs nothing more.
      if (!_paid) {
        if (!mounted) return;
        setState(() => _submitting = false);
        final message = error is ApiException ? error.message.trim() : '';
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              key: const ValueKey('payment-received-failed'),
              behavior: SnackBarBehavior.floating,
              content: AppLocalizedText(
                message.isEmpty ? 'payment_received_failed'.tr() : message,
                translate: false,
              ),
            ),
          );
        return;
      }
    }
    await _recordReceived();
    if (!mounted) return;
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => PopScope(
          canPop: false,
          child: _PaymentReceivedDialog(amount: _amountText),
        ),
      ),
    );
    await Future<void>.delayed(PostDeliveryPaymentScreen.redirectDelay);
    if (mounted) _goHome();
  }

  /// Saved before leaving: Order Details shows the payment as received, and
  /// Home does not reopen this screen.
  Future<void> _recordReceived() async {
    try {
      await AppPreferences.addReceivedPayment(widget.tripId);
      await AppPreferences.removePendingPayment(widget.tripId);
    } catch (error) {
      debugPrint('[Payment] could not save the received payment: $error');
    }
  }

  // HIDDEN(upi): UPI QR collection, to be finished later.
  // /// "Done" on the QR sheet's success view: the server has confirmed the
  // /// payment, so close the sheet and go Home.
  // Future<void> _done(BuildContext sheetContext) async {
  // if (_submitting) return;
  // _submitting = true;
  // Navigator.pop(sheetContext);
  // await _recordReceived();
  // if (mounted) _goHome();
  // }

  /// After "Received": a next trip reserved while this one ran starts now,
  /// straight to its Direction to Pick-up; otherwise Home opens.
  Future<void> _goHome() async {
    widget.onReceived?.call();
    if (widget.onReceived != null) return;
    final trips = context.read<TripProvider?>();
    // Today's Earnings now include this trip: read them again before Home
    // opens (Home also refreshes them every 30 seconds).
    unawaited(context.read<DailyPerformanceProvider?>()?.load());
    unawaited(context.read<WalletProvider?>()?.loadSummary());
    final next = trips == null ? null : await trips.startNextTrip();
    if (!mounted) return;
    final navigator = Navigator.of(context);
    navigator.pushNamedAndRemoveUntil(Routes.driverHome, (_) => false);
    final nextId = next == null
        ? ''
        : (next['tripId'] ?? next['id'] ?? '').toString();
    if (next != null && nextId.isNotEmpty) {
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) =>
              PickupDirectionScreen(tripId: nextId, offerData: next),
        ),
      );
    }
  }

  void _showLocked() => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        key: const ValueKey('payment-locked-message'),
        behavior: SnackBarBehavior.floating,
        content: AppLocalizedText('payment_locked_message'.tr()),
      ),
    );

  @override
  Widget build(BuildContext context) {
    final offerData = _offerData;
    final offer = TripOfferData(offerData);
    final customer = offerData['customer'];
    final gstin = customer is Map ? customer['gstin']?.toString() : null;
    final screen = Scaffold(
      backgroundColor: colorbackground,
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(25, 12, 25, 16),
          child: _ReceivableFooter(
            amount: offer.fare == '—' ? '—' : '₹${offer.fare}',
            // The driver confirms receipt by hand, so this does not wait
            // for the server's PAID status.
            loading: _submitting,
            onReceived: _receive,
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(25, 4, 25, 20),
          children: [
            TripPageHeader(
              title: 'Payment',
              // HIDDEN(upi): UPI QR collection, to be finished later.
              // subtitle: 'Secure UPI Payment',
              subtitle: 'Collect the payment from the customer',
              showBack: !widget.locked,
            ),
            const SizedBox(height: 12),
            PaymentTripCard(offer: offer),
            const SizedBox(height: 20),
            PaymentFareCard(offer: offer),
            if (gstin != null && gstin.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colorSurface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AppLocalizedText(
                      'GST No.',
                      style: TextStyle(fontSize: Fonts.sizeRegular),
                    ),
                    const SizedBox(height: 8),
                    AppLocalizedText(
                      gstin,
                      style: const TextStyle(fontSize: Fonts.sizeRegular),
                    ),
                  ],
                ),
              ),
            ],
            // HIDDEN(upi): UPI QR collection, to be finished later.
            // const SizedBox(height: 14),
            // if (!_paid)
            // Material(
            // color: colorSurface,
            // borderRadius: BorderRadius.circular(12),
            // child: ListTile(
            // leading: const Icon(Icons.qr_code),
            // title: const AppLocalizedText(
            // 'UPI QR',
            // style: TextStyle(
            // fontSize: Fonts.sizeBold,
            // fontWeight: FontWeight.w700,
            // ),
            // ),
            // trailing: const AppIcon(CommonImages.Arrow_right),
            // onTap: _openQrSheet,
            // ),
            // ),
            // const SizedBox(height: 12),
            // HIDDEN(upi): UPI QR collection, to be finished later.
            // if (_paid)
            // const AppLocalizedText('Payment received.')
            // else
            // AppLocalizedText(
            // _paymentError ?? 'Open the UPI QR to collect payment.',
            // translate: _paymentError == null,
            // style: TextStyle(
            // fontSize: Fonts.sizeRegular,
            // color: themed(0xFF707780),
            // ),
            // ),
            if (_paid) const AppLocalizedText('Payment received.'),
          ],
        ),
      ),
    );
    return PopScope(
      canPop: !widget.locked,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _showLocked();
      },
      child: screen,
    );
  }

  // HIDDEN(upi): UPI QR collection, to be finished later.
  // Widget _qrContent(BuildContext sheetContext) {
  // final qr = _qr;
  // if (_paid) {
  // return Padding(
  // padding: const EdgeInsets.symmetric(vertical: 12),
  // child: Column(
  // children: [
  // const Icon(Icons.check_circle, color: Colors.green, size: 64),
  // const SizedBox(height: 12),
  // AppLocalizedText(
  // qr?.message?.isNotEmpty == true
  // ? qr!.message!
  // : 'Payment received',
  // translate: qr?.message?.isNotEmpty != true,
  // textAlign: TextAlign.center,
  // style: const TextStyle(
  // fontSize: Fonts.sizeBold,
  // fontWeight: FontWeight.w700,
  // ),
  // ),
  // const SizedBox(height: 4),
  // AppLocalizedText(_amountText, translate: false),
  // const SizedBox(height: 16),
  // SizedBox(
  // width: double.infinity,
  // child: FilledButton(
  // onPressed: () => _done(sheetContext),
  // child: const AppLocalizedText('Done'),
  // ),
  // ),
  // ],
  // ),
  // );
  // }
  // if (_loadingQr && (qr == null || qr.isExpired)) {
  // return const Center(
  // child: Padding(
  // padding: EdgeInsets.all(40),
  // child: CircularProgressIndicator(),
  // ),
  // );
  // }
  // if (qr == null) {
  // return Column(
  // crossAxisAlignment: CrossAxisAlignment.stretch,
  // children: [
  // AppLocalizedText(
  // _paymentError ?? 'Unable to create payment QR.',
  // translate: _paymentError == null,
  // ),
  // const SizedBox(height: 12),
  // FilledButton(
  // onPressed: _loadingQr ? null : _loadQr,
  // child: const AppLocalizedText('Try Again'),
  // ),
  // ],
  // );
  // }
  // return Column(
  // children: [
  // Row(
  // children: [
  // Expanded(
  // child: Column(
  // crossAxisAlignment: CrossAxisAlignment.start,
  // children: [
  // const AppLocalizedText(
  // 'Amount',
  // style: TextStyle(fontSize: Fonts.sizeRegular),
  // ),
  // AppLocalizedText(
  // _amountText,
  // translate: false,
  // style: const TextStyle(
  // fontSize: 22,
  // fontWeight: FontWeight.w700,
  // ),
  // ),
  // ],
  // ),
  // ),
  // Column(
  // crossAxisAlignment: CrossAxisAlignment.end,
  // children: [
  // const AppLocalizedText(
  // 'Trip ID',
  // style: TextStyle(fontSize: Fonts.sizeRegular),
  // ),
  // AppLocalizedText(
  // '#${widget.tripId}',
  // translate: false,
  // style: const TextStyle(fontWeight: FontWeight.w600),
  // ),
  // ],
  // ),
  // ],
  // ),
  // const SizedBox(height: 16),
  // if (qr.isExpired)
  // Padding(
  // padding: const EdgeInsets.symmetric(vertical: 24),
  // child: AppLocalizedText(
  // qr.status == TripPaymentStatus.cancelled
  // ? 'This QR was cancelled. Generate a new QR to collect payment.'
  // : 'This QR has expired. Generate a new QR to collect payment.',
  // textAlign: TextAlign.center,
  // ),
  // )
  // else
  // RazorpayQrCard(
  // image: _qrImageBytes != null
  // ? MemoryImage(_qrImageBytes!)
  // : NetworkImage(qr.imageUrl),
  // ),
  // const SizedBox(height: 14),
  // if (!qr.isExpired) ...[
  // const Row(
  // mainAxisAlignment: MainAxisAlignment.center,
  // children: [
  // SizedBox(
  // width: 14,
  // height: 14,
  // child: CircularProgressIndicator(strokeWidth: 2),
  // ),
  // SizedBox(width: 8),
  // AppLocalizedText(
  // 'Waiting for payment confirmation',
  // style: TextStyle(fontWeight: FontWeight.w600),
  // ),
  // ],
  // ),
  // ],
  // if (_paymentError != null) ...[
  // const SizedBox(height: 8),
  // AppLocalizedText(
  // _paymentError!,
  // translate: false,
  // textAlign: TextAlign.center,
  // style: const TextStyle(color: Colors.red),
  // ),
  // ],
  // const SizedBox(height: 12),
  // if (qr.isExpired)
  // SizedBox(
  // width: double.infinity,
  // child: FilledButton.icon(
  // onPressed: _loadingQr ? null : _loadQr,
  // icon: const Icon(Icons.qr_code_2),
  // label: const AppLocalizedText('Generate new QR'),
  // ),
  // )
  // else
  // TextButton.icon(
  // onPressed: _refreshing
  // ? null
  // : () {
  // _pollFailures = 0;
  // _refreshStatus();
  // },
  // icon: const Icon(Icons.refresh),
  // label: const AppLocalizedText('Check payment status'),
  // ),
  // ],
  // );
  // }
}

/// The design's footer: the amount to receive on the left, "Received →" on
/// the right, in one white card.
class _ReceivableFooter extends StatelessWidget {
  const _ReceivableFooter({
    required this.amount,
    required this.onReceived,
    required this.loading,
  });

  final String amount;
  final VoidCallback onReceived;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(5));
    return Container(
      key: const ValueKey('payment-footer'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLocalizedText(
                  'Receivable Amount',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: Fonts.satoshiRegular,
                    fontSize: Fonts.sizeRegular,
                    height: 1.3,
                    color: colorregulartext,
                  ),
                ),
                const SizedBox(height: 2),
                AppLocalizedText(
                  amount,
                  translate: false,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: Fonts.satoshiBold,
                    fontSize: 18,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: primaryGradient,
              borderRadius: radius,
            ),
            child: FilledButton(
              onPressed: loading ? null : onReceived,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.transparent,
                disabledBackgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                minimumSize: const Size(124, 40),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: const RoundedRectangleBorder(borderRadius: radius),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppLocalizedText(
                    'Received',
                    style: TextStyle(
                      fontFamily: Fonts.satoshiBold,
                      color: Colors.white,
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (loading)
                    const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  else
                    const Icon(
                      Icons.arrow_forward_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Payment received" with the green tick, shown before Home opens.
class _PaymentReceivedDialog extends StatelessWidget {
  const _PaymentReceivedDialog({required this.amount});

  final String amount;

  @override
  Widget build(BuildContext context) => Dialog(
    key: const ValueKey('payment-received-dialog'),
    backgroundColor: colorSurface,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(CommonImages.paymentReceived, width: 96, height: 96),
          const SizedBox(height: 16),
          AppLocalizedText(
            'payment_received_title'.tr(),
            translate: false,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: Fonts.satoshiBold,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: colorregulartext,
            ),
          ),
          const SizedBox(height: 4),
          AppLocalizedText(
            amount,
            translate: false,
            style: TextStyle(
              fontFamily: Fonts.satoshiBold,
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: colorsecondary,
            ),
          ),
        ],
      ),
    ),
  );
}
