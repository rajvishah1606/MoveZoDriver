import 'trip_map_screen.dart';
import '../../flex15/flex15_provider.dart';
import '../../flex15/flex15_screen.dart';
import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../models/trip_offer_data.dart';
import '../provider/trip_provider.dart';
import '../widgets/arrival_gate.dart';
import '../widgets/cancel_job_sheet.dart';
import '../widgets/customer_notified_toast.dart';
import '../widgets/cant_reach_customer_sheet.dart';
import '../widgets/trip_components.dart';
import 'pickup_otp_screen.dart';
import '../../driver/provider/driver_socket_provider.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'approvals_gate_screen.dart';
import '../models/scheduled_start.dart';
import 'scheduled_trip_ready_screen.dart';
import '../../../core/constants/design_metrics.dart';

class PickupDirectionScreen extends StatelessWidget {
  const PickupDirectionScreen({
    super.key,
    required this.tripId,
    required this.offerData,
  });
  final String tripId;
  final Map<String, dynamic> offerData;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TripProvider>();
    final socket = context.watch<DriverSocketProvider>();
    final data = socket.dataForTrip(
      tripId,
      provider.dataForTrip(tripId, offerData),
    );
    final offer = TripOfferData(data);
    // Whatever opened this: a scheduled job not yet started has no
    // directions until 30 minutes before its pickup. It shows its details.
    if (ScheduledStart.isWaiting(data) &&
        !ScheduledStart.isOpen(offer.scheduledAt)) {
      return ScheduledTripReadyScreen(tripId: tripId, offerData: data);
    }
    final lifecycleStep =
        socket.stepForTrip(tripId) ??
        DriverSocketProvider.tripStep(
          offer.raw['tripStatus']?.toString() ??
              offer.raw['status']?.toString(),
        ) ??
        1;
    return TripFlowLock(
      tripId: tripId,
      loadId: TripOfferData(offerData).loadId,
      child: Scaffold(
        backgroundColor: colorbackground,
        bottomNavigationBar: TripBottomBar(
          children: [
            // DA-16: above the Arrived action.
            SizedBox(
              height: 44,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: themed(0xFF333333),
                  side: BorderSide(color: themed(0xFF1648FF)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      DesignMetrics.buttonRadius,
                    ),
                  ),
                  textStyle: const TextStyle(
                    fontFamily: Fonts.satoshiMedium,
                    fontFamilyFallback: Fonts.fallback,
                    fontSize: Fonts.sizeRegular,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                onPressed: () => CantReachCustomerSheet.show(
                  context,
                  tripId: tripId,
                  offerData: offerData,
                ),
                child: const AppLocalizedText("Can't Reach Customer"),
              ),
            ),
            const SizedBox(height: 10),
            // Grey until the driver is within 150 m of the pickup.
            ArrivalGate(
              target: offer.pickupPoint,
              stop: ArrivalStop.pickup,
              // A scheduled pickup opens shortly before its slot.
              notBefore: offer.scheduledAt?.subtract(ArrivalGate.scheduledLead),
              builder: (context, arrived) => TripPrimaryButton(
                label: 'I Have Arrived at Pickup',
                showArrow: true,
                loading: provider.isLoading,
                onPressed: !arrived
                    ? null
                    : () async {
                        final success = await context
                            .read<TripProvider>()
                            .markArrived(tripId);
                        if (!context.mounted) return;
                        if (success) {
                          // DA-23: "Driver has arrived" went to the customer.
                          CustomerNotifiedToast.show(
                            context,
                            CustomerPush.arrivedAtPickup,
                          );
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PickupOtpScreen(
                                tripId: tripId,
                                offerData: offerData,
                              ),
                            ),
                          );
                        } else {
                          _error(
                            context,
                            context.read<TripProvider>().errorMessage,
                          );
                        }
                      },
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(25, 4, 25, 24),
            children: [
              const TripPageHeader(
                showBack: false,
                title: 'Direction to Pick-up',
                subtitle: 'Shipment in Progress',
              ),
              const SizedBox(height: 8),
              TripMapPanel(
                navigateToPickup: true,
                distance: offer.distance,
                source: offer.pickupPoint,
                destination: offer.dropPoint,
                routePoints: offer.routePoints,
              ),
              const SizedBox(height: 8),
              TripSecondaryButton(
                label: 'View live location on map',
                onPressed: () => TripMapScreen.open(
                  context,
                  title: 'Live Location',
                  navigateToPickup: true,
                  distance: offer.distance,
                  source: offer.pickupPoint,
                  destination: offer.dropPoint,
                  routePoints: offer.routePoints,
                ),
              ),
              const SizedBox(height: 12),
              PickupCustomerCard(
                showTimeAndStatus: false,
                offer: offer,
                tripId: tripId,
                currentStep: lifecycleStep >= 4 ? 3 : lifecycleStep.clamp(0, 2),
              ),
              const SizedBox(height: 16),
              if (offer.isScheduled || offer.isOfficeShifting) ...[
                TripScheduleCard(label: offer.scheduledAtLabel),
                const SizedBox(height: 12),
              ],
              if (offer.isOfficeShifting && offer.crewMembers.isNotEmpty) ...[
                const SizedBox(height: 14),
                TripCrewCard(offer: offer),
              ],
              if (offer.isOfficeShifting) ...[
                const SizedBox(height: 14),
                TripGateAccessCard(offer: offer),
              ],
              if (offer.isOfficeShifting) ...[
                const SizedBox(height: 14),
                TripApprovalsTile(offerData: offerData),
              ],
              if (offer.isFlex15 && offer.loadId.isNotEmpty) ...[
                const SizedBox(height: 14),
                TextButton.icon(
                  key: const ValueKey('flex15-report'),
                  onPressed: () => showFlexReportSheet(
                    context,
                    flex: context.read<Flex15Provider>(),
                    loadId: offer.loadId,
                  ),
                  icon: const Icon(Icons.report_problem_outlined, size: 18),
                  label: const AppLocalizedText('Report a problem'),
                  style: TextButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        DesignMetrics.buttonRadius,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              TripInstructionCard(text: offer.instructions, editable: true),
              // Waiting time starts only after arrival (Pickup OTP screen).
              const SizedBox(height: 16),
              // SOS and DA-22 (cancel before pickup, penalty shown first)
              // share one row.
              TripSupportActions(
                tripId: tripId,
                tripData: data,
                onCancelTap: () =>
                    CancelJobSheet.show(context, tripId: tripId, offer: offer),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _error(BuildContext context, String? message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: AppLocalizedText(message ?? 'Unable to update trip'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.red.shade700,
      ),
    );
  }
}
