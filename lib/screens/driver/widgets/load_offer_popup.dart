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
import '../../orders/screens/order_activity_card.dart'
    show orderBlue, orderGradient;
import '../../settings/screens/help_support_screen.dart';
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
              color: colorbackground,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              elevation: 6,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Fare(offer: offer, clock: bidClosed ? null : clock),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                    child: Column(
                      children: [
                        _Summary(offer: offer),
                        const SizedBox(height: 14),
                        _Stop(
                          label: 'request_pickup_side'.tr(),
                          color: orderBlue,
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
                          color: themed(0xFFB3261E),
                          place: offer.dropPlace,
                          km: offer.tripLegKm,
                          address: offer.dropAddress,
                          first: false,
                        ),
                        const SizedBox(height: 12),
                        _Stats(offer: offer),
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
                          Row(
                            children: [
                              Expanded(
                                child: KeyedSubtree(
                                  key: const ValueKey('offer-decline'),
                                  child: TripSecondaryButton(
                                    label: 'request_decline'.tr(),
                                    onPressed: busy ? null : _skip,
                                  ),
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
                                    showArrow: true,
                                    height: 46,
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
                        const SizedBox(height: 10),
                        TripHelpCard(
                          onConnect: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const HelpSupportScreen(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                    ),
                  ),
                  // The time left, as a bar along the bottom.
                  if (!bidClosed)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: (_seconds / total).clamp(0.0, 1.0),
                        child: Container(height: 6, color: orderBlue),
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
                  fontSize: 22,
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
                    fontSize: 28,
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

/// "Summary of Shipment": the load facts, the reference and request type.
class _Summary extends StatelessWidget {
  const _Summary({required this.offer});
  final TripOfferData offer;

  @override
  Widget build(BuildContext context) {
    bool known(String value) => value.isNotEmpty && value != '—';
    final loaders = offer.loaderCount;
    final facts = [
      if (offer.vehicleClass != '—') offer.vehicleType,
      if (known(offer.weight)) offer.weight,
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
    ].join(' • ');
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLocalizedText(
                  'Summary of Shipment',
                  translate: false,
                  style: TextStyle(
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
                if (facts.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  AppLocalizedText(
                    facts,
                    key: const ValueKey('offer-facts'),
                    translate: false,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 9, color: colorRegularSubText),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (known(offer.orderId))
                AppLocalizedText(
                  offer.orderId,
                  translate: false,
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: orderBlue.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: AppLocalizedText(
                  offer.requestBadge,
                  translate: false,
                  style: TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.w700,
                    color: orderBlue,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Distance, vehicle, payment and loaders in one row.
class _Stats extends StatelessWidget {
  const _Stats({required this.offer});
  final TripOfferData offer;

  @override
  Widget build(BuildContext context) {
    bool known(String value) => value.isNotEmpty && value != '—';
    final loaders = offer.loaderCount;
    final km = offer.tripLegKm;
    final items = <(IconData, String)>[
      if (km != null)
        (Icons.route_rounded, TripOfferData.kmLabel(km))
      else if (known(offer.tripDistance))
        (Icons.route_rounded, offer.tripDistance),
      if (offer.vehicleClass != '—')
        (Icons.local_shipping_outlined, offer.vehicleType),
      if (known(offer.paymentMethod))
        (Icons.payments_outlined, offer.paymentMethod),
      if (loaders > 0)
        (
          Icons.person_outline_rounded,
          (loaders == 1 ? 'request_loader_one' : 'request_loaders').tr(
            args: ['$loaders'],
          ),
        ),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      decoration: BoxDecoration(
        color: themed(0xFFF1F1F1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: themed(0xFFE6E6E6)),
      ),
      child: Row(
        children: [
          for (final (icon, text) in items)
            Expanded(
              child: Column(
                children: [
                  Icon(icon, size: 20, color: colorRegularSubText),
                  const SizedBox(height: 4),
                  AppLocalizedText(
                    text,
                    translate: false,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular,
                      color: colorregulartext,
                    ),
                  ),
                ],
              ),
            ),
        ],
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
