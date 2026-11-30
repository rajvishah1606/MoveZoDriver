import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../trip_module/data/bid_repository.dart';
import '../../trip_module/models/trip_offer_data.dart';
import '../../trip_module/provider/trip_provider.dart';
import '../../trip_module/widgets/trip_components.dart';
import '../../trip_module/widgets/trip_extra_stops.dart';
import '../../trip_module/widgets/trip_swipe_button.dart';
import '../provider/driver_socket_provider.dart';
import 'missed_order_dialog.dart';

/// How the driver answered a new-request popup.
enum OfferAction { accepted, declined, bidSent }

/// Accept or Reject tapped on the request's notification.
typedef BannerAnswer = ({String loadId, bool accept});

/// A new request, at the top of the screen: the fare, pickup and drop, swipe
/// to accept before the time runs out, and Skip under the card. The customer
/// (photo, name, rating) is not shown before the driver accepts.
class LoadOfferPopup extends StatefulWidget {
  const LoadOfferPopup({
    required this.offer,
    required this.onAccept,
    required this.onDecline,
    required this.onBid,
    this.answer,
    super.key,
  });

  final TripOfferData offer;
  final Future<bool> Function() onAccept;
  final Future<bool> Function() onDecline;
  final Future<BidResult> Function(num amount) onBid;

  /// An answer from the notification, carried out as if given here.
  final ValueNotifier<BannerAnswer?>? answer;

  @override
  State<LoadOfferPopup> createState() => _LoadOfferPopupState();
}

class _LoadOfferPopupState extends State<LoadOfferPopup> {
  Timer? _timer;
  late int _seconds;
  late DateTime _expiresAt;
  bool _expired = false;

  // Bid requests only.
  final _bid = TextEditingController();
  String? _bidError;
  bool _sendingBid = false;

  void _takeBannerAnswer() {
    final answer = widget.answer?.value;
    if (!mounted ||
        _expired ||
        answer == null ||
        answer.loadId != widget.offer.loadId) {
      return;
    }
    widget.answer!.value = null;
    if (!answer.accept) {
      _skip();
    } else if (!widget.offer.isBidRequest) {
      // A bid still needs its amount, typed here.
      _accept();
    }
  }

  @override
  void initState() {
    super.initState();
    widget.answer?.addListener(_takeBannerAnswer);
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeBannerAnswer());
    _seconds = widget.offer.remainingSeconds;
    _expiresAt = DateTime.now().add(Duration(seconds: _seconds));
    if (_seconds <= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _expire());
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final milliseconds = _expiresAt.difference(DateTime.now()).inMilliseconds;
      setState(
        () => _seconds = milliseconds <= 0 ? 0 : (milliseconds / 1000).ceil(),
      );
      if (_seconds <= 0) _expire();
    });
  }

  /// An Accept is on its way to the server.
  bool _accepting = false;

  void _expire() {
    // The server's answer to an Accept already sent decides, not the
    // countdown: closing now would leave a won job without its trip screen.
    if (_accepting) return;
    _timer?.cancel();
    if (!mounted || _expired) return;
    _expired = true;
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    final socket = context.read<DriverSocketProvider>()..clearOffer();
    if (route != null && route.isActive) {
      navigator.removeRoute(route);
      unawaited(explainTimedOutRequest(navigator, socket, widget.offer.loadId));
    }
  }

  @override
  void dispose() {
    widget.answer?.removeListener(_takeBannerAnswer);
    _timer?.cancel();
    _bid.dispose();
    super.dispose();
  }

  Future<void> _accept() async {
    if (_accepting || _expired) return;
    _accepting = true;
    var success = false;
    try {
      success = await widget.onAccept();
    } finally {
      _accepting = false;
    }
    if (!mounted) return;
    if (success) {
      _timer?.cancel();
      Navigator.pop(context, OfferAction.accepted);
    } else if (_seconds <= 0) {
      _expire();
    }
  }

  Future<void> _skip() async {
    final success = await widget.onDecline();
    if (success && mounted) Navigator.pop(context, OfferAction.declined);
  }

  Future<void> _sendBid() async {
    final amount = num.tryParse(_bid.text.trim());
    if (amount == null || amount <= 0) {
      setState(() => _bidError = 'bid_enter_amount');
      return;
    }
    final previous = widget.offer.previousBid;
    if (previous != null && amount >= previous) {
      setState(() => _bidError = 'bid_rebid_lower');
      return;
    }
    setState(() {
      _sendingBid = true;
      _bidError = null;
    });
    final result = await widget.onBid(amount);
    if (!mounted) return;
    setState(() {
      _sendingBid = false;
      _bidError = result.sent ? null : result.messageKey ?? 'bid_failed';
    });
    if (result.sent) Navigator.pop(context, OfferAction.bidSent);
  }

  @override
  Widget build(BuildContext context) {
    final offer = widget.offer;
    final trip = context.watch<TripProvider>();
    final socket = context.watch<DriverSocketProvider>();
    final busy = trip.isLoading || socket.isSubmitting || _sendingBid;
    final message = trip.errorMessage ?? socket.errorMessage;
    final isBid = offer.isBidRequest;
    final bidClosed = isBid && offer.isBidClosed;
    // "7s", or "01:45" for the longer scheduled window.
    final time = _seconds < 60
        ? '${_seconds}s'
        : '${(_seconds ~/ 60).toString().padLeft(2, '0')}:'
              '${(_seconds % 60).toString().padLeft(2, '0')}';
    final swipeLabel = !isBid
        ? 'request_accept_in'
        : offer.previousBid == null
        ? 'request_bid_in'
        : 'request_rebid_in';

    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: SingleChildScrollView(
          // Above the keyboard while a bid is typed.
          padding: EdgeInsets.fromLTRB(
            12,
            8,
            12,
            12 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Material(
                  key: const ValueKey('offer-popup-card'),
                  color: colorSurface,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  elevation: 6,
                  child: Column(
                    children: [
                      _Fare(offer: offer),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 10, 14, 14),
                        child: Column(
                          children: [
                            _Stop(
                              label: 'request_pickup_side'.tr(),
                              color: colorStatusGreen,
                              place: offer.pickupPlace,
                              km: offer.pickupLegKm,
                              address: offer.pickupAddress,
                              first: true,
                            ),
                            TripExtraStops(
                              addresses: offer.stopAddresses,
                              padding: const EdgeInsets.only(left: 4),
                            ),
                            _Stop(
                              label: 'request_drop_side'.tr(),
                              color: themed(0xFFE11D48),
                              place: offer.dropPlace,
                              km: offer.tripLegKm,
                              address: offer.dropAddress,
                              first: false,
                            ),
                            const SizedBox(height: 14),
                            if (isBid && !bidClosed) ...[
                              TextField(
                                key: const ValueKey('offer-bid-amount'),
                                controller: _bid,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(7),
                                ],
                                decoration: InputDecoration(
                                  prefixText: '₹ ',
                                  labelText:
                                      (offer.previousBid == null
                                              ? 'bid_enter'
                                              : 'bid_rebid_label')
                                          .tr(),
                                  errorText: _bidError?.tr(),
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                            if (bidClosed)
                              AppLocalizedText(
                                'bid_closed'.tr(),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: Fonts.sizeRegular + 1,
                                  color: colorRegularSubText,
                                ),
                              )
                            else
                              TripSwipeButton(
                                key: const ValueKey('offer-accept'),
                                label: swipeLabel.tr(args: [time]),
                                loading: busy,
                                lightHandle: true,
                                onPressed: _seconds <= 0
                                    ? null
                                    : (isBid ? _sendBid : _accept),
                              ),
                            if (message != null) ...[
                              const SizedBox(height: 8),
                              AppLocalizedText(
                                message,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: error,
                                  fontSize: Fonts.sizeRegular,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  key: const ValueKey('offer-decline'),
                  onPressed: busy ? null : _skip,
                  iconAlignment: IconAlignment.end,
                  icon: const Icon(Icons.close_rounded, size: 16),
                  label: AppLocalizedText('request_skip'.tr()),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFE11D48),
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white, width: 1.5),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The fare in its own box, with the facts the driver decides on under it.
class _Fare extends StatelessWidget {
  const _Fare({required this.offer});
  final TripOfferData offer;

  @override
  Widget build(BuildContext context) {
    final loaders = offer.loaderCount;
    bool known(String value) => value.isNotEmpty && value != '—';
    final facts = [
      if (offer.isScheduled) 'request_type_scheduled'.tr(),
      if (offer.isOfficeShifting) 'request_type_office'.tr(),
      if (offer.vehicleClass != '—') offer.vehicleType,
      if (known(offer.paymentMethod)) offer.paymentMethod,
      if (loaders > 0)
        (loaders == 1 ? 'request_loader_one' : 'request_loaders').tr(
          args: ['$loaders'],
        ),
    ].join(' • ');
    final pickupTime = offer.pickupTimeLabel;
    return Container(
      // The tinted frame around the fare; gold on Flex 15 jobs (DA-09).
      decoration: BoxDecoration(
        gradient: offer.isFlex15
            ? TripOfferFare.flex15HeaderGradient
            : LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  colorsecondary.withValues(alpha: 0.45),
                  colorsecondary.withValues(alpha: 0.08),
                ],
              ),
      ),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: colorSurface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
          border: Border.all(color: colorAppBarButtonBorder),
        ),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppLocalizedText(
                    '₹${offer.fare}',
                    key: const ValueKey('offer-earning'),
                    translate: false,
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: colorregulartext,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: colorStatusGreen.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Icon(
                      Icons.trending_up_rounded,
                      size: 16,
                      color: colorStatusGreen,
                    ),
                  ),
                ],
              ),
            ),
            if (facts.isNotEmpty) ...[
              const SizedBox(height: 4),
              AppLocalizedText(
                facts,
                key: const ValueKey('offer-facts'),
                translate: false,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  color: colorRegularSubText,
                ),
              ),
            ],
            // A solo Flex order: a second one may follow.
            if (offer.isFlex15) ...[
              const SizedBox(height: 4),
              AppLocalizedText(
                'request_flex_note'.tr(),
                key: const ValueKey('offer-flex-note'),
                translate: false,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  color: colorRegularSubText,
                ),
              ),
            ],
            if (known(pickupTime)) ...[
              const SizedBox(height: 4),
              AppLocalizedText(
                '${'Pick-Up Time'.tr()}: $pickupTime',
                translate: false,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: Fonts.sizeRegular + 1,
                  fontWeight: FontWeight.w700,
                  color: colorsecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One end of the route: its side label and dot, the place with its
/// distance, and the address. A line joins the pickup dot to the drop dot.
class _Stop extends StatelessWidget {
  const _Stop({
    required this.label,
    required this.color,
    required this.place,
    required this.km,
    required this.address,
    required this.first,
  });

  final String label;
  final Color color;
  final String place;
  final double? km;
  final String address;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final name = place.isEmpty || place == '—' ? address : place;
    final dot = Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    final line = Expanded(
      child: Container(width: 1.5, color: themed(0xFFE3E3E3)),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 16,
            child: Center(
              child: RotatedBox(
                quarterTurns: 3,
                child: AppLocalizedText(
                  label,
                  translate: false,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.w600,
                    color: colorRegularSubText,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          // The pickup dot sits at the top, the drop dot at the bottom.
          Column(
            children: first
                ? [const SizedBox(height: 5), dot, line]
                : [line, dot, const SizedBox(height: 5)],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: first ? 12 : 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppLocalizedText(
                    km == null ? name : '$name (${TripOfferData.kmLabel(km!)})',
                    translate: false,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w600,
                      color: colorregulartext,
                    ),
                  ),
                  const SizedBox(height: 3),
                  AppLocalizedText(
                    address,
                    translate: false,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular,
                      color: colorRegularSubText,
                    ),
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
