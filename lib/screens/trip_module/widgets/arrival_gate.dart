import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../models/trip_offer_data.dart';

/// Which stop the driver is heading to (for the hint text).
enum ArrivalStop { pickup, stop, drop }

/// Follows the driver's GPS while the screen is open and tells [builder]
/// whether they are within [radiusFor] the stop of [target]. The "I have arrived"
/// action stays grey until then, with a hint saying how far away they are.
///
/// Without a [target] (the trip has no coordinates) nothing is blocked.
class ArrivalGate extends StatefulWidget {
  const ArrivalGate({
    super.key,
    required this.target,
    required this.stop,
    required this.builder,
    this.positions,
    this.notBefore,
  });

  /// A scheduled pickup: arrival can't be marked before this time.
  final DateTime? notBefore;

  /// How early arrival may be marked before a scheduled slot starts.
  static const scheduledLead = Duration(minutes: 15);

  /// How often the distance is re-read when the GPS stream goes quiet.
  static const refreshEvery = Duration(seconds: 10);

  /// How close counts as arrived: 150 m at the pickup and at the drop.
  static const pickupRadiusMeters = 150.0;
  static const dropRadiusMeters = 150.0;

  /// GPS fixes vaguer than this are ignored (a network fix can be far off).
  static const maxAccuracyMeters = 100.0;

  /// A fix's own error margin counts in the driver's favour, up to this.
  static const accuracyAllowanceMeters = 50.0;

  static double radiusFor(ArrivalStop stop) => switch (stop) {
    ArrivalStop.pickup => pickupRadiusMeters,
    ArrivalStop.stop => dropRadiusMeters,
    ArrivalStop.drop => dropRadiusMeters,
  };

  final TripGeoPoint? target;
  final ArrivalStop stop;
  final Widget Function(BuildContext context, bool arrived) builder;

  /// The driver's positions; the phone's GPS by default (tests pass their own).
  final Stream<Position> Function()? positions;

  /// "350 m" / "1.2 km".
  static String distanceLabel(double meters) => meters < 1000
      ? '${meters.round()} m'
      : '${(meters / 1000).toStringAsFixed(1)} km';

  @override
  State<ArrivalGate> createState() => _ArrivalGateState();
}

class _ArrivalGateState extends State<ArrivalGate> {
  StreamSubscription<Position>? _subscription;
  Position? _position;
  bool _locationOff = false;
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    if (widget.target != null) unawaited(_listen());
    // Opens the slot without the driver moving.
    _refresh = Timer.periodic(ArrivalGate.refreshEvery, (_) => _tick());
  }

  /// Re-reads the phone's position (the stream only reports movement it
  /// notices) and re-checks the slot time.
  Future<void> _tick() async {
    if (!mounted) return;
    if (widget.positions == null &&
        widget.target != null &&
        _subscription != null) {
      try {
        final position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 8),
          ),
        );
        if (!mounted) return;
        if (position.accuracy <= ArrivalGate.maxAccuracyMeters) {
          _position = position;
        }
      } catch (_) {
        // No fresh fix: keep the last one.
      }
    }
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(ArrivalGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target == null && widget.target != null) unawaited(_listen());
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _listen() async {
    if (_subscription != null) return;
    final Stream<Position> stream;
    if (widget.positions != null) {
      stream = widget.positions!();
    } else {
      try {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever ||
            !await Geolocator.isLocationServiceEnabled()) {
          if (mounted) setState(() => _locationOff = true);
          return;
        }
      } catch (_) {
        if (mounted) setState(() => _locationOff = true);
        return;
      }
      stream = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          distanceFilter: 5,
        ),
      );
    }
    if (!mounted) return;
    _subscription = stream.listen(
      (position) {
        // Skip vague fixes; keep the last good one.
        if (position.accuracy > ArrivalGate.maxAccuracyMeters) return;
        setState(() {
          _position = position;
          _locationOff = false;
        });
      },
      onError: (Object _) {
        if (mounted) setState(() => _locationOff = true);
      },
    );
  }

  double? get _distance {
    final target = widget.target, position = _position;
    if (target == null || position == null) return null;
    final meters = Geolocator.distanceBetween(
      position.latitude,
      position.longitude,
      target.latitude,
      target.longitude,
    );
    // Within the fix's own error margin counts as closer.
    final margin = position.accuracy.clamp(
      0.0,
      ArrivalGate.accuracyAllowanceMeters,
    );
    return (meters - margin).clamp(0.0, double.infinity);
  }

  @override
  Widget build(BuildContext context) {
    final distance = _distance;
    final radius = ArrivalGate.radiusFor(widget.stop);
    final notBefore = widget.notBefore;
    final early = notBefore != null && DateTime.now().isBefore(notBefore);
    final inRange =
        widget.target == null || (distance != null && distance <= radius);
    final arrived = inRange && !early;
    final String? hint = arrived
        ? null
        : early
        ? 'arrival_too_early'.tr(
            args: [DateFormat('d MMM, h:mm a').format(notBefore)],
          )
        : _locationOff
        ? 'arrival_location_off'.tr()
        : distance == null
        ? 'arrival_locating'.tr()
        // Too far: says why the button is grey and how far there is to go.
        : 'arrival_too_far'.tr(
            args: [
              ArrivalGate.distanceLabel(distance),
              radius.round().toString(),
            ],
          );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.builder(context, arrived),
        if (hint != null)
          Padding(
            key: const ValueKey('arrival-hint'),
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _locationOff
                      ? Icons.location_off_rounded
                      : Icons.near_me_rounded,
                  size: 15,
                  color: colorRegularSubText,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: AppLocalizedText(
                    hint,
                    translate: false,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular,
                      color: colorRegularSubText,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
