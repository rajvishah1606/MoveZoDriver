import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/routes/app_pages.dart';
import '../../../core/services/shared_preferences.dart';
import '../../trip_module/screens/post_delivery_payment_screen.dart';
import '../models/order_tabs.dart';
import '../../trip_module/provider/trip_provider.dart';
import '../../trip_module/screens/live_tracking_screen.dart';
import '../../trip_module/screens/loading_checklist_screen.dart';
import '../../trip_module/screens/delivery_verification_screen.dart';
import '../../trip_module/screens/pickup_direction_screen.dart';
import '../../trip_module/screens/pickup_otp_screen.dart';
import '../../trip_module/screens/receiver_verification_screen.dart';
import '../../trip_module/models/scheduled_start.dart';
import '../../trip_module/models/trip_offer_data.dart';
import '../../trip_module/screens/scheduled_trip_ready_screen.dart';
import '../models/driver_order.dart';

/// The Payment screen of a delivered trip still waiting for "Received".
Future<Widget?> pendingPaymentScreen() async {
  final pending = await AppPreferences.getPendingPayment();
  if (pending == null) return null;
  return PostDeliveryPaymentScreen(
    tripId: pending.tripId,
    offerData: pending.offerData,
    proofPath: pending.proofPath,
    locked: true,
  );
}

/// The screen an interrupted job continues on when the app opens: a payment
/// still to be received, else the live trip. Null when there is neither.
Future<Widget?> screenToResume(TripProvider trips) async {
  final payment = await pendingPaymentScreen();
  if (payment != null) return payment;
  await trips.loadLiveTrip();
  final live = OrderGroups.from(
    trips,
  ).active.where((order) => order.tripId.isNotEmpty).firstOrNull;
  return live == null ? null : tripScreenFor(trips, live);
}

Future<void> resumeOrderTrip(BuildContext context, DriverOrder order) async {
  if (!order.isActive || order.tripId.isEmpty) return;
  final trips = context.read<TripProvider>();
  final screen = await tripScreenFor(trips, order);
  if (!context.mounted) return;

  if (screen == null) {
    await trips.loadOrders();
    return;
  }

  await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  if (context.mounted) await context.read<TripProvider>().loadOrders();
}

/// The delivered trip is closed: a queued order becomes the current one, on
/// its Direction to Pick-up with Home below. False when there is none.
Future<bool> openNextTrip(BuildContext context) async {
  final next = await context.read<TripProvider?>()?.startNextTrip();
  final tripId = (next?['tripId'] ?? next?['id'] ?? '').toString();
  if (next == null || tripId.isEmpty || !context.mounted) return false;
  Navigator.of(context)
    ..pushNamedAndRemoveUntil(Routes.driverHome, (_) => false)
    ..push(
      MaterialPageRoute<void>(
        builder: (_) => PickupDirectionScreen(tripId: tripId, offerData: next),
      ),
    );
  return true;
}

/// The trip screen for [order]'s stage; null once it is delivered.
Future<Widget?> tripScreenFor(TripProvider trips, DriverOrder order) async {
  if (!order.isActive || order.tripId.isEmpty) return null;
  final status = order.rawStatus;
  final offerData = order.data;
  final tripId = order.tripId;
  // A scheduled job not yet started opens only from 30 minutes before its
  // pickup: until then it shows its details, not directions.
  if (ScheduledStart.isWaiting(offerData) &&
      !ScheduledStart.isOpen(TripOfferData(offerData).scheduledAt)) {
    return ScheduledTripReadyScreen(tripId: tripId, offerData: offerData);
  }
  final pickupOtp = DriverOrder.mapValue(offerData['pickupOtp']);
  final pickupOtpVerified =
      offerData['pickupOtpVerified'] == true || pickupOtp['verified'] == true;

  var backendStage = TripResumeStage.pickupDirection;
  if (status == 'at_pickup' ||
      status == 'arrived' ||
      status == 'pickup_arrived') {
    backendStage = pickupOtpVerified
        ? TripResumeStage.loadingChecklist
        : TripResumeStage.pickupOtp;
  } else if (status == 'picked_up' ||
      status.contains('loading') ||
      status.contains('otp_verified') ||
      status.contains('checklist')) {
    backendStage = TripResumeStage.loadingChecklist;
  } else if (status == 'in_transit' ||
      status == 'at_stop' ||
      status == 'started' ||
      status == 'on_trip') {
    backendStage = TripResumeStage.liveTracking;
  } else if (status == 'reached' ||
      status == 'reached_destination' ||
      status == 'at_drop' ||
      status == 'arrived_at_drop') {
    backendStage = TripResumeStage.receiverVerification;
  } else if (status.contains('deliver') || status.contains('complete')) {
    backendStage = TripResumeStage.completed;
  }

  final savedStage = await trips.savedResumeStage(tripId);
  // Local progress cannot prove that the server accepted arrival at drop.
  // Older builds saved later screens without submitting `reached`.
  final stillInTransit =
      status == 'in_transit' ||
      status == 'at_stop' ||
      status == 'started' ||
      status == 'on_trip';
  // A scheduled job still waiting to start has no progress to resume: an old
  // saved stage must not open Live Tracking for it.
  final waiting = ScheduledStart.isWaiting(offerData);
  final stage =
      !stillInTransit &&
          !waiting &&
          savedStage != null &&
          savedStage.index > backendStage.index
      ? savedStage
      : backendStage;

  return switch (stage) {
    TripResumeStage.pickupDirection => PickupDirectionScreen(
      tripId: tripId,
      offerData: offerData,
    ),
    TripResumeStage.pickupOtp => PickupOtpScreen(
      tripId: tripId,
      offerData: offerData,
    ),
    TripResumeStage.loadingChecklist => LoadingChecklistScreen(
      tripId: tripId,
      offerData: offerData,
    ),
    TripResumeStage.liveTracking => LiveTrackingScreen(
      tripId: tripId,
      offerData: offerData,
    ),
    TripResumeStage.receiverVerification => ReceiverVerificationScreen(
      tripId: tripId,
      offerData: offerData,
    ),
    TripResumeStage.deliveryVerification => DeliveryVerificationScreen(
      tripId: tripId,
      offerData: offerData,
    ),
    TripResumeStage.completed => null,
  };
}
