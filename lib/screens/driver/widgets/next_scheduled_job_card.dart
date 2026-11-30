import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/constants/common_images.dart';
import '../../../core/services/head_out.dart';
import '../../../core/services/scheduled_job_reminders.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../orders/models/driver_order.dart';
import '../../trip_module/models/trip_offer_data.dart';
import '../../trip_module/provider/trip_provider.dart';
import '../../trip_module/screens/pickup_direction_screen.dart';
import '../../trip_module/screens/scheduled_trip_ready_screen.dart';
import '../../trip_module/widgets/head_out_line.dart';

/// DA-20: the next accepted scheduled job on Home. It counts down to the
/// pickup; within 30 minutes its button opens directions, earlier it opens
/// the job.
class NextScheduledJobCard extends StatefulWidget {
  const NextScheduledJobCard({super.key});

  /// The earliest upcoming job still ahead, or null.
  static Map<String, dynamic>? nextOf(List<Map<String, dynamic>> upcoming) {
    final cutoff = DateTime.now().subtract(const Duration(hours: 2));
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

  /// "10:00–11:00 AM": the period is written once when both share it.
  static String slotRange(DateTime start, DateTime? end) {
    final from = TripOfferData.clockLabel(start);
    if (end == null || !end.isAfter(start)) return from;
    final to = TripOfferData.clockLabel(end);
    final samePeriod =
        from.substring(from.length - 2) == to.substring(to.length - 2);
    return '${samePeriod ? from.substring(0, from.length - 3) : from}–$to';
  }

  @override
  State<NextScheduledJobCard> createState() => _NextScheduledJobCardState();
}

class _NextScheduledJobCardState extends State<NextScheduledJobCard> {
  /// Keeps the countdown current.
  Timer? _ticker;
  String _shown = '';
  DateTime? _at;

  @override
  void initState() {
    super.initState();
    ScheduledJobReminders.tapped.addListener(_onReminderTapped);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      final at = _at;
      if (!mounted || at == null) return;
      final label = NextScheduledJobCard.countdownLabel(
        at.difference(DateTime.now()),
      );
      if (label != _shown) setState(() {});
    });
  }

  @override
  void dispose() {
    ScheduledJobReminders.tapped.removeListener(_onReminderTapped);
    _ticker?.cancel();
    super.dispose();
  }

  void _onReminderTapped() {
    if (mounted) setState(() {});
  }

  void _navigate(String tripId, Map<String, dynamic> data) {
    ScheduledJobReminders.navigationStarted(tripId);
    final offer = TripOfferData(data);
    if (offer.isScheduled) {
      unawaited(
        context.read<TripProvider>().startForPickup(tripId, offer.scheduledAt),
      );
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PickupDirectionScreen(tripId: tripId, offerData: data),
      ),
    );
  }

  /// A tapped pickup reminder opens directions for its job, once loaded.
  void _openTappedReminder(List<Map<String, dynamic>> upcoming) {
    final tapped = ScheduledJobReminders.tapped.value;
    if (tapped == null) return;
    for (final data in upcoming) {
      if (DriverOrder.fromJson(data).tripId != tapped) continue;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || ScheduledJobReminders.tapped.value != tapped) return;
        ScheduledJobReminders.tapped.value = null;
        _navigate(tapped, data);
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
    final at = _at = offer?.scheduledAt;
    if (data == null || offer == null || at == null) {
      unawaited(HeadOut.clear());
      return const SizedBox.shrink();
    }
    final tripId = DriverOrder.fromJson(data).tripId;
    final left = at.difference(DateTime.now());
    _shown = NextScheduledJobCard.countdownLabel(left);
    final soon =
        tripId.isNotEmpty &&
        left <= const Duration(minutes: ScheduledJobReminders.headOutMinutes);
    void open() => soon
        ? _navigate(tripId, data)
        : Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  ScheduledTripReadyScreen(tripId: tripId, offerData: data),
            ),
          );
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
  static const _green = Color(0xFF2E9E44);
  static const _red = Color(0xFFE5483D);

  static String _short(String address) => address.split(',').first.trim();

  String _day() {
    final today = DateUtils.dateOnly(DateTime.now());
    final days = DateUtils.dateOnly(at).difference(today).inDays;
    return days == 0
        ? 'next_job_today'.tr()
        : days == 1
        ? 'next_job_tomorrow'.tr()
        : DateFormat('EEE, d MMM').format(at);
  }

  Widget _pill(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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
        style: TextStyle(
          fontFamily: Fonts.satoshiBold,
          fontSize: Fonts.sizeRegular - 1,
          fontWeight: FontWeight.w700,
          color: color,
        ),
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
        style: const TextStyle(
          color: Colors.white,
          fontSize: Fonts.sizeRegular,
        ),
      ),
      const SizedBox(height: 4),
      Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
          child: AppLocalizedText(
            value,
            translate: false,
            style: TextStyle(
              fontFamily: Fonts.satoshiBold,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    ],
  );

  Widget _place(String address, Color dot) => Row(
    children: [
      Icon(Icons.circle, size: 7, color: dot),
      const SizedBox(width: 9),
      Expanded(
        child: AppLocalizedText(
          _short(address),
          translate: false,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: Fonts.satoshiBold,
            fontSize: Fonts.sizeRegular + 1,
            fontWeight: FontWeight.w700,
            color: _ink,
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final vehicle = offer.vehicleType.trim();
    return Material(
      color: Colors.white,
      elevation: 3,
      shadowColor: const Color(0x2214251F),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            // The art across the top, fading into the white below.
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: AspectRatio(
                aspectRatio: 704 / 368,
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0.55, 1],
                      colors: [Color(0x00FFFFFF), Colors.white],
                    ),
                  ),
                  child: Image.asset(
                    CommonImages.homeSchedule,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: _pill('next_job_pill'.tr(), colorsecondary),
                      ),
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
                        child: _figure(
                          'next_job_in'.tr(),
                          countdown,
                          colorsecondary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: _figure(
                          'next_job_you_earn'.tr(),
                          '₹${offer.fare}',
                          _green,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFEDEFF5)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _place(offer.pickupAddress, colorsecondary),
                              const SizedBox(height: 8),
                              _place(offer.dropAddress, _red),
                              const SizedBox(height: 6),
                              AppLocalizedText(
                                '${_day()} • ${TripOfferData.clockLabel(at)}',
                                translate: false,
                                style: const TextStyle(
                                  fontSize: Fonts.sizeRegular - 1,
                                  color: _muted,
                                ),
                              ),
                              HeadOutLine(
                                offer: offer,
                                color: colorsecondary,
                                pausesRequests: true,
                              ),
                            ],
                          ),
                        ),
                        if (vehicle.isNotEmpty && vehicle != '—') ...[
                          const SizedBox(width: 10),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 110),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE3E8FF),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.local_shipping_outlined,
                                    size: 15,
                                    color: colorsecondary,
                                  ),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: AppLocalizedText(
                                      vehicle,
                                      translate: false,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: Fonts.sizeRegular - 1,
                                        fontWeight: FontWeight.w700,
                                        color: colorsecondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (onTap != null) ...[
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      key: ValueKey(
                        soon
                            ? 'home-next-scheduled-navigate'
                            : 'home-next-scheduled-view',
                      ),
                      onPressed: onTap,
                      style: FilledButton.styleFrom(
                        backgroundColor: colorsecondary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                      icon: Icon(
                        soon
                            ? Icons.near_me_outlined
                            : Icons.event_note_rounded,
                        size: 18,
                      ),
                      label: AppLocalizedText(
                        (soon ? 'next_job_navigate' : 'view_details').tr(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: Fonts.sizeBold,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
