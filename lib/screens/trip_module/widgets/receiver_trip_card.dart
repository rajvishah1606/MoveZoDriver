import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../provider/trip_provider.dart';
import 'package:movezodriver/core/constants/color_constant.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:movezodriver/core/constants/common_images.dart';
import '../models/trip_offer_data.dart';
import '../screens/trip_chat_screen.dart';
import 'customer_dialer.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';

class ReceiverTripCard extends StatelessWidget {
  const ReceiverTripCard({
    super.key,
    required this.offer,
    this.tripId,
    this.currentStep = 3,
    this.showInstructions = true,
    this.statusLabel,
  });
  final TripOfferData offer;
  final String? tripId;
  final int currentStep;
  final bool showInstructions;
  final String? statusLabel;

  /// The server's arrival time, else the time this phone marked arrival.
  String _arrival(BuildContext context) {
    final given = offer.arrivalTimeLabel;
    if (given.isNotEmpty && given != '—') return given;
    final id = tripId;
    final at = id == null
        ? null
        : context.watch<TripProvider?>()?.dropArrivedAt(id);
    if (at == null) return given.isEmpty ? '—' : given;
    return TripOfferData.istClock(at);
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: SizedBox(
                width: 38,
                height: 38,
                child: offer.customerImage.isEmpty
                    ? AppIcon(CommonImages.User, color: themed(0xFF1648FF))
                    : Image.network(
                        offer.customerImage,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            const AppIcon(CommonImages.User),
                      ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppLocalizedText(
                    offer.customerName,
                    translate: false,
                    style: TextStyle(
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w700,
                      color: colorregulartext,
                    ),
                  ),
                  AppLocalizedText(
                    offer.vehicleType,
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular,
                      color: colorRegularSubText,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                AppLocalizedText(
                  offer.orderId,
                  translate: false,
                  style: TextStyle(
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: themed(0xFFDFF4D8),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: AppLocalizedText(
                    statusLabel ??
                        [
                          'Booked',
                          'Assigned',
                          'In Transit',
                          'Arrived',
                          'Delivered',
                        ][currentStep.clamp(0, 4)],
                    style: TextStyle(
                      color: themed(0xFF2BB500),
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        Divider(height: 22, color: themed(0xFFF0F0F0)),
        AppLocalizedText(
          'Delivering To',
          style: TextStyle(
            fontSize: Fonts.sizeRegular,
            color: colorRegularSubText,
            fontWeight: FontWeight.w500,
          ),
        ),
        AppLocalizedText(
          offer.dropAddress,
          translate: false,
          style: TextStyle(
            fontSize: Fonts.sizeBold,
            fontWeight: FontWeight.w700,
            color: colorregulartext,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _metric('Arrive Time', _arrival(context)),
            _metric('Trip Distance', offer.tripDistance, end: true),
          ],
        ),
        const SizedBox(height: 12),
        _surface(
          Row(
            children: [
              Image.asset(
                CommonImages.Phone,
                width: 20,
                height: 20,
                color: colorBlack,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppLocalizedText(
                      'Phone',
                      style: TextStyle(
                        fontSize: Fonts.sizeRegular,
                        color: colorRegularSubText,
                      ),
                    ),
                    AppLocalizedText(
                      offer.receiverPhone.isEmpty ? '—' : offer.receiverPhone,
                      translate: false,
                      style: TextStyle(
                        fontSize: Fonts.sizeBold,
                        fontWeight: FontWeight.w500,
                        color: colorregulartext,
                      ),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                key: const ValueKey('call-receiver'),
                onTap: tripId == null
                    ? null
                    : () => dialCustomer(
                        context,
                        tripId: tripId!,
                        offerData: offer.raw,
                        phoneNumber: offer.receiverPhone,
                      ),
                child: _icon(CommonImages.Phone, themed(0xFF1648FF)),
              ),
              const SizedBox(width: 5),
              GestureDetector(
                onTap: tripId == null
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => TripChatScreen(
                            tripId: tripId!,
                            orderId: offer.orderId,
                          ),
                        ),
                      ),
                child: _icon(CommonImages.Chat_Dots, themed(0xFF191919)),
              ),
            ],
          ),
        ),
        if (showInstructions) ...[
          const SizedBox(height: 10),
          _surface(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppIcon(CommonImages.crew, size: 20, color: colorregulartext),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppLocalizedText(
                        'Instructions for the crew',
                        style: TextStyle(
                          fontSize: Fonts.sizeRegular,
                          color: colorRegularSubText,
                        ),
                      ),
                      AppLocalizedText(
                        offer.instructions.isEmpty ? '—' : offer.instructions,
                        style: TextStyle(
                          fontSize: Fonts.sizeRegular,
                          color: colorRegularSubText,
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
    ),
  );

  Widget _surface(Widget child) => Container(
    padding: const EdgeInsets.all(9),
    decoration: BoxDecoration(
      color: themed(0xFFF8F8FA),
      borderRadius: BorderRadius.circular(10),
    ),
    child: child,
  );
  Widget _icon(String icon, Color color) => Container(
    width: 34,
    height: 34,
    padding: EdgeInsets.all(5),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(9),
    ),
    child: Image.asset(icon, color: Colors.white, height: 21, width: 21),
  );
  Widget _metric(String label, String value, {bool end = false}) => Column(
    crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
    children: [
      AppLocalizedText(
        label,
        style: TextStyle(
          fontSize: Fonts.sizeRegular,
          color: colorRegularSubText,
        ),
      ),
      AppLocalizedText(
        value,
        style: TextStyle(
          fontSize: Fonts.sizeBold,
          color: themed(0xFF1648FF),
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}
