import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../trip_module/models/trip_offer_data.dart';
import '../../trip_module/provider/trip_provider.dart';
import '../../trip_module/screens/pickup_direction_screen.dart';
import '../driver_availability.dart';

/// The trip accepted while another was in progress, on Home. It starts by
/// itself after the current delivery and its payment; with nothing in
/// progress, the driver can start it here.
class NextTripCard extends StatelessWidget {
  const NextTripCard({super.key});

  Future<void> _start(BuildContext context) async {
    final navigator = Navigator.of(context);
    final next = await context.read<TripProvider>().startNextTrip();
    final id = next == null
        ? ''
        : (next['tripId'] ?? next['id'] ?? '').toString();
    if (next == null || id.isEmpty) return;
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => PickupDirectionScreen(tripId: id, offerData: next),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<TripProvider>().nextTrip;
    if (data == null) return const SizedBox.shrink();
    final offer = TripOfferData(data);
    final onTrip = DriverAvailability.hasLiveJob(context);
    final from = offer.pickupPlace;
    final to = offer.dropPlace;
    final route = [from, to].where((part) => part.isNotEmpty).join(' → ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Container(
        key: const ValueKey('home-next-trip'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colorSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colorsecondary.withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: AppLocalizedText(
                    'next_trip_title'.tr(),
                    translate: false,
                    style: TextStyle(
                      fontFamily: Fonts.satoshiBold,
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w700,
                      color: colorregulartext,
                    ),
                  ),
                ),
                if (offer.fare.isNotEmpty)
                  AppLocalizedText(
                    '₹${offer.fare}',
                    translate: false,
                    style: TextStyle(
                      fontFamily: Fonts.satoshiBold,
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w700,
                      color: colorsecondary,
                    ),
                  ),
              ],
            ),
            if (route.isNotEmpty) ...[
              const SizedBox(height: 6),
              AppLocalizedText(
                route,
                translate: false,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  color: colorregulartext,
                ),
              ),
            ],
            const SizedBox(height: 6),
            AppLocalizedText(
              (onTrip ? 'next_trip_waiting' : 'next_trip_ready').tr(),
              translate: false,
              style: TextStyle(
                fontSize: Fonts.sizeRegular - 1,
                color: colorRegularSubText,
              ),
            ),
            if (!onTrip) ...[
              const SizedBox(height: 12),
              MovezoPrimaryButton(
                key: const ValueKey('home-next-trip-start'),
                label: 'next_trip_start'.tr(),
                onPressed: () => _start(context),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
