import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:movezodriver/core/constants/color_constant.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:movezodriver/core/widgets/app_localized_text.dart';

import '../../trip_module/models/trip_offer_data.dart';
import '../models/driver_order.dart';
import 'order_activity_card.dart';
import 'order_route_addresses.dart';

/// A finished or cancelled job on My Orders (Figma): the customer, vehicle
/// and booking id; then the route and when the job ended, beside the amount
/// and how long the move took.
class PastOrderCard extends StatelessWidget {
  const PastOrderCard({super.key, required this.order, required this.onTap});

  final DriverOrder order;
  final VoidCallback onTap;

  bool get _cancelled => order.statusKey == 'cancelled';

  /// "Two Wheeler • Up to 20 kg", leaving out whatever the job doesn't say.
  static String vehicleLine(TripOfferData offer) {
    final type = offer.vehicleType;
    final capacity = offer.vehicleCapacityKg;
    final upTo = capacity == null || capacity <= 0
        ? ''
        : 'Up to ${NumberFormat('0.##').format(capacity)} kg';
    return [if (type != '—') type, if (upTo.isNotEmpty) upTo].join(' • ');
  }

  /// "Today • 03:45 PM", or "26 Nov • 03:45 PM" for an earlier day (with
  /// the year when it is not this one); null when the job has no end time.
  static String? endedLine(DriverOrder order, {DateTime? now}) {
    final offer = TripOfferData(order.data);
    final at = order.statusKey == 'cancelled'
        ? offer.timestamp('cancelledAt')
        : offer.completedAt ?? offer.timestamp('deliveredAt');
    if (at == null) return null;
    final today = now ?? DateTime.now();
    final day = DateUtils.isSameDay(at, today)
        ? 'orders_today'.tr()
        : DateFormat(at.year == today.year ? 'd MMM' : 'd MMM yyyy').format(at);
    return '$day • ${DateFormat('hh:mm a').format(at)}';
  }

  /// From the start of the trip to its completion, e.g. "50 min"; null for
  /// a cancelled job or when either time is missing.
  static String? moveDuration(DriverOrder order) {
    if (order.statusKey != 'completed') return null;
    final offer = TripOfferData(order.data);
    final start = offer.startedAt;
    final end = offer.completedAt;
    if (start == null || end == null || !end.isAfter(start)) return null;
    final minutes = (end.difference(start).inSeconds / 60).round();
    return TripOfferData.minutesLabel(minutes < 1 ? 1 : minutes);
  }

  /// "₹ 13,420" (Indian digit grouping).
  static String amountLabel(String amount) {
    final value = num.tryParse(amount.replaceFirst('₹', ''));
    if (value == null) return amount;
    final pattern = value % 1 == 0 ? '#,##,##0' : '#,##,##0.00';
    return '₹ ${NumberFormat(pattern, 'en_IN').format(value)}';
  }

  @override
  Widget build(BuildContext context) {
    final offer = TripOfferData(order.data);
    final ended = endedLine(order);
    final duration = moveDuration(order);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        // The same 10px padding, header and divider as the active card.
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            OrderCardHeader(
              name: offer.customerName,
              imageUrl: offer.customerImage,
              vehicle: vehicleLine(offer),
              orderId: order.bookingReference,
              status: _cancelled ? 'Cancelled' : 'Finished',
              cancelled: _cancelled,
            ),
            const OrderCardDivider(),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      OrderRouteAddresses(
                        pickup: offer.pickupAddress,
                        drop: offer.dropAddress,
                        stops: offer.stopAddresses,
                        fontWeight: FontWeight.w700,
                        maxLines: 1,
                      ),
                      if (ended != null) ...[
                        const SizedBox(height: 4),
                        AppLocalizedText(
                          ended,
                          translate: false,
                          style: _subStyle,
                        ),
                      ],
                    ],
                  ),
                ),
                // A cancelled job earned nothing to show.
                if (!_cancelled) ...[
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      AppLocalizedText(
                        amountLabel(order.amount),
                        translate: false,
                        style: TextStyle(
                          fontSize: Fonts.sizeBold,
                          fontWeight: FontWeight.w700,
                          color: colorregulartext,
                        ),
                      ),
                      if (duration != null) ...[
                        const SizedBox(height: 3),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppLocalizedText(
                              '${'orders_move_duration'.tr()} ',
                              translate: false,
                              style: _subStyle,
                            ),
                            AppLocalizedText(
                              duration,
                              style: _subStyle.copyWith(
                                fontWeight: FontWeight.w700,
                                color: colorregulartext,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  static TextStyle get _subStyle =>
      TextStyle(fontSize: Fonts.sizeCaption, color: colorRegularSubText);
}
