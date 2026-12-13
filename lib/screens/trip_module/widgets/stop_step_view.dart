import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/in_app_camera.dart';
import '../../driver/provider/driver_home_provider.dart';
import '../models/trip_offer_data.dart';
import '../provider/trip_provider.dart';
import '../screens/trip_map_screen.dart';
import 'arrival_gate.dart';
import 'cant_reach_customer_sheet.dart';
import 'trip_components.dart';
import 'trip_swipe_button.dart';
import '../../../core/constants/design_metrics.dart';

/// Whether a stop is worked like a pickup (the pickup screens) or a drop
/// (the drop screens), by the server's `action`. A load_unload stop is worked
/// as a pickup.
bool stopIsPickup(TripStop stop) =>
    const {'load', 'pickup', 'load_unload'}.contains(stop.action);

/// One intermediate stop of a multi-stop trip, shown as the screen of its
/// kind: a pickup stop looks like Direction to Pick-up, a drop stop like Live
/// Tracking. The driver arrives, then completes it, with a photo if they want
/// one; the next stop then takes its place. Stops have no OTP.
class StopStepView extends StatefulWidget {
  const StopStepView({
    super.key,
    required this.tripId,
    required this.tripData,
    required this.stops,
    required this.stop,
    this.takePhoto,
    this.positions,
  });

  final String tripId;
  final Map<String, dynamic> tripData;
  final List<TripStop> stops;
  final TripStop stop;

  /// The stop's photo; the in-app camera by default (tests pass their own).
  final Future<XFile?> Function(BuildContext context)? takePhoto;

  /// The driver's positions; the phone's GPS by default.
  final Stream<Position> Function()? positions;

  @override
  State<StopStepView> createState() => _StopStepViewState();
}

class _StopStepViewState extends State<StopStepView> {
  bool _busy = false;

  int get _number => widget.stops.indexWhere((s) => s.id == widget.stop.id) + 1;

  void _message(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: AppLocalizedText(message),
      ),
    );

  Future<bool> _run(Future<bool> Function(TripProvider trips) action) async {
    if (_busy) return false;
    setState(() => _busy = true);
    final trips = context.read<TripProvider>();
    final ok = await action(trips);
    if (!mounted) return ok;
    setState(() => _busy = false);
    if (!ok) _message(trips.errorMessage ?? 'trip_stop_failed'.tr());
    return ok;
  }

  TripStop _fresh(TripProvider trips) =>
      trips
          .stopsFor(widget.tripId, TripOfferData(widget.tripData))
          .where((s) => s.id == widget.stop.id)
          .firstOrNull ??
      widget.stop;

  /// Arrive (the server checks a fresh GPS fix).
  Future<void> _arrive() async {
    await _run((trips) async {
      final driver = context.read<DriverHomeProvider?>();
      if (driver != null) {
        await driver.sendFreshLocation(tripId: widget.tripId);
      }
      return trips.arriveAtStop(widget.tripId, widget.stop.id);
    });
  }

  /// Completes the stop; no proof is needed.
  Future<void> _complete() => _run(
    (trips) =>
        trips.completeStop(tripId: widget.tripId, stopId: widget.stop.id),
  );

  /// The optional photo: sends it, then completes the stop.
  Future<void> _completeWithPhoto() async {
    if (_busy) return;
    final photo = await (widget.takePhoto != null
        ? widget.takePhoto!(context)
        : pickPhoto(context, ImageSource.camera));
    if (photo == null || !mounted) return;
    if (await photo.length() > TripProvider.maximumImageBytes) {
      if (mounted) _message('The proof image must be 500KB or smaller.');
      return;
    }
    await _run(
      (trips) => trips.completeStop(
        tripId: widget.tripId,
        stopId: widget.stop.id,
        photoPath: photo.path,
      ),
    );
  }

  Widget _stepBadge(bool pickup) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      children: [
        Icon(
          pickup ? Icons.north_east_rounded : Icons.south_west_rounded,
          size: 18,
          color: pickup ? colorsecondary : themed(0xFFB3261E),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: AppLocalizedText(
            '${'trip_stop_step'.tr(args: ['$_number', '${widget.stops.length}'])}'
            ' · ${(pickup ? 'trip_progress_pickup' : 'request_drop_side').tr()}',
            translate: false,
            style: TextStyle(
              fontSize: Fonts.sizeBold,
              fontWeight: FontWeight.w700,
              color: colorregulartext,
            ),
          ),
        ),
        AppLocalizedText(
          'trip_stops_progress'.tr(
            args: [
              '${widget.stops.where((s) => s.isDone).length}',
              '${widget.stops.length}',
            ],
          ),
          translate: false,
          style: TextStyle(
            fontSize: Fonts.sizeRegular,
            color: colorRegularSubText,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final trips = context.watch<TripProvider>();
    final stop = _fresh(trips);
    final pickup = stopIsPickup(stop);
    final offer = TripOfferData(widget.tripData);
    final busy = _busy || trips.isLoading;

    final action = stop.isArrived
        ? TripPrimaryButton(
            label: 'trip_stop_complete'.tr(args: ['$_number']),
            showArrow: true,
            loading: busy,
            onPressed: busy ? null : _complete,
          )
        : ArrivalGate(
            key: ValueKey('trip-stop-gate-${stop.id}'),
            target: stop.point,
            stop: ArrivalStop.stop,
            positions: widget.positions,
            builder: (context, arrived) => pickup
                ? TripPrimaryButton(
                    label: 'I Have Arrived at Pickup',
                    showArrow: true,
                    loading: busy,
                    onPressed: !arrived || busy ? null : _arrive,
                  )
                : TripSwipeButton(
                    label: 'Arrived At Drop Location?',
                    loading: busy,
                    onPressed: !arrived || busy ? null : _arrive,
                  ),
          );

    final map = pickup
        ? TripMapPanel(
            navigateToPickup: true,
            distance: offer.distance,
            source: stop.point ?? offer.pickupPoint,
            destination: offer.dropPoint,
            routePoints: const [],
            positions: widget.positions,
          )
        : TripMapPanel(
            showDriver: true,
            distance: offer.distance,
            source: offer.pickupPoint,
            destination: stop.point ?? offer.dropPoint,
            routePoints: const [],
            positions: widget.positions,
          );

    return TripFlowLock(
      tripId: widget.tripId,
      loadId: TripOfferData(widget.tripData).loadId,
      child: Scaffold(
        backgroundColor: colorbackground,
        bottomNavigationBar: TripBottomBar(
          children: [
            if (pickup && !stop.isArrived) ...[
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
                  ),
                  onPressed: () => CantReachCustomerSheet.show(
                    context,
                    tripId: widget.tripId,
                    offerData: widget.tripData,
                  ),
                  child: const AppLocalizedText("Can't Reach Customer"),
                ),
              ),
              const SizedBox(height: 10),
            ],
            action,
            if (stop.isArrived)
              TextButton.icon(
                key: const ValueKey('trip-stop-add-photo'),
                onPressed: busy ? null : _completeWithPhoto,
                icon: const Icon(Icons.photo_camera_outlined, size: 18),
                label: AppLocalizedText(
                  'trip_stop_add_photo'.tr(),
                  translate: false,
                ),
              ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(25, 4, 25, 24),
            children: [
              TripPageHeader(
                showBack: false,
                title: pickup ? 'Direction to Pick-up' : 'Live Tracking',
                subtitle: 'Shipment in Progress',
              ),
              const SizedBox(height: 8),
              map,
              const SizedBox(height: 8),
              TripSecondaryButton(
                label: 'View live location on map',
                onPressed: () => TripMapScreen.open(
                  context,
                  title: 'Live Location',
                  navigateToPickup: pickup,
                  distance: offer.distance,
                  source: pickup
                      ? stop.point ?? offer.pickupPoint
                      : offer.pickupPoint,
                  destination: pickup
                      ? offer.dropPoint
                      : stop.point ?? offer.dropPoint,
                  routePoints: const [],
                ),
              ),
              const SizedBox(height: 12),
              _stepBadge(pickup),
              const SizedBox(height: 12),
              if (pickup)
                PickupCustomerCard(
                  showTimeAndStatus: false,
                  offer: offer,
                  tripId: widget.tripId,
                  currentStep: 2,
                )
              else
                ShipmentProgressCard(
                  offer: offer,
                  tripId: widget.tripId,
                  currentStep: 3,
                  showTimeAndStatus: false,
                ),
              const SizedBox(height: 12),
              _StopDetails(stop: stop),
              const SizedBox(height: 16),
              TripSupportActions(
                tripId: widget.tripId,
                tripData: widget.tripData,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The stop's address and its own receiver, floor and instructions.
class _StopDetails extends StatelessWidget {
  const _StopDetails({required this.stop});

  final TripStop stop;

  Widget _row(IconData icon, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: colorregulartext),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppLocalizedText(
                label,
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  color: colorRegularSubText,
                ),
              ),
              AppLocalizedText(
                value.isEmpty ? '—' : value,
                translate: false,
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  fontWeight: FontWeight.w600,
                  color: colorregulartext,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('trip-stop-details'),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      children: [
        _row(
          Icons.location_on_outlined,
          'trip_stop_address'.tr(),
          stop.address,
        ),
        _row(Icons.person_outline, 'Full Name', stop.receiverName),
        _row(Icons.phone_outlined, 'Phone', stop.receiverPhone),
        _row(Icons.layers_outlined, 'trip_stop_floor'.tr(), stop.floor),
        _row(
          Icons.notes_rounded,
          'Instructions for the crew',
          stop.instructions,
        ),
      ],
    ),
  );
}
