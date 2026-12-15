import 'dart:async';

import 'package:movezodriver/core/widgets/route_rail.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/decline_icon_button.dart';
import '../../trip_module/data/bid_repository.dart';
import '../../trip_module/models/trip_offer_data.dart';
import '../../trip_module/provider/trip_provider.dart';
import '../../trip_module/widgets/trip_components.dart';
import '../../trip_module/widgets/trip_extra_stops.dart';
import '../../orders/screens/order_activity_card.dart'
    show orderBlue, orderGradient;
import '../provider/driver_socket_provider.dart';
import '../../../core/constants/common_images.dart';
import '../../../core/services/push_notification_service.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../active_search/screens/active_job_search_screen.dart';
import 'request_closed_overlay.dart';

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
    this.closedBy,
    super.key,
  });

  /// Set when the server closes the request while it is on screen; the card
  /// then says why, in place, instead of a second popup.
  final ValueNotifier<RequestClosedKind?>? closedBy;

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

  /// Why the request can no longer be accepted; the card then says so.
  RequestClosedKind? _closed;

  void _takeClosed() {
    final kind = widget.closedBy?.value;
    if (kind == null || !mounted || _accepting) return;
    _timer?.cancel();
    _expired = true;
    setState(() => _closed = kind);
  }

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
    widget.closedBy?.addListener(_takeClosed);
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
    final socket = context.read<DriverSocketProvider>()..clearOffer();
    unawaited(PushNotificationService.instance.stopRequestRing());
    setState(() => _closed = RequestClosedKind.expired);
    // The overlay then knows a new request may replace this card.
    widget.closedBy?.value ??= RequestClosedKind.expired;
    // Taken or cancelled meanwhile: that is said instead.
    unawaited(
      socket.whyOfferClosed(widget.offer.loadId).then((kind) {
        if (mounted && kind != null && kind != _closed) {
          setState(() => _closed = kind);
        }
      }),
    );
  }

  @override
  void dispose() {
    widget.answer?.removeListener(_takeBannerAnswer);
    widget.closedBy?.removeListener(_takeClosed);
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
    final closed = _closed;
    if (closed != null) return _closedCard(closed);
    final offer = widget.offer;
    final trip = context.watch<TripProvider>();
    final socket = context.watch<DriverSocketProvider>();
    final busy = trip.isLoading || socket.isSubmitting || _sendingBid;
    final message = trip.errorMessage ?? socket.errorMessage;
    final isBid = offer.isBidRequest;
    final bidClosed = isBid && offer.isBidClosed;
    final total = widget.offer.remainingSeconds <= 0
        ? 1
        : widget.offer.remainingSeconds;
    final clock =
        '${(_seconds ~/ 60).toString().padLeft(2, '0')}:'
        '${(_seconds % 60).toString().padLeft(2, '0')}';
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
            child: Material(
              key: const ValueKey('offer-popup-card'),
              color: themed(0xFFF9F9F9),
              // Drawn over the header, so the outline runs round the card.
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: orderBlue, width: 1.5),
              ),
              borderOnForeground: true,
              clipBehavior: Clip.antiAlias,
              elevation: 6,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Fare(offer: offer, clock: bidClosed ? null : clock),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: Column(
                      children: [
                        _Stop(
                          label: 'request_pickup_side'.tr(),
                          color: RouteDot.pickup,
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
                          color: RouteDot.drop,
                          place: offer.dropPlace,
                          km: offer.tripLegKm,
                          address: offer.dropAddress,
                          first: false,
                        ),
                        const SizedBox(height: 12),
                        _Facts(offer: offer),
                        if (offer.pickupTimeLabel != '—') ...[
                          const SizedBox(height: 10),
                          Align(
                            alignment: Alignment.centerRight,
                            child: AppLocalizedText(
                              '${'Pick-Up Time'.tr()}: ${offer.pickupTimeLabel}',
                              translate: false,
                              style: TextStyle(
                                fontSize: Fonts.sizeRegular,
                                fontWeight: FontWeight.w700,
                                color: orderBlue,
                              ),
                            ),
                          ),
                        ],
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
                            onChanged: (_) {
                              if (_bidError != null) {
                                setState(() => _bidError = null);
                              }
                            },
                          ),
                          const SizedBox(height: 10),
                        ],
                        if (bidClosed)
                          AppLocalizedText(
                            'bid_closed'.tr(),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: Fonts.sizeRegular,
                              color: colorRegularSubText,
                            ),
                          )
                        else
                          Row(
                            children: [
                              KeyedSubtree(
                                key: const ValueKey('offer-decline'),
                                child: DeclineIconButton(
                                  onPressed: busy ? null : _skip,
                                  size: 46,
                                  color: const Color(0xFFFF383C),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: KeyedSubtree(
                                  key: const ValueKey('offer-accept'),
                                  child: TripPrimaryButton(
                                    label: isBid
                                        ? (offer.previousBid == null
                                              ? 'bid_send'.tr()
                                              : 'bid_rebid'.tr())
                                        : 'Accept Job',
                                    loading: busy,
                                    onPressed: _seconds <= 0
                                        ? null
                                        : (isBid ? _sendBid : _accept),
                                  ),
                                ),
                              ),
                            ],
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
                        const SizedBox(height: 12),
                      ],
                    ),
                  ),
                  // The time left, as a bar along the bottom.
                  if (!bidClosed)
                    Container(
                      height: 6,
                      color: themed(0xFFE2E2E2),
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: (_seconds / total).clamp(0.0, 1.0),
                        heightFactor: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: orderBlue,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

extension on _LoadOfferPopupState {
  /// The same card, now saying why the request can't be accepted. A missed
  /// request can still be found in Active Job Search while the server keeps
  /// it open.
  Widget _closedCard(RequestClosedKind kind) {
    final (image, title, body) = switch (kind) {
      RequestClosedKind.taken => (
        CommonImages.partnerJobTaken,
        'request_taken_title',
        'request_taken_body',
      ),
      RequestClosedKind.expired => (
        CommonImages.partnerTimesUp,
        'request_expired_title',
        'request_expired_body',
      ),
      RequestClosedKind.customerCancelled => (
        CommonImages.partnerCustomerCancelled,
        'request_cancelled_title',
        'request_cancelled_body',
      ),
    };
    void close() => Navigator.pop(context);
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Material(
              key: ValueKey('offer-closed-${kind.name}'),
              color: colorSurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: orderBlue, width: 1.5),
              ),
              elevation: 6,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(image, height: 110, fit: BoxFit.contain),
                    const SizedBox(height: 12),
                    AppLocalizedText(
                      title.tr(),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: Fonts.satoshiBold,
                        fontSize: Fonts.sizeTitle,
                        fontWeight: FontWeight.w700,
                        color: colorregulartext,
                      ),
                    ),
                    const SizedBox(height: 6),
                    AppLocalizedText(
                      body.tr(),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: Fonts.sizeRegular,
                        color: colorRegularSubText,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: MovezoOutlinedButton(
                            key: const ValueKey('offer-closed-close'),
                            label: 'request_close'.tr(),
                            onPressed: close,
                          ),
                        ),
                        if (kind == RequestClosedKind.expired) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: MovezoPrimaryButton(
                              key: const ValueKey('offer-closed-view'),
                              label: 'request_view_order'.tr(),
                              icon: null,
                              onPressed: () {
                                final navigator = Navigator.of(context);
                                close();
                                navigator.push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        const ActiveJobSearchScreen(),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The blue header: the time left, and the earning.
class _Fare extends StatelessWidget {
  const _Fare({required this.offer, required this.clock});
  final TripOfferData offer;

  /// "00:28"; null when there is no countdown (a closed bid).
  final String? clock;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('offer-header'),
    padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
    decoration: BoxDecoration(
      // Gold on Flex 15 jobs (DA-09).
      gradient: offer.isFlex15
          ? TripOfferFare.flex15HeaderGradient
          : orderGradient,
    ),
    child: Column(
      children: [
        Row(
          children: [
            if (clock != null) ...[
              const Icon(Icons.timer_outlined, color: Colors.white, size: 22),
              const SizedBox(width: 8),
              AppLocalizedText(
                clock!,
                translate: false,
                style: const TextStyle(
                  fontSize: Fonts.sizeHeading,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ],
            const Spacer(),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                AppLocalizedText(
                  'EST. EARNING',
                  translate: false,
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    letterSpacing: 0.6,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
                AppLocalizedText(
                  '₹${offer.fare}',
                  key: const ValueKey('offer-earning'),
                  translate: false,
                  style: const TextStyle(
                    fontSize: Fonts.sizeDisplay,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ],
        ),
        // A solo Flex order: a second one may follow.
        if (offer.isFlex15) ...[
          const SizedBox(height: 6),
          AppLocalizedText(
            'request_flex_note'.tr(),
            key: const ValueKey('offer-flex-note'),
            translate: false,
            style: const TextStyle(
              fontSize: Fonts.sizeRegular,
              color: Colors.white,
            ),
          ),
        ],
      ],
    ),
  );
}

/// "Pickup Truck • Up to 1500 kg • 12 km", with whatever else the request
/// says: next trip, scheduled, office, loaders, payment.
class _Facts extends StatelessWidget {
  const _Facts({required this.offer});
  final TripOfferData offer;

  @override
  Widget build(BuildContext context) {
    bool known(String value) => value.isNotEmpty && value != '—';
    final loaders = offer.loaderCount;
    final km = offer.tripLegKm;
    final facts = [
      if (offer.vehicleClass != '—') offer.vehicleType,
      if (offer.vehicleCapacity.isNotEmpty)
        offer.vehicleCapacity
      else if (known(offer.weight))
        offer.weight,
      if (km != null)
        TripOfferData.kmLabel(km)
      else if (known(offer.tripDistance))
        offer.tripDistance,
      if (offer.willQueue)
        offer.queuedBehindTripId.isEmpty
            ? 'next_trip_after_current'.tr()
            : 'next_trip_after_current_id'.tr(args: [offer.queuedBehindTripId]),
      if (offer.isScheduled) 'request_type_scheduled'.tr(),
      if (offer.isOfficeShifting) 'request_type_office'.tr(),
      if (loaders > 0)
        (loaders == 1 ? 'request_loader_one' : 'request_loaders').tr(
          args: ['$loaders'],
        ),
      if (known(offer.paymentMethod)) offer.paymentMethod,
    ].join(' • ');
    if (facts.isEmpty) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: AppLocalizedText(
        facts,
        key: const ValueKey('offer-facts'),
        translate: false,
        style: TextStyle(
          fontSize: Fonts.sizeRegular,
          fontWeight: FontWeight.w500,
          color: orderBlue,
        ),
      ),
    );
  }
}

/// One end of the route, as in the request design: the dot (a line joins
/// the pickup dot to the drop dot), a small label and the place name. A
/// divider separates pickup from drop.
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
    final name = address.isEmpty || address == '—' ? place : address;
    return RouteRailRow(
      color: color,
      lineHeight: Fonts.sizeRegular * 1.3,
      first: first,
      last: !first,
      spacing: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppLocalizedText(
            [
              label,
              if (place.isNotEmpty && place != '—' && place != address)
                '- $place',
              if (km != null) '(${TripOfferData.kmLabel(km!)})',
            ].join(' '),
            translate: false,
            style: TextStyle(
              fontSize: Fonts.sizeRegular,
              height: 1.3,
              color: colorRegularSubText,
            ),
          ),
          AppLocalizedText(
            name,
            translate: false,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: Fonts.sizeTitle,
              height: 1.25,
              fontWeight: FontWeight.w500,
              color: colorregulartext,
            ),
          ),
          if (first) Divider(height: 22, color: themed(0xFFE3E3E3)),
        ],
      ),
    );
  }
}
