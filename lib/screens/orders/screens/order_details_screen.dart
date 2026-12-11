import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:movezodriver/core/constants/color_constant.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:movezodriver/core/constants/common_images.dart';
import 'package:movezodriver/core/constants/design_metrics.dart';
import 'package:movezodriver/core/services/shared_preferences.dart';
import 'package:movezodriver/core/services/trip_details_service.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/widgets/app_localized_text.dart';

import '../../trip_module/models/trip_offer_data.dart';
import '../../trip_module/widgets/payment_fare_card.dart';
import '../../trip_module/widgets/trip_components.dart';
import '../models/driver_order.dart';
import '../models/order_goods.dart';
import 'order_navigation.dart';

/// Read-only details for an order from My Orders: the history row, completed
/// by the trip API (fare breakdown, vehicle, receiver). Fields the
/// server does not send are left out.
class OrderDetailsScreen extends StatefulWidget {
  const OrderDetailsScreen({
    super.key,
    required this.order,
    this.loadTripDetails,
  });

  final DriverOrder order;

  /// Reads the trip; the trip API by default (tests pass their own).
  final Future<Map<String, dynamic>?> Function(String tripId)? loadTripDetails;

  @override
  State<OrderDetailsScreen> createState() => _OrderDetailsScreenState();
}

class _OrderDetailsScreenState extends State<OrderDetailsScreen> {
  DriverOrder get order => widget.order;

  Map<String, dynamic> _details = const {};
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (order.tripId.isEmpty) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    Map<String, dynamic>? details;
    try {
      details = await (widget.loadTripDetails ?? fetchTripDetails)(
        order.tripId,
      );
    } catch (error) {}
    if (!mounted) return;
    setState(() {
      _loading = false;
      _failed = details == null;
      if (details != null) _details = TripOfferData(details).raw;
    });
  }

  /// "two_wheeler" / "standalone" → "Two Wheeler" / "Standalone".
  static String _words(dynamic value) => '${value ?? ''}'
      .split(RegExp(r'[_\s-]+'))
      .where((word) => word.isNotEmpty)
      .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
      .join(' ');

  static Map<String, dynamic> _map(dynamic value) => value is Map
      ? Map<String, dynamic>.from(value)
      : const <String, dynamic>{};

  @override
  Widget build(BuildContext context) {
    final offer = TripOfferData(
      TripOfferData.mergeData(TripOfferData(order.data).raw, _details),
    );
    final statusColor = order.statusKey == 'cancelled'
        ? themed(0xFFD93645)
        : order.isActive
        ? colorsecondary
        : themed(0xFF18AE00);
    // The trip fare: from the trip data, else the order list's amount.
    final fare = _known(offer.fare)
        ? '₹${offer.fare}'
        : _known(order.amount)
        ? order.amount
        : null;
    final vehicle = _map(offer.raw['vehicle']);
    final capacity = '${vehicle['capacityKg'] ?? ''}';
    final trip = [
      (CommonImages.Box, 'Booking type', _words(offer.raw['type'])),
      (CommonImages.Payment_Tyoe, 'Payment type', offer.paymentMethod),
      (
        CommonImages.Clock_Circle,
        'order_scheduled_for'.tr(),
        offer.isScheduled && offer.scheduledAt != null
            ? '${offer.scheduledDateLabel}, ${offer.scheduledSlotLabel}'
            : '',
      ),
      (CommonImages.Document, 'order_distance'.tr(), offer.tripDistance),
    ].where((row) => _known(row.$3)).toList();
    final hasBreakdown = offer.fareLines.isNotEmpty;
    final vehicleRows = [
      (CommonImages.tabler_truck, 'Vehicle', offer.vehicleType),
      (
        CommonImages.vehicle_Details,
        'Vehicle number',
        '${vehicle['registrationNumber'] ?? ''}',
      ),
      (CommonImages.vehicle_Details, 'Fuel type', _words(vehicle['fuelType'])),
      (
        CommonImages.Weigher,
        'Capacity',
        capacity.isEmpty ? '' : '$capacity kg',
      ),
    ].where((row) => _known(row.$3)).toList();
    final shipment = [
      for (final (key, value) in orderGoodsRows(offer))
        (
          key == 'order_goods_weight'
              ? CommonImages.Weigher
              : CommonImages.goods_Box,
          key.tr(),
          value,
        ),
      if (_known(offer.instructions))
        (CommonImages.Document, 'Instructions', offer.instructions),
    ];
    final stops = offer.deliveryStops;
    // Contacts are only shown while the job is live.
    final receiver = [
      (CommonImages.User, 'Receiver name', offer.receiverName),
      if (order.isActive)
        (CommonImages.Phone, 'Receiver phone', offer.receiverPhone),
    ].where((row) => _known(row.$3)).toList();
    const gap = SizedBox(height: 12);

    return Scaffold(
      backgroundColor: colorbackground,
      bottomNavigationBar: !order.isActive
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  DesignMetrics.pageGutter,
                  8,
                  DesignMetrics.pageGutter,
                  16,
                ),
                child: TripPrimaryButton(
                  label: 'Continue trip',
                  showArrow: true,
                  onPressed: () => resumeOrderTrip(context, order),
                ),
              ),
            ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            DesignMetrics.pageGutter,
            4,
            DesignMetrics.pageGutter,
            24,
          ),
          children: [
            TripPageHeader(
              title: 'Order Details',
              subtitle: order.bookingReference,
            ),
            gap,
            PaymentTripCard(
              offer: offer,
              reference: order.bookingReference,
              status: order.statusLabel,
              statusColor: statusColor,
            ),
            if (_loading) ...[gap, const LinearProgressIndicator(minHeight: 2)],
            if (_failed) ...[
              gap,
              TextButton(
                onPressed: _load,
                child: const AppLocalizedText(
                  'Some details could not be loaded. Retry',
                ),
              ),
            ],
            if (trip.isNotEmpty) ...[
              gap,
              _section('Trip details', [
                for (final (image, label, value) in trip)
                  _row(image, label, value),
              ]),
            ],
            if (vehicleRows.isNotEmpty) ...[
              gap,
              _section('Vehicle details', [
                for (final (image, label, value) in vehicleRows)
                  _row(image, label, value),
              ]),
            ],
            if (shipment.isNotEmpty) ...[
              gap,
              _section(
                'Shipment details',
                key: const ValueKey('order-shipment-details'),
                [
                  for (final (image, label, value) in shipment)
                    _row(image, label, value),
                ],
              ),
            ],
            for (final (index, stop) in stops.indexed) ...[
              gap,
              _section('trip_stop_label'.tr(args: ['${index + 1}']), [
                for (final (image, label, value) in [
                  (CommonImages.Box, 'trip_stop_address'.tr(), stop.address),
                  (CommonImages.User, 'Receiver name', stop.receiverName),
                  // Contacts are only shown while the job is live.
                  if (order.isActive)
                    (CommonImages.Phone, 'Receiver phone', stop.receiverPhone),
                  (CommonImages.Box, 'trip_stop_floor'.tr(), stop.floor),
                  (CommonImages.Document, 'Instructions', stop.instructions),
                ])
                  if (_known(value)) _row(image, label, value),
              ]),
            ],
            if (receiver.isNotEmpty) ...[
              gap,
              _section('Receiver details', [
                for (final (image, label, value) in receiver)
                  _row(image, label, value),
              ]),
            ],
            if (offer.mediaUrls.isNotEmpty) ...[
              gap,
              TripMediaGallery(urls: offer.mediaUrls),
            ],
            if (hasBreakdown) ...[
              gap,
              PaymentFareCard(
                key: const ValueKey('order-fare-card'),
                offer: offer,
              ),
            ] else if (fare != null) ...[
              gap,
              _section('Fare details', key: const ValueKey('order-fare-card'), [
                _row(
                  CommonImages.rupees,
                  'Trip fare',
                  fare,
                  tint: false,
                  highlight: true,
                ),
              ]),
            ],
            if (order.statusKey == 'completed')
              FutureBuilder<bool>(
                future: AppPreferences.isPaymentReceived(order.tripId),
                builder: (context, received) =>
                    _paymentStatus(offer, received: received.data == true),
              ),
          ],
        ),
      ),
    );
  }

  /// The customer's payment, when it is known: received on this phone or
  /// settled / pending on the server. Nothing is shown otherwise.
  Widget _paymentStatus(TripOfferData offer, {required bool received}) {
    final paid = received || offer.isPaymentSettled;
    if (!paid && !offer.isPaymentPending) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: _section(
        'Customer payment',
        key: const ValueKey('order-payment-status'),
        [
          Row(
            children: [
              AppIcon(
                paid ? CommonImages.Verified_Check : CommonImages.Clock_Circle,
                size: 18,
                color: paid ? themed(0xFF18AE00) : themed(0xFFB77900),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppLocalizedText(
                  paid ? 'Payment received' : 'Payment pending',
                  style: _bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static TextStyle get _regular => TextStyle(
    fontFamily: Fonts.satoshiRegular,
    fontSize: Fonts.sizeRegular,
    height: 1.3,
    color: colorRegularSubText,
  );

  static TextStyle get _bold => TextStyle(
    fontFamily: Fonts.satoshiBold,
    fontSize: Fonts.sizeRegular,
    height: 1.3,
    fontWeight: FontWeight.w700,
    color: colorregulartext,
  );

  /// A white card with a title and its rows, divided as on the other cards.
  Widget _section(String title, List<Widget> rows, {Key? key}) => Container(
    key: key,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppLocalizedText(
          title,
          style: _bold.copyWith(fontSize: Fonts.sizeBold),
        ),
        for (final row in rows) ...[
          Divider(height: 20, color: themed(0xFFECECEC)),
          row,
        ],
      ],
    ),
  );

  /// Image and label on the left, the value on the right.
  Widget _row(
    String image,
    String label,
    String value, {
    bool tint = true,
    bool highlight = false,
  }) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // A filled image (the rupee disc) keeps its own colours.
      if (tint)
        AppIcon(image, size: 18, color: colorsecondary)
      else
        Image.asset(image, width: 18, height: 18),
      const SizedBox(width: 10),
      Flexible(child: AppLocalizedText(label, style: _regular)),
      const SizedBox(width: 16),
      Expanded(
        child: AppLocalizedText(
          value,
          translate: false,
          textAlign: TextAlign.end,
          style: highlight
              ? _bold.copyWith(fontSize: Fonts.sizeBold, color: colorsecondary)
              : _bold,
        ),
      ),
    ],
  );

  static bool _known(String value) =>
      value.trim().isNotEmpty && value.trim() != '—';
}
