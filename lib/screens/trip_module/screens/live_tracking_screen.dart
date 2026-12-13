import 'package:easy_localization/easy_localization.dart';
import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../models/trip_offer_data.dart';
import '../provider/trip_provider.dart';
import '../widgets/arrival_gate.dart';
import '../widgets/trip_components.dart';
import '../widgets/stop_step_view.dart';
import '../widgets/trip_swipe_button.dart';
import '../widgets/customer_notified_toast.dart';
import '../widgets/customer_dialer.dart';
import '../widgets/open_address_in_maps.dart';
import '../widgets/stop_timeline_card.dart';
import '../widgets/upcoming_order_panel.dart';
import '../../driver/provider/driver_home_provider.dart';
import '../../driver/provider/driver_socket_provider.dart';
import 'receiver_verification_screen.dart';
import 'trip_chat_screen.dart';
import 'trip_map_screen.dart';
import 'unload_checklist_screen.dart';

class LiveTrackingScreen extends StatefulWidget {
  const LiveTrackingScreen({
    super.key,
    required this.tripId,
    required this.offerData,
  });
  final String tripId;
  final Map<String, dynamic> offerData;

  @override
  State<LiveTrackingScreen> createState() => _LiveTrackingScreenState();
}

class _LiveTrackingScreenState extends State<LiveTrackingScreen> {
  /// True while a fresh GPS fix is sent before confirming arrival.
  bool _sendingLocation = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<TripProvider>().clearFlowData();
      context.read<TripProvider>().refreshActiveTrip(widget.tripId);
      context.read<TripProvider>().loadTripStops(widget.tripId);
    });
  }

  /// Grey until the driver is within 150 m of the drop.
  Widget _arrivalSwipe(
    Map<String, dynamic> tripData,
    TripOfferData offer,
    TripStop? nextStop,
  ) => ArrivalGate(
    target: offer.dropPoint,
    stop: ArrivalStop.drop,
    builder: (context, arrived) => TripSwipeButton(
      label: 'Arrived At Drop Location?',
      loading: _sendingLocation || context.watch<TripProvider>().isLoading,
      onPressed:
          !arrived ||
              nextStop != null ||
              _sendingLocation ||
              context.watch<TripProvider>().isLoading
          ? null
          : () async {
              final provider = context.read<TripProvider>();
              // The server only accepts "reached" with a recent GPS
              // fix, so send one first instead of waiting for the
              // next tracking update.
              final driver = context.read<DriverHomeProvider>();
              setState(() => _sendingLocation = true);
              final located = await driver.sendFreshLocation(
                tripId: widget.tripId,
              );
              if (!context.mounted) return;
              setState(() => _sendingLocation = false);
              if (!located) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: AppLocalizedText(
                      driver.errorMessage ??
                          'Unable to get your current location. Please try again.',
                    ),
                  ),
                );
                return;
              }
              final reached = await provider.advanceStatus(
                tripId: widget.tripId,
                status: 'reached',
              );
              if (!context.mounted) return;
              if (!reached) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: AppLocalizedText(
                      provider.errorMessage ??
                          'Unable to mark the trip as reached. Please try again.',
                    ),
                  ),
                );
                return;
              }
              // DA-23: "Driver at your drop location".
              CustomerNotifiedToast.show(context, CustomerPush.arrivedAtDrop);
              // DA-21: Unload Checklist first when Loading Help
              // was booked, then the receiver.
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => TripOfferData(tripData).hasLoadingHelp
                      ? UnloadChecklistScreen(
                          tripId: widget.tripId,
                          offerData: tripData,
                        )
                      : ReceiverVerificationScreen(
                          tripId: widget.tripId,
                          offerData: tripData,
                        ),
                ),
              );
            },
    ),
  );

  /// The final drop of a multi-stop trip: laid out like its stops, the route
  /// timeline with the drop opened.
  Widget _multiStopDrop(
    Map<String, dynamic> tripData,
    TripOfferData offer,
    List<TripStop> stops,
  ) {
    final instructions = offer.instructions;
    return TripFlowLock(
      tripId: widget.tripId,
      loadId: TripOfferData(widget.offerData).loadId,
      child: Scaffold(
        backgroundColor: colorbackground,
        bottomNavigationBar: TripBottomBar(
          children: [_arrivalSwipe(tripData, offer, null)],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(25, 4, 25, 24),
            children: [
              TripPageHeader(
                title: 'Live Tracking',
                subtitle: 'Shipment in Progress',
                showBack: false,
                onMenu: () => showUpcomingOrder(context),
              ),
              const SizedBox(height: 8),
              if (offer.dropPoint == null)
                TripSecondaryButton(
                  label: 'View live location on map',
                  onPressed: () =>
                      openAddressInMaps(context, offer.dropAddress),
                )
              else
                TripMapPanel(
                  navigateToPickup: true,
                  etaBadges: true,
                  aspectRatio: 352 / 477,
                  distance: offer.distance,
                  source: offer.dropPoint,
                ),
              const SizedBox(height: 16),
              StopTimelineCard(
                offer: offer,
                stops: stops,
                current: null,
                onCall: () => dialCustomer(
                  context,
                  tripId: widget.tripId,
                  offerData: tripData,
                  phoneNumber: offer.receiverPhone,
                ),
                onChat: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => TripChatScreen(
                      tripId: widget.tripId,
                      orderId: offer.orderId,
                    ),
                  ),
                ),
              ),
              if (instructions.isNotEmpty) ...[
                const SizedBox(height: 16),
                TripInstructionCard(
                  key: ValueKey('trip-drop-instructions-$instructions'),
                  text: instructions,
                  maxLines: null,
                ),
              ],
              if (offer.addressChangeRequest.isNotEmpty) ...[
                const SizedBox(height: 16),
                TripAddressChangeCard(offer: offer),
              ],
              const SizedBox(height: 16),
              TripSupportActions(
                tripId: widget.tripId,
                tripData: tripData,
                showProof: true,
                proofTitle: 'ePOD (on delivery)',
                onShareTap: () => TripSupportActions.shareTracking(
                  context,
                  tripId: widget.tripId,
                  orderId: offer.orderId,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final socket = context.watch<DriverSocketProvider>();
    final tripData = socket.dataForTrip(
      widget.tripId,
      context.watch<TripProvider>().dataForTrip(
        widget.tripId,
        widget.offerData,
      ),
    );
    final offer = TripOfferData(tripData);
    final currentStep = socket.stepForTrip(widget.tripId) ?? 2;
    // Multi-stop: each stop is delivered, in order, before the final drop.
    final stops = context.watch<TripProvider>().stopsFor(widget.tripId, offer);
    // A stop without an id still blocks the drop: it can't be skipped.
    final nextStop = stops.where((stop) => !stop.isDone).firstOrNull;
    // After a refresh nothing is known about the stops until the server
    // answers; the drop must not open (and skip them) before that.
    final trips = context.watch<TripProvider>();
    if (!trips.stopsLoaded(widget.tripId)) {
      return Scaffold(
        backgroundColor: colorbackground,
        body: SafeArea(
          child: Center(
            child: trips.stopsLoadFailed(widget.tripId)
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppLocalizedText('trip_stop_refresh'.tr()),
                      const SizedBox(height: 12),
                      TripPrimaryButton(
                        label: 'Try Again',
                        onPressed: () => context
                            .read<TripProvider>()
                            .loadTripStops(widget.tripId),
                      ),
                    ],
                  )
                : const CircularProgressIndicator(),
          ),
        ),
      );
    }
    // A stop still to do: the screen of its kind (pickup or drop). The final
    // drop below only comes once every stop is done.
    if (nextStop != null && nextStop.id.isNotEmpty) {
      return StopStepView(
        key: ValueKey('stop-step-${nextStop.id}'),
        tripId: widget.tripId,
        tripData: tripData,
        stops: stops,
        stop: nextStop,
      );
    }
    if (stops.isNotEmpty && nextStop == null) {
      return _multiStopDrop(tripData, offer, stops);
    }
    return TripFlowLock(
      tripId: widget.tripId,
      loadId: TripOfferData(widget.offerData).loadId,
      child: Scaffold(
        backgroundColor: colorbackground,
        bottomNavigationBar: TripBottomBar(
          children: [
            _arrivalSwipe(tripData, offer, nextStop),
            if (nextStop != null)
              Padding(
                key: const ValueKey('trip-stops-first'),
                padding: const EdgeInsets.only(top: 8),
                child: AppLocalizedText(
                  'trip_stops_first'.tr(),
                  translate: false,
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(25, 4, 25, 18),
            children: [
              TripPageHeader(
                title: 'Live Tracking',
                subtitle: 'Shipment in Progress',
                showBack: false,
                onMenu: () => showUpcomingOrder(context),
              ),
              const SizedBox(height: 8),
              // In transit: pickup → drop by road, driver shown live.
              TripMapPanel(
                showDriver: true,
                distance: offer.distance,
                eta: offer.pickupTimeLabel,
                source: offer.pickupPoint,
                destination: nextStop?.point ?? offer.dropPoint,
                routePoints: nextStop?.point == null
                    ? offer.routePoints
                    : const [],
              ),
              const SizedBox(height: 8),
              TripSecondaryButton(
                label: 'View live location on map',
                onPressed: () => TripMapScreen.open(
                  context,
                  title: 'Live Location',
                  distance: offer.distance,
                  eta: offer.pickupTimeLabel,
                  source: offer.pickupPoint,
                  destination: nextStop?.point ?? offer.dropPoint,
                  routePoints: nextStop?.point == null
                      ? offer.routePoints
                      : const [],
                ),
              ),
              const SizedBox(height: 12),
              ShipmentProgressCard(
                offer: offer,
                tripId: widget.tripId,
                currentStep: currentStep,
                showTimeAndStatus: false,
              ),
              const SizedBox(height: 12),
              TripReceiverDetails(offer: offer),
              if (offer.addressChangeRequest.isNotEmpty) ...[
                const SizedBox(height: 16),
                TripAddressChangeCard(offer: offer),
              ],
              const SizedBox(height: 16),
              TripSupportActions(
                tripId: widget.tripId,
                tripData: tripData,
                showProof: true,
                proofTitle: 'ePOD (on delivery)',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
