import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../models/trip_offer_data.dart';
import '../provider/trip_provider.dart';
import '../widgets/head_out_line.dart';
import '../widgets/cancel_job_sheet.dart';
import '../widgets/customer_dialer.dart';
import '../widgets/trip_components.dart';
import 'pickup_direction_screen.dart';
import '../../../core/services/scheduled_job_reminders.dart';

class ScheduledTripReadyScreen extends StatelessWidget {
  const ScheduledTripReadyScreen({
    super.key,
    required this.tripId,
    required this.offerData,
  });

  final String tripId;
  final Map<String, dynamic> offerData;

  @override
  Widget build(BuildContext context) {
    final offer = TripOfferData(offerData);
    return Scaffold(
      backgroundColor: colorbackground,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(25, 4, 25, 20),
          children: [
            const TripPageHeader(
              title: 'Direction to Pick-up',
              subtitle: 'Scheduled shipment',
            ),
            const SizedBox(height: 8),
            TripMapPanel(
              distance: offer.distance,
              eta: offer.pickupTimeLabel,
              source: offer.pickupPoint,
              destination: offer.dropPoint,
              routePoints: offer.routePoints,
            ),
            const SizedBox(height: 12),
            TripCustomerCard(offer: offer, tripId: tripId, currentStep: 1),
            const SizedBox(height: 12),
            TripRouteCard(offer: offer),
            if (offer.requiresLoader) ...[
              const SizedBox(height: 14),
              TripLoaderDetailsCard(offer: offer),
            ],
            const SizedBox(height: 14),
            HeadOutLine(offer: offer, color: colorregulartext),
            const SizedBox(height: 8),
            TripReminderCard(
              scheduleLabel: offer.scheduledAtLabel,
              tripId: tripId,
              pickupAt: offer.scheduledAt,
            ),
            const SizedBox(height: 18),
            TripPrimaryButton(
              label: 'Start Trip & Get Direction  →',
              onPressed: () {
                // DA-20: no "head out now" warning once on the way.
                ScheduledJobReminders.navigationStarted(tripId);
                if (offer.isScheduled) {
                  // The customer is told the partner is on the way.
                  context.read<TripProvider?>()?.startForPickup(
                    tripId,
                    offer.scheduledAt,
                  );
                }
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PickupDirectionScreen(
                      tripId: tripId,
                      offerData: offerData,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 9),
            OutlinedButton(
              // Phone call to the customer's mobile number via the dialer.
              onPressed: () =>
                  dialCustomer(context, tripId: tripId, offerData: offerData),
              child: const AppLocalizedText('Can’t Reach Customer'),
            ),
            const SizedBox(height: 12),
            TripSupportActions(tripId: tripId, tripData: offerData),
            const SizedBox(height: 8),
            // DA-22: cancel before pickup, penalty shown first.
            Center(
              child: TextButton.icon(
                key: const ValueKey('cancel-job-button'),
                onPressed: () =>
                    CancelJobSheet.show(context, tripId: tripId, offer: offer),
                icon: Icon(Icons.cancel_outlined, color: themed(0xFFC62828)),
                label: AppLocalizedText(
                  'cancel_job_button'.tr(),
                  style: TextStyle(color: themed(0xFFC62828)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
