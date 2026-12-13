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
import '../screens/trip_chat_screen.dart';
import 'arrival_gate.dart';
import 'cant_reach_customer_sheet.dart';
import 'customer_dialer.dart';
import 'open_address_in_maps.dart';
import 'stop_timeline_card.dart';
import 'trip_components.dart';
import 'trip_swipe_button.dart';
import 'upcoming_order_panel.dart';
import '../../../core/services/road_route_service.dart';
import 'package:latlong2/latlong.dart';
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

  /// The distance to this stop, from the map.
  ({double meters, bool approximate})? _toStop;

  /// The road distance from this stop through the later ones to the drop.
  Future<({double meters, bool approximate})?>? _after;
  String? _afterKey;

  Future<({double meters, bool approximate})?> _distanceThrough(
    List<TripGeoPoint?> points,
  ) {
    final key = [
      for (final p in points) '${p?.latitude},${p?.longitude}',
    ].join(';');
    if (key == _afterKey) return _after!;
    _afterKey = key;
    return _after = () async {
      if (points.contains(null)) return null;
      final line = [for (final p in points) LatLng(p!.latitude, p.longitude)];
      final legs = await Future.wait([
        for (var i = 1; i < line.length; i++)
          RoadRouteService.route(
            source: line[i - 1],
            destination: line[i],
          ).then(
            (route) =>
                route ?? RoadRouteService.straightLine(line[i - 1], line[i]),
          ),
      ]);
      return (
        meters: legs.fold(0.0, (sum, leg) => sum + leg.distanceMeters),
        approximate: legs.any((leg) => leg.approximate),
      );
    }();
  }

  /// "Remaining: 2 Stops • 9.8 km left": the stops after this one, the final
  /// drop included, and the road still to drive.
  Widget _remaining(TripStop stop, TripOfferData offer) {
    final later = widget.stops.skip(_number).where((s) => !s.isDone).toList();
    final count = later.length + 1;
    return FutureBuilder(
      future: _distanceThrough([
        stop.point,
        for (final s in later) s.point,
        offer.dropPoint,
      ]),
      builder: (context, snapshot) {
        final after = snapshot.connectionState == ConnectionState.done
            ? snapshot.data
            : null;
        final toStop = _toStop;
        final km = after == null || toStop == null
            ? null
            : '${after.approximate || toStop.approximate ? '~' : ''}'
                  '${((after.meters + toStop.meters) / 1000).toStringAsFixed(1)}';
        return AppLocalizedText(
          [
            count == 1
                ? 'trip_stop_remaining_one'.tr()
                : 'trip_stop_remaining_many'.tr(args: ['$count']),
            if (km != null) 'trip_stop_km_left'.tr(args: [km]),
          ].join(' • '),
          key: const ValueKey('trip-stop-remaining'),
          translate: false,
          style: TextStyle(
            fontSize: Fonts.sizeRegular,
            fontWeight: FontWeight.w500,
            color: colorregulartext,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final trips = context.watch<TripProvider>();
    final stop = _fresh(trips);
    final pickup = stopIsPickup(stop);
    final offer = TripOfferData(widget.tripData);
    final busy = _busy || trips.isLoading;
    final instructions = stop.instructions.isNotEmpty
        ? stop.instructions
        : offer.bookingInstructions;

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

    return TripFlowLock(
      tripId: widget.tripId,
      loadId: offer.loadId,
      child: Scaffold(
        backgroundColor: colorbackground,
        bottomNavigationBar: TripBottomBar(
          children: [
            action,
            if (pickup && !stop.isArrived) ...[
              const SizedBox(height: 6),
              SizedBox(
                height: 44,
                child: TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: themed(0xFF333333),
                    textStyle: TextStyle(
                      fontFamily: Fonts.satoshiRegular,
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w500,
                    ),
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
            ],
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
                onMenu: () => showUpcomingOrder(context),
              ),
              const SizedBox(height: 8),
              // The driver's way to this stop; without its coordinates,
              // Google Maps finds the address.
              if (stop.point == null)
                TripSecondaryButton(
                  label: 'View live location on map',
                  onPressed: () => openAddressInMaps(context, stop.address),
                )
              else
                TripMapPanel(
                  navigateToPickup: true,
                  etaBadges: true,
                  aspectRatio: 352 / 477,
                  distance: offer.distance,
                  source: stop.point,
                  // No destination: nothing is drawn until the driver's
                  // own position is known.
                  positions: widget.positions,
                  onRemaining: (value) => setState(() => _toStop = value),
                ),
              const SizedBox(height: 16),
              StopTimelineCard(
                offer: offer,
                stops: widget.stops,
                current: stop,
                onCall: () => dialCustomer(
                  context,
                  tripId: widget.tripId,
                  offerData: widget.tripData,
                  phoneNumber: stop.receiverPhone,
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
              Divider(height: 33, color: themed(0xFFEDECEF)),
              _remaining(stop, offer),
              if (instructions.isNotEmpty) ...[
                const SizedBox(height: 16),
                TripInstructionCard(
                  key: ValueKey('trip-stop-instructions-$instructions'),
                  text: instructions,
                  maxLines: null,
                ),
              ],
              const SizedBox(height: 16),
              TripSupportActions(
                tripId: widget.tripId,
                tripData: widget.tripData,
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
}
