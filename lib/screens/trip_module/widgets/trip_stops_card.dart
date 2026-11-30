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
import 'arrival_gate.dart';

/// A multi-stop trip in transit: every stop with its state, and for the next
/// one "Arrived at stop" (within the arrival radius), then a delivery photo
/// that completes it.
class TripStopsCard extends StatefulWidget {
  const TripStopsCard({
    super.key,
    required this.tripId,
    required this.stops,
    this.takePhoto,
    this.positions,
  });

  final String tripId;
  final List<TripStop> stops;

  /// The stop's delivery photo; the in-app camera by default (tests pass
  /// their own).
  final Future<XFile?> Function(BuildContext context)? takePhoto;

  /// The driver's positions; the phone's GPS by default.
  final Stream<Position> Function()? positions;

  @override
  State<TripStopsCard> createState() => _TripStopsCardState();
}

class _TripStopsCardState extends State<TripStopsCard> {
  bool _busy = false;

  void _message(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: AppLocalizedText(message),
      ),
    );

  Future<void> _run(Future<bool> Function(TripProvider trips) action) async {
    if (_busy) return;
    setState(() => _busy = true);
    final trips = context.read<TripProvider>();
    final ok = await action(trips);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) _message(trips.errorMessage ?? 'trip_stop_failed'.tr());
  }

  Future<void> _arrive(TripStop stop) => _run((trips) async {
    // The server checks arrival against a recent GPS fix.
    final driver = context.read<DriverHomeProvider?>();
    if (driver != null) {
      await driver.sendFreshLocation(tripId: widget.tripId);
    }
    return trips.arriveAtStop(widget.tripId, stop.id);
  });

  Future<void> _complete(TripStop stop) async {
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
        stopId: stop.id,
        photoPath: photo.path,
      ),
    );
  }

  String _state(TripStop stop) => switch (stop.status) {
    'completed' => 'trip_stop_done',
    'skipped' => 'trip_stop_skipped',
    _ when stop.isArrived => 'trip_stop_arrived',
    _ => 'trip_stop_pending',
  }.tr();

  Widget _button(String key, String label, VoidCallback? onPressed) =>
      FilledButton(
        key: ValueKey(key),
        onPressed: _busy ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: colorsecondary,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(44),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        ),
        child: _busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : AppLocalizedText(label, translate: false),
      );

  @override
  Widget build(BuildContext context) {
    final next = widget.stops
        .where((stop) => stop.id.isNotEmpty && !stop.isDone)
        .firstOrNull;
    return Container(
      key: const ValueKey('trip-stops-card'),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppLocalizedText(
            'trip_stops_title'.tr(),
            translate: false,
            style: TextStyle(
              fontSize: Fonts.sizeBold,
              fontWeight: FontWeight.w700,
              color: colorregulartext,
            ),
          ),
          for (final (index, stop) in widget.stops.indexed) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  stop.isDone
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_checked_rounded,
                  size: 16,
                  color: stop.isDone ? colorsecondary : colorStatusAmber,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppLocalizedText(
                    'trip_stop_line'.tr(args: ['${index + 1}', stop.address]),
                    translate: false,
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular,
                      fontWeight: FontWeight.w600,
                      color: colorregulartext,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                AppLocalizedText(
                  _state(stop),
                  translate: false,
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    color: colorRegularSubText,
                  ),
                ),
              ],
            ),
            if (stop.id == next?.id) ...[
              const SizedBox(height: 8),
              if (stop.isArrived)
                _button(
                  'trip-stop-complete',
                  'trip_stop_complete'.tr(args: ['${index + 1}']),
                  () => _complete(stop),
                )
              else
                ArrivalGate(
                  key: ValueKey('trip-stop-gate-${stop.id}'),
                  target: stop.point,
                  stop: ArrivalStop.stop,
                  positions: widget.positions,
                  builder: (_, arrived) => _button(
                    'trip-stop-arrive',
                    'trip_stop_arrive'.tr(args: ['${index + 1}']),
                    arrived ? () => _arrive(stop) : null,
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }
}
