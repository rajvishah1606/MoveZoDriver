import 'dart:async';

import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/services/head_out.dart';
import '../models/scheduled_start.dart';
import '../models/trip_offer_data.dart';
import '../provider/trip_provider.dart';
import '../widgets/cancel_job_sheet.dart';
import '../widgets/customer_dialer.dart';
import '../widgets/trip_components.dart';
import 'pickup_direction_screen.dart';
import '../../../core/services/scheduled_job_reminders.dart';

/// An accepted scheduled job. Its trip can be started from 30 minutes before
/// the pickup, or from the head-out time if that is earlier.
class ScheduledTripReadyScreen extends StatefulWidget {
  const ScheduledTripReadyScreen({
    super.key,
    required this.tripId,
    required this.offerData,
  });

  final String tripId;
  final Map<String, dynamic> offerData;

  @override
  State<ScheduledTripReadyScreen> createState() =>
      _ScheduledTripReadyScreenState();
}

class _ScheduledTripReadyScreenState extends State<ScheduledTripReadyScreen> {
  /// Enables Start when the window opens while this screen is up.
  Timer? _ticker;
  bool _canStart = false;

  bool get _isOpen {
    final offer = TripOfferData(widget.offerData);
    return ScheduledStart.isOpen(
      offer.scheduledAt,
      headOut: HeadOut.timeOf(offer),
    );
  }

  @override
  void initState() {
    super.initState();
    HeadOut.changed.addListener(_refresh);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_isOpen != _canStart) _refresh();
    });
  }

  @override
  void dispose() {
    HeadOut.changed.removeListener(_refresh);
    _ticker?.cancel();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  /// "9:30 AM, Fri, 29 Nov".
  String _when(DateTime at) =>
      '${TripOfferData.clockLabel(at)}, ${DateFormat('EEE, d MMM').format(at)}';

  @override
  Widget build(BuildContext context) {
    final tripId = widget.tripId;
    final offerData = widget.offerData;
    final offer = TripOfferData(offerData);
    final opens = ScheduledStart.opensAt(
      offer.scheduledAt,
      headOut: HeadOut.timeOf(offer),
    );
    final canStart = _canStart = _isOpen;
    return Scaffold(
      backgroundColor: colorbackground,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(25, 4, 25, 20),
          children: [
            const TripPageHeader(
              title: 'Direction to Pick-up',
              subtitle: 'Shipment in Progress',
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
            // Schedule Flow03: one card: customer, route, call and chat,
            // pick-up time, trip distance and the booking timeline.
            PickupCustomerCard(
              offer: offer,
              tripId: tripId,
              currentStep: 0,
              statusLabel: 'Scheduled',
            ),
            const SizedBox(height: 12),
            TripInstructionCard(text: offer.instructions),
            if (offer.requiresLoader) ...[
              const SizedBox(height: 14),
              TripLoaderDetailsCard(offer: offer),
            ],
            const SizedBox(height: 12),
            TripReminderCard(
              scheduleLabel: offer.scheduledAtLabel,
              tripId: tripId,
              pickupAt: offer.scheduledAt,
            ),
            const SizedBox(height: 16),
            if (!canStart && opens != null) ...[
              AppLocalizedText(
                'scheduled_start_opens'.tr(args: [_when(opens)]),
                key: const ValueKey('scheduled-start-locked'),
                translate: false,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colorRegularSubText,
                  fontSize: Fonts.sizeRegular,
                ),
              ),
              const SizedBox(height: 8),
            ],
            TripPrimaryButton(
              key: const ValueKey('scheduled-start-button'),
              label: 'Start Trip & Get Direction',
              showArrow: true,
              onPressed: !canStart
                  ? null
                  : () {
                      // DA-20: no "head out now" warning once on the way.
                      ScheduledJobReminders.navigationStarted(tripId);
                      if (offer.isScheduled) {
                        // The customer is told the partner is on the way.
                        context.read<TripProvider?>()?.startForPickup(
                          tripId,
                          offer.scheduledAt,
                          headOut: HeadOut.timeOf(offer),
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
            TripSupportActions(
              tripId: tripId,
              tripData: offerData,
              onShareTap: () => TripSupportActions.shareTracking(
                context,
                tripId: tripId,
                orderId: offer.orderId,
              ),
            ),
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
