import '../../../core/widgets/field_error_text.dart';
import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:movezodriver/core/constants/common_images.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../driver/provider/driver_socket_provider.dart';
import '../../driver/widgets/missed_order_dialog.dart';
import '../../driver/widgets/request_closed_overlay.dart';
import '../../vehicle/provider/vehicle_provider.dart';
import '../../vehicle/vehicle_capability.dart';
import '../../driver/provider/driver_home_provider.dart';
import '../data/bid_repository.dart';
import '../models/trip_offer_data.dart';
import '../provider/trip_provider.dart';
import '../widgets/trip_components.dart';
import '../../../core/services/push_notification_service.dart';
import '../../driver/widgets/load_offer_popup.dart' show BannerAnswer;
import '../../settings/screens/help_support_screen.dart';
import 'pickup_direction_screen.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/widgets/decline_icon_button.dart';
import '../../../core/constants/design_metrics.dart';

class NewRequestScreen extends StatefulWidget {
  const NewRequestScreen({
    super.key,
    required this.offerData,
    this.onAcceptanceChanged,
    this.bidRepository = const ApiBidRepository(),
    this.answer,
    this.onNavigatingToTrip,
  });
  final Map<String, dynamic> offerData;
  final ValueChanged<bool>? onAcceptanceChanged;

  /// Accept or Reject tapped on the request's notification.
  final ValueNotifier<BannerAnswer?>? answer;

  /// Called as the accepted job's screen replaces the request.
  final VoidCallback? onNavigatingToTrip;

  /// Used for bid-type loads ([TripOfferData.isBidRequest]).
  final BidRepository bidRepository;

  @override
  State<NewRequestScreen> createState() => _NewRequestScreenState();
}

class _NewRequestScreenState extends State<NewRequestScreen> {
  late int _seconds;
  Timer? _timer;
  late DateTime _expiresAt;
  bool _expired = false;

  // Bid-type loads only.
  final _bid = TextEditingController();
  final _loaderNames = <TextEditingController>[];
  final _loaderPhones = <TextEditingController>[];
  int _loaders = 1;
  bool _sendingBid = false;
  String? _bidError;

  TripOfferData get offer => TripOfferData(widget.offerData);

  void _takeBannerAnswer() {
    final answer = widget.answer?.value;
    if (!mounted ||
        _expired ||
        answer == null ||
        answer.loadId != offer.loadId) {
      return;
    }
    widget.answer!.value = null;
    answer.accept ? _accept() : _decline();
  }

  @override
  void initState() {
    super.initState();
    widget.answer?.addListener(_takeBannerAnswer);
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeBannerAnswer());
    _seconds = offer.remainingSeconds;
    _expiresAt = DateTime.now().add(Duration(seconds: _seconds));
    if (_seconds <= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _expire());
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final remaining = _expiresAt.difference(DateTime.now()).inMilliseconds;
      setState(() => _seconds = remaining <= 0 ? 0 : (remaining / 1000).ceil());
      if (_seconds == 0) _expire();
    });
  }

  /// An Accept is on its way to the server.
  bool _accepting = false;

  void _expire() {
    // The server's answer to an Accept already sent decides.
    if (_accepting) return;
    _close(RequestClosedKind.expired);
  }

  /// DA-15: the request went away before the driver could act (time ran
  /// out, or accepting/declining found it already taken, expired or
  /// cancelled). Close the popup, say why in a 2-second overlay, and leave
  /// the driver on the Job Board with nothing to do.
  void _close(RequestClosedKind kind) {
    if (!mounted || _expired) return;
    _expired = true;
    _timer?.cancel();
    widget.onAcceptanceChanged?.call(false);
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    final socket = context.read<DriverSocketProvider>()..clearOffer();
    if (route != null && route.isActive) {
      navigator.removeRoute(route);
      if (kind == RequestClosedKind.expired) {
        // This phone's countdown: the server may disagree.
        unawaited(explainTimedOutRequest(navigator, socket, offer.loadId));
      } else {
        RequestClosedOverlay.show(navigator, kind);
      }
    }
  }

  @override
  void dispose() {
    widget.answer?.removeListener(_takeBannerAnswer);
    _timer?.cancel();
    _bid.dispose();
    for (final c in [..._loaderNames, ..._loaderPhones]) {
      c.dispose();
    }
    super.dispose();
  }

  void _addLoader() => setState(() {
    _loaderNames.add(TextEditingController());
    _loaderPhones.add(TextEditingController());
  });

  /// DA-13: Labour (loaders) is offered only on Eicher 14ft / Truck 17–19ft
  /// jobs; for every other vehicle class it is absent from the request.
  bool get _labourAllowed {
    final vehicles = context.read<VehicleProvider?>();
    return vehicles != null
        ? vehicles.isLargeTruckClass(
            offer.vehicleClass,
            capacityKg: offer.vehicleCapacityKg,
          )
        : VehicleCapability.isLargeTruck(
            labels: [offer.vehicleClass],
            capacityKg: offer.vehicleCapacityKg,
          );
  }

  Future<void> _sendBid() async {
    if (_expired || _seconds <= 0) return;
    final amount = num.tryParse(_bid.text.trim());
    if (amount == null || amount <= 0) {
      setState(() => _bidError = 'bid_enter_amount');
      return;
    }
    setState(() {
      _sendingBid = true;
      _bidError = null;
    });
    final result = await widget.bidRepository.sendBid(
      TripBid(
        loadId: offer.loadId,
        amount: amount,
        loaderCount: _labourAllowed ? _loaders : 0,
        loaders: [
          if (_labourAllowed)
            for (var i = 0; i < _loaderNames.length; i++)
              if (_loaderNames[i].text.trim().isNotEmpty)
                (
                  name: _loaderNames[i].text.trim(),
                  phone: _loaderPhones[i].text.trim(),
                ),
        ],
      ),
    );
    if (!mounted) return;
    setState(() => _sendingBid = false);
    if (!result.sent) {
      setState(() => _bidError = result.messageKey ?? 'bid_failed');
      return;
    }
    // The new bid shows in My Bids straight away.
    final trips = context.read<TripProvider?>();
    if (trips != null) unawaited(trips.reloadBids());
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: AppLocalizedText('bid_sent_message'.tr()),
      ),
    );
    Navigator.maybePop(context);
  }

  Future<void> _accept() async {
    if (_accepting || _expired || _seconds <= 0) return;
    widget.onAcceptanceChanged?.call(true);
    final provider = context.read<TripProvider>();
    _accepting = true;
    final bool success;
    try {
      success = await provider.acceptLoad(
        loadId: offer.loadId,
        vehicleId: offer.vehicleIdFor(
          context.read<DriverHomeProvider?>()?.onlineVehicleId,
        ),
        scheduled: offer.isScheduled,
      );
    } finally {
      _accepting = false;
    }
    if (!mounted) return;
    if (!success) {
      // The selection may have changed on the server: read it again.
      unawaited(
        context.read<DriverHomeProvider?>()?.refreshOnlineLocation() ??
            Future.value(false),
      );
      final closed = provider.acceptClosedKind;
      if (closed != null) return _close(closed);
      if (_seconds <= 0) return _expire();
      widget.onAcceptanceChanged?.call(false);
      return _showError(provider.errorMessage);
    }
    _timer?.cancel();
    context.read<DriverSocketProvider>().clearOffer();
    if (provider.acceptedScheduled ?? offer.isScheduled) {
      // DA-20: no trip screen now; back to where the driver was, and the job
      // waits on Home until 30 minutes before its pickup.
      final messenger = ScaffoldMessenger.of(context);
      unawaited(provider.loadOrders());
      widget.onNavigatingToTrip?.call();
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: AppLocalizedText('scheduled_accepted_message'.tr()),
        ),
      );
      return;
    }
    if (provider.acceptedQueued) {
      // Queued behind the current trip: it stays the live one.
      final messenger = ScaffoldMessenger.of(context);
      await provider.reserveNextTrip(provider.tripId!, widget.offerData);
      unawaited(provider.loadOrders());
      widget.onNavigatingToTrip?.call();
      if (!mounted) return;
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: AppLocalizedText('next_trip_reserved_message'.tr()),
        ),
      );
      return;
    }
    widget.onNavigatingToTrip?.call();
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => PickupDirectionScreen(
          tripId: provider.tripId!,
          offerData: widget.offerData,
        ),
      ),
    );
  }

  Future<void> _decline() async {
    final provider = context.read<DriverSocketProvider>();
    final success = await provider.reject();
    if (!mounted) return;
    if (success) {
      Navigator.pop(context);
      return;
    }
    final closed = provider.submitClosedKind;
    if (closed != null) return _close(closed);
    _showError(provider.errorMessage);
  }

  void _showError(String? message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: AppLocalizedText(
            message ?? 'Unable to complete this action',
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade700,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TripProvider>();
    final minutes = (_seconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_seconds % 60).toString().padLeft(2, '0');
    return Scaffold(
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(25, 10, 25, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (offer.isBidRequest && offer.isBidClosed)
                const SizedBox.shrink()
              else
                // Decline (square) before Accept / Send bid.
                Row(
                  children: [
                    DeclineIconButton(
                      onPressed: provider.isLoading ? null : _decline,
                      filled: true,
                      borderRadius: DesignMetrics.buttonRadius,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: offer.isBidRequest
                          ? TripPrimaryButton(
                              label: offer.previousBid == null
                                  ? 'bid_send'.tr()
                                  : 'bid_rebid'.tr(),
                              loading: _sendingBid,
                              onPressed: _seconds > 0 && !_sendingBid
                                  ? _sendBid
                                  : null,
                              showArrow: true,
                              height: 46,
                              borderRadius: DesignMetrics.buttonRadius,
                            )
                          : TripPrimaryButton(
                              label: 'Accept Job',
                              loading: provider.isLoading,
                              onPressed: _seconds > 0 && !provider.isLoading
                                  ? _accept
                                  : null,
                              showArrow: true,
                              height: 46,
                              borderRadius: DesignMetrics.buttonRadius,
                            ),
                    ),
                  ],
                ),
              if (offer.isScheduled) ...[
                const SizedBox(height: 10),
                TripHelpCard(
                  onConnect: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const HelpSupportScreen(),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      backgroundColor: colorbackground,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(25, 4, 25, 20),
          children: [
            TripPageHeader(
              title: offer.requestTitle,
              subtitle: offer.isScheduled
                  ? 'schedule_request_subtitle'.tr()
                  : 'request_screen_subtitle'.tr(),
              showMuteAction: true,
              onMute: () =>
                  unawaited(PushNotificationService.instance.stopRequestRing()),
            ),
            if (offer.isScheduled) ...[
              const SizedBox(height: 8),
              TripScheduledSlotCard(offer: offer),
            ],
            if (offer.isBidRequest && offer.isBidClosed) ...[
              const SizedBox(height: 8),
              const _BidClosedBanner(),
            ],
            const SizedBox(height: 16),
            // Center(
            //   child: Container(
            //     width: 160,
            //     height: 160,
            //     decoration: BoxDecoration(
            //       color: colorWhite,
            //       border: BoxBorder.all(
            //         color: colorPrimary,
            //         width: 6
            //       ),
            //       shape: BoxShape.circle,
            //     ),
            //     child: Stack(
            //       alignment: Alignment.center,
            //       children: [
            //         CircularProgressIndicator(
            //           value: offer.remainingSeconds == 0
            //               ? 0
            //               : _seconds / offer.remainingSeconds,
            //           strokeWidth: 7,
            //           backgroundColor: colorWhite,
            //
            //           color: colorsecondary,
            //
            //         ),
            //         Column(
            //           mainAxisSize: MainAxisSize.min,
            //           children: [
            //             const Text(
            //               'Accept in',
            //               style: TextStyle(fontSize: Fonts.sizeRegular, color: Colors.grey),
            //             ),
            //             Text(
            //               '$minutes:$seconds',
            //               style: const TextStyle(
            //                 fontSize: 30,
            //                 fontWeight: FontWeight.w700,
            //               ),
            //             ),
            //           ],
            //         ),
            //       ],
            //     ),
            //   ),
            // ),
            // A closed bid is read-only: no countdown.
            if (!(offer.isBidRequest && offer.isBidClosed))
              Center(
                child: SizedBox(
                  width: 160,
                  height: 160,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 150,
                        height: 150,
                        child: CircularProgressIndicator(
                          value: offer.remainingSeconds == 0
                              ? 0
                              : (_seconds / offer.remainingSeconds).clamp(
                                  0.0,
                                  1.0,
                                ),
                          strokeWidth: 10,
                          strokeCap: StrokeCap.round,

                          // Blue progress
                          valueColor: AlwaysStoppedAnimation<Color>(
                            colorsecondary,
                          ),

                          // Grey remaining portion
                          backgroundColor: themed(0xFFE0E0E0),
                        ),
                      ),

                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppLocalizedText(
                            offer.isBidRequest ? 'bid_in'.tr() : 'Accept in',
                            style: TextStyle(
                              fontSize: Fonts.sizeRegular,
                              color: themed(0xFF616161),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          AppLocalizedText(
                            '$minutes:$seconds',
                            style: TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w700,
                              color: colorregulartext,
                              height: 1,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Center(
              // Wraps so a SCHEDULED badge never overflows a narrow screen.
              child: Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: themed(0xFFF0F3FF),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Image.asset(
                          CommonImages.New_request,
                          width: 12,
                          height: 12,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: AppLocalizedText(
                            offer.requestBadge,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colorsecondary,
                              fontSize: Fonts.sizeBold,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // DA-08 / DA-09: big fare; gold frame + badge on Flex 15.
            TripOfferFare(offer: offer),
            if (offer.collectLine.isNotEmpty)
              Center(
                child: AppLocalizedText(
                  offer.collectLine,
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    color: colorregulartext,
                  ),
                ),
              ),
            const SizedBox(height: 18),
            if (offer.isOfficeShifting) ...[
              TripScheduleCard(label: offer.scheduledAtLabel),
              const SizedBox(height: 12),
            ],
            TripShipmentSummaryCard(
              details: [
                offer.vehicleType,
                offer.vehicleCapacity,
                'Shipment Type ${switch (offer.flowType) {
                  TripFlowType.instant => 'Instant',
                  TripFlowType.scheduled => 'Scheduled',
                  TripFlowType.officeShifting => 'Office Shifting',
                }}',
              ].where((part) => part.trim().isNotEmpty).join(' • '),
              reference: offer.orderId,
              status: 'New Request',
            ),
            const SizedBox(height: 12),
            TripFromToCard(offer: offer),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: colorSurface,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TripInfoTile(
                      icon: CommonImages.tabler_truck,
                      label: 'Vehicle',
                      value: offer.vehicleType,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: TripInfoTile(
                      icon: CommonImages.goods_Box,
                      label: 'Goods',
                      value: offer.goodsType,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: TripInfoTile(
                      icon: CommonImages.Weigher,
                      label: 'Weight',
                      value: offer.weight,
                    ),
                  ),
                  if (_labourAllowed) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: TripInfoTile(
                        icon: CommonImages.User_Hands,
                        label: 'Loader',
                        value: '${offer.loaderCount} Req',
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (offer.isBidRequest && !offer.isBidClosed) ..._bidSections(),
            if (offer.isOfficeShifting && offer.requiresLoader) ...[
              const SizedBox(height: 14),
              TripLoaderDetailsCard(offer: offer),
            ],
            if (offer.isOfficeShifting) ...[
              const SizedBox(height: 14),
              TripGateAccessCard(offer: offer),
            ],
            const SizedBox(height: 14),
            TripRequestSummaryCard(offer: offer, showCustomer: false),
            if (offer.mediaUrls.isNotEmpty) ...[
              const SizedBox(height: 16),
              TripMediaGallery(urls: offer.mediaUrls),
            ],
            const SizedBox(height: 12),
            if (offer.instructions.isNotEmpty)
              TripInstructionCard(text: offer.instructions),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  /// Loader count, bid amount and loader details for a bid-type load.
  List<Widget> _bidSections() {
    final previous = offer.previousBid;
    InputDecoration plain(String hint) => InputDecoration(
      hintText: hint,
      isDense: true,
      filled: false,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      contentPadding: EdgeInsets.zero,
    );
    Widget box(Widget child) => Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colorAppBarButtonBorder),
      ),
      child: child,
    );
    Widget stepButton(IconData icon, VoidCallback? onTap) => InkWell(
      onTap: onTap,
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
          border: Border.all(color: colorAppBarButtonBorder),
        ),
        child: Icon(icon, size: 16, color: colorregulartext),
      ),
    );
    final labour = _labourAllowed;
    return [
      if (labour) ...[
        const SizedBox(height: 12),
        box(
          Row(
            children: [
              Image.asset(CommonImages.User_Hands, width: 22, height: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppLocalizedText(
                      'bid_loaders_title'.tr(),
                      style: TextStyle(
                        fontSize: Fonts.sizeRegular - 1,
                        fontWeight: FontWeight.w600,
                        color: colorregulartext,
                      ),
                    ),
                    AppLocalizedText(
                      'bid_loaders_body'.tr(),
                      style: TextStyle(
                        fontSize: 7.5,
                        color: colorRegularSubText,
                      ),
                    ),
                  ],
                ),
              ),
              stepButton(
                Icons.remove_rounded,
                _loaders > 0 ? () => setState(() => _loaders--) : null,
              ),
              Container(
                width: 28,
                height: 28,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: colorsecondary),
                ),
                child: AppLocalizedText(
                  '$_loaders',
                  translate: false,
                  style: TextStyle(
                    fontSize: Fonts.sizeBold,
                    color: colorregulartext,
                  ),
                ),
              ),
              stepButton(
                Icons.add_rounded,
                _loaders < 9 ? () => setState(() => _loaders++) : null,
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 12),
      box(
        Row(
          children: [
            AppIcon(
              CommonImages.Raise_Dispute,
              size: 20,
              color: colorregulartext,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppLocalizedText(
                    (previous == null ? 'bid_enter' : 'bid_rebid_label').tr(),
                    style: TextStyle(fontSize: 7.5, color: colorRegularSubText),
                  ),
                  TextField(
                    controller: _bid,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(7),
                    ],
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular + 1,
                      color: colorregulartext,
                    ),
                    decoration: plain('₹650'),
                    onChanged: (_) {
                      if (_bidError != null) setState(() => _bidError = null);
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      if (_bidError != null) FieldErrorText(_bidError!.tr()),
      if (previous != null) ...[
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(Icons.error_rounded, size: 15, color: themed(0xFFE5252A)),
            const SizedBox(width: 6),
            AppLocalizedText(
              'bid_previous'.tr(args: [TripOfferData.formatAmount(previous)]),
              style: TextStyle(
                fontSize: Fonts.sizeRegular - 2,
                color: colorRegularSubText,
              ),
            ),
          ],
        ),
      ],
      if (labour) ...[
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: AppLocalizedText(
                'bid_loader_details'.tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeRegular + 1,
                  fontWeight: FontWeight.w700,
                  color: colorregulartext,
                ),
              ),
            ),
            InkWell(
              onTap: _loaderNames.length < _loaders ? _addLoader : null,
              child: AppLocalizedText(
                'bid_add'.tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeRegular - 1,
                  fontWeight: FontWeight.w700,
                  color: _loaderNames.length < _loaders
                      ? colorsecondary
                      : colorRegularSubText,
                ),
              ),
            ),
          ],
        ),
        for (var i = 0; i < _loaderNames.length; i++) ...[
          const SizedBox(height: 8),
          box(
            Column(
              children: [
                for (final (icon, controller, hint, phone) in [
                  (
                    Icons.person_outline_rounded,
                    _loaderNames[i],
                    'office_full_name',
                    false,
                  ),
                  (
                    Icons.phone_outlined,
                    _loaderPhones[i],
                    'office_phone',
                    true,
                  ),
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Icon(icon, size: 18, color: colorregulartext),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: controller,
                            keyboardType: phone
                                ? TextInputType.phone
                                : TextInputType.name,
                            inputFormatters: phone
                                ? [
                                    FilteringTextInputFormatter.digitsOnly,
                                    LengthLimitingTextInputFormatter(10),
                                  ]
                                : null,
                            style: TextStyle(
                              fontSize: Fonts.sizeRegular,
                              color: colorregulartext,
                            ),
                            decoration: plain(hint.tr()),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    ];
  }
}

/// Shown on a bid that was rejected or cancelled; nothing can be changed.
class _BidClosedBanner extends StatelessWidget {
  const _BidClosedBanner();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: themed(0xFFFCE4E4),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      children: [
        Icon(Icons.cancel_rounded, size: 16, color: themed(0xFFE5252A)),
        const SizedBox(width: 6),
        Expanded(
          child: AppLocalizedText(
            'bid_closed'.tr(),
            style: TextStyle(
              fontSize: Fonts.sizeRegular,
              fontWeight: FontWeight.w600,
              color: themed(0xFFE5252A),
            ),
          ),
        ),
      ],
    ),
  );
}
