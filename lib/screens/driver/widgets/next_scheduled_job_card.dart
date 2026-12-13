import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/constants/common_images.dart';
import '../../../core/services/head_out.dart';
import '../../../core/services/scheduled_job_reminders.dart';
import '../../../core/utils/vehicle_type_label.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../orders/models/driver_order.dart';
import '../../trip_module/models/scheduled_start.dart';
import '../../trip_module/models/trip_offer_data.dart';
import '../../trip_module/provider/trip_provider.dart';
import '../../trip_module/screens/pickup_direction_screen.dart';
import '../../trip_module/screens/scheduled_trip_ready_screen.dart';
import '../../trip_module/widgets/head_out_line.dart';
import '../../vehicle/vehicle_image.dart';
import '../../../core/constants/design_metrics.dart';

/// DA-20: the next accepted scheduled job on Home. It counts down to the
/// pickup; from 30 minutes before it, or from the head-out time if earlier,
/// its button opens directions. Before that it opens the job.
class NextScheduledJobCard extends StatefulWidget {
  const NextScheduledJobCard({super.key});

  /// The earliest upcoming job still ahead, or null.
  static Map<String, dynamic>? nextOf(List<Map<String, dynamic>> upcoming) {
    final cutoff = DateTime.now().subtract(ScheduledStart.overdue);
    Map<String, dynamic>? best;
    DateTime? bestAt;
    for (final data in upcoming) {
      final at = TripOfferData(data).scheduledAt;
      if (at == null || at.isBefore(cutoff)) continue;
      if (bestAt == null || at.isBefore(bestAt)) {
        best = data;
        bestAt = at;
      }
    }
    return best;
  }

  /// "29:48" in the last hour, "2h 15m" within a day, else "3d 4h".
  static String countdownLabel(Duration left) {
    if (left <= Duration.zero) return 'next_job_countdown_now'.tr();
    if (left < const Duration(hours: 1)) {
      final seconds = (left.inSeconds % 60).toString().padLeft(2, '0');
      return '${left.inMinutes.toString().padLeft(2, '0')}:$seconds';
    }
    if (left < const Duration(days: 1)) {
      return '${left.inHours}h ${left.inMinutes % 60}m';
    }
    return '${left.inDays}d ${left.inHours % 24}h';
  }

  /// "10AM to 12PM" ("10:30AM" off the hour); just the start without an end.
  static String slotRange(DateTime start, DateTime? end) {
    String time(DateTime at) => TripOfferData.clockLabel(
      at,
    ).replaceFirst(':00', '').replaceFirst(' ', '');
    if (end == null || !end.isAfter(start)) return time(start);
    return 'next_job_slot_range'.tr(args: [time(start), time(end)]);
  }

  @override
  State<NextScheduledJobCard> createState() => _NextScheduledJobCardState();
}

class _NextScheduledJobCardState extends State<NextScheduledJobCard> {
  /// Keeps the countdown current.
  Timer? _ticker;
  String _shown = '';
  bool _soon = false;
  TripOfferData? _offer;

  static bool _isOpen(TripOfferData offer) =>
      ScheduledStart.isOpen(offer.scheduledAt, headOut: HeadOut.timeOf(offer));

  @override
  void initState() {
    super.initState();
    ScheduledJobReminders.tapped.addListener(_refresh);
    HeadOut.changed.addListener(_refresh);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      final offer = _offer;
      final at = offer?.scheduledAt;
      if (!mounted || offer == null || at == null) return;
      final label = NextScheduledJobCard.countdownLabel(
        at.difference(DateTime.now()),
      );
      if (label != _shown || _isOpen(offer) != _soon) setState(() {});
    });
  }

  @override
  void dispose() {
    ScheduledJobReminders.tapped.removeListener(_refresh);
    HeadOut.changed.removeListener(_refresh);
    _ticker?.cancel();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _openDetails(String tripId, Map<String, dynamic> data) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ScheduledTripReadyScreen(tripId: tripId, offerData: data),
      ),
    );
  }

  void _navigate(String tripId, Map<String, dynamic> data) {
    ScheduledJobReminders.navigationStarted(tripId);
    final offer = TripOfferData(data);
    if (offer.isScheduled) {
      unawaited(
        context.read<TripProvider>().startForPickup(
          tripId,
          offer.scheduledAt,
          headOut: HeadOut.timeOf(offer),
        ),
      );
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PickupDirectionScreen(tripId: tripId, offerData: data),
      ),
    );
  }

  /// A tapped pickup reminder opens its job once loaded: directions if it
  /// can be started, else its details.
  void _openTappedReminder(List<Map<String, dynamic>> upcoming) {
    final tapped = ScheduledJobReminders.tapped.value;
    if (tapped == null) return;
    for (final data in upcoming) {
      if (DriverOrder.fromJson(data).tripId != tapped) continue;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || ScheduledJobReminders.tapped.value != tapped) return;
        ScheduledJobReminders.tapped.value = null;
        _isOpen(TripOfferData(data))
            ? _navigate(tapped, data)
            : _openDetails(tapped, data);
      });
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final upcoming = context.watch<TripProvider>().upcomingOrders;
    _openTappedReminder(upcoming);
    final data = NextScheduledJobCard.nextOf(upcoming);
    final offer = data == null ? null : TripOfferData(data);
    _offer = offer;
    final at = offer?.scheduledAt;
    if (data == null || offer == null || at == null) {
      unawaited(HeadOut.clear());
      return const SizedBox.shrink();
    }
    final tripId = DriverOrder.fromJson(data).tripId;
    final left = at.difference(DateTime.now());
    _shown = NextScheduledJobCard.countdownLabel(left);
    _soon = _isOpen(offer);
    final soon = tripId.isNotEmpty && _soon;
    void open() => soon ? _navigate(tripId, data) : _openDetails(tripId, data);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: _Card(
        key: ValueKey(
          soon ? 'home-next-scheduled-soon' : 'home-next-scheduled-job',
        ),
        offer: offer,
        at: at,
        countdown: _shown,
        soon: soon,
        onTap: tripId.isEmpty ? null : open,
      ),
    );
  }
}

/// The background art (assets/images/home_schedule.png) is the whole card at
/// 2x, with its shadow around it: this places the card part over the widget.
class _CardArt extends StatelessWidget {
  const _CardArt({required this.twoWheeler});

  /// A two-wheeler job shows the bike art in place of the truck.
  final bool twoWheeler;

  /// The image, and the card within it, in its own pixels.
  static const _image = Size(768, 582);
  static const _card = Rect.fromLTWH(32, 24, 704, 518);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final x = box.maxWidth / _card.width;
      final y = box.maxHeight / _card.height;
      return Stack(
        children: [
          Positioned(
            left: -_card.left * x,
            top: -_card.top * y,
            width: _image.width * x,
            height: _image.height * y,
            child: Image.asset(
              twoWheeler
                  ? CommonImages.homeScheduleBike
                  : CommonImages.homeSchedule,
              fit: BoxFit.fill,
            ),
          ),
        ],
      );
    },
  );
}

/// The card art is light in both themes, so its colours are fixed.
class _Card extends StatelessWidget {
  const _Card({
    super.key,
    required this.offer,
    required this.at,
    required this.countdown,
    required this.soon,
    required this.onTap,
  });

  final TripOfferData offer;
  final DateTime at;
  final String countdown;
  final bool soon;
  final VoidCallback? onTap;

  static const _ink = Color(0xFF171717);
  static const _muted = Color(0xFF6B6B6B);
  static const _blue = Color(0xFF1B3FE4);
  static const _green = Color(0xFF2E9E44);
  static const _red = Color(0xFFE5483D);
  static const _line = Color(0xFFEDEFF5);

  /// The corner of the card drawn in the art.
  static const _radius = 14.0;

  String _day() {
    final today = DateUtils.dateOnly(DateTime.now());
    final days = DateUtils.dateOnly(at).difference(today).inDays;
    return days == 0
        ? 'next_job_today'.tr()
        : days == 1
        ? 'next_job_tomorrow'.tr()
        : DateFormat('EEE, d MMM').format(at);
  }

  static TextStyle _bold(double size, Color color) => TextStyle(
    fontFamily: Fonts.satoshiBold,
    fontSize: size,
    fontWeight: FontWeight.w700,
    color: color,
  );

  Widget _pill(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
    ),
    // Scaled down, never cut off, on a narrow phone.
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: AppLocalizedText(
        text,
        translate: false,
        maxLines: 1,
        style: _bold(10, color),
      ),
    ),
  );

  Widget _figure(String label, String value, Color color) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      AppLocalizedText(
        label,
        translate: false,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Colors.white, fontSize: 11),
      ),
      const SizedBox(height: 5),
      Container(
        height: 40,
        constraints: const BoxConstraints(minWidth: 78),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(
          widthFactor: 1,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: AppLocalizedText(
              value,
              translate: false,
              style: _bold(
                21,
                color,
              ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _place(String address, Color dot) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Icon(Icons.circle, size: 6, color: dot),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: AppLocalizedText(
          address.trim(),
          translate: false,
          style: _bold(11.5, _ink),
        ),
      ),
    ],
  );

  /// The hairline under an address, starting where its text does. [linked]
  /// joins the pickup dot to the drop dot.
  static Widget _divider({bool linked = false}) => SizedBox(
    height: 7,
    child: Row(
      children: [
        SizedBox(
          width: 6,
          child: linked
              ? const Center(
                  child: ColoredBox(
                    color: Color(0xFFD5D8E0),
                    child: SizedBox(width: 1, height: 7),
                  ),
                )
              : null,
        ),
        const SizedBox(width: 10),
        const Expanded(child: Divider(height: 1, thickness: 1, color: _line)),
      ],
    ),
  );

  Widget _vehicle(String name) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 110),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFE3E8FF),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (vehicleImageFor(offer.vehicleClass) case final image?)
            Image.asset(image, width: 22, height: 18, fit: BoxFit.contain)
          else
            const Icon(Icons.local_shipping_outlined, size: 14, color: _blue),
          const SizedBox(width: 5),
          Flexible(
            child: AppLocalizedText(
              name,
              translate: false,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _bold(10, _blue),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _route() {
    final vehicle = offer.vehicleType.trim();
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 10, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F14251F),
            offset: Offset(0, 2),
            blurRadius: 8,
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _place(offer.pickupAddress, _blue),
                _divider(linked: true),
                _place(offer.dropAddress, _red),
                _divider(),
                Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppLocalizedText(
                        '${_day()} • ${offer.scheduledSlotLabel ?? TripOfferData.clockLabel(at)}',
                        translate: false,
                        style: const TextStyle(fontSize: 9, color: _muted),
                      ),
                      HeadOutLine(
                        offer: offer,
                        color: _blue,
                        fontSize: 10,
                        pausesRequests: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (vehicle.isNotEmpty && vehicle != '—') ...[
            const SizedBox(width: 10),
            _vehicle(vehicle),
          ],
        ],
      ),
    );
  }

  Widget _button() => DecoratedBox(
    decoration: BoxDecoration(
      gradient: primaryGradient,
      borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
    ),
    child: FilledButton.icon(
      key: ValueKey(
        soon ? 'home-next-scheduled-navigate' : 'home-next-scheduled-view',
      ),
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        shadowColor: Colors.transparent,
        minimumSize: const Size.fromHeight(42),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
        ),
      ),
      icon: Icon(
        soon ? Icons.near_me_outlined : Icons.event_note_rounded,
        size: 17,
      ),
      label: AppLocalizedText(
        (soon ? 'next_job_navigate' : 'view_details').tr(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: _bold(13, Colors.white),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    elevation: 3,
    shadowColor: const Color(0x3314251F),
    borderRadius: BorderRadius.circular(_radius),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Stack(
        children: [
          Positioned.fill(
            child: _CardArt(
              twoWheeler:
                  vehicleTypeKey(offer.vehicleClass) ==
                  'vehicle_type_two_wheeler',
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(child: _pill('next_job_pill'.tr(), _blue)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: _pill(
                        'next_job_slot'.tr(
                          args: [
                            NextScheduledJobCard.slotRange(
                              at,
                              offer.scheduledWindowEnd,
                            ),
                          ],
                        ),
                        _ink,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Flexible(
                      child: _figure('next_job_in'.tr(), countdown, _blue),
                    ),
                    const SizedBox(width: 12),
                    // The partner's earning; without one, the trip's fare,
                    // labelled as such.
                    if (offer.earningOrNull case final earning?)
                      Flexible(
                        child: _figure(
                          'next_job_you_earn'.tr(),
                          '₹$earning',
                          _green,
                        ),
                      )
                    else if (offer.fare != '—')
                      Flexible(
                        child: _figure(
                          'next_job_fare'.tr(),
                          '₹${offer.fare}',
                          _green,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 13),
                _route(),
                if (onTap != null) ...[const SizedBox(height: 12), _button()],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
