import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../models/pickup_waiting.dart';
import '../models/trip_detention.dart';
import '../models/trip_offer_data.dart';
import '../provider/trip_provider.dart';

/// Waiting at the pickup: the free wait, then billable waiting; a Scheduled
/// trip first counts down to its slot. It moves between them by itself, so
/// there is no Start waiting button. The trip is read again on opening, on
/// returning to the app and every [refreshEvery].
class AutoPickupWaitingCard extends StatefulWidget {
  const AutoPickupWaitingCard({
    super.key,
    required this.tripId,
    required this.offer,
  });

  final String tripId;
  final TripOfferData offer;

  static const refreshEvery = Duration(seconds: 30);

  @override
  State<AutoPickupWaitingCard> createState() => _AutoPickupWaitingCardState();
}

class _AutoPickupWaitingCardState extends State<AutoPickupWaitingCard>
    with WidgetsBindingObserver {
  Timer? _ticker;
  Timer? _refresher;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _refresher = Timer.periodic(
      AutoPickupWaitingCard.refreshEvery,
      (_) => _refresh(),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _refresher?.cancel();
    super.dispose();
  }

  void _refresh() {
    if (!mounted) return;
    unawaited(context.read<TripProvider>().refreshActiveTrip(widget.tripId));
  }

  static String _rupees(num paise) => TripOfferData.formatAmount(paise / 100);

  @override
  Widget build(BuildContext context) {
    final waiting = PickupWaiting.of(widget.offer);
    final (:phase, :time) = waiting.at(DateTime.now());
    final start = waiting.startsAt ?? waiting.slot;
    final end = waiting.chargeableAt;
    final charge = waiting.estimatedChargePaise;
    final rate = waiting.ratePerMinutePaise;

    final (title, subtitle) = switch (phase) {
      PickupWaitPhase.unknown => ('Waiting Time', ''),
      PickupWaitPhase.beforeSlot => (
        'wait_starts_at'.tr(args: [TripOfferData.clockLabel(start!)]),
        'wait_not_started'.tr(),
      ),
      PickupWaitPhase.free => (
        'wait_free'.tr(),
        [
          if (waiting.freeMinutes case final minutes?)
            'wait_free_minutes'.tr(args: ['$minutes']),
          'wait_free_until'.tr(args: [TripOfferData.clockLabel(end!)]),
        ].join(' · '),
      ),
      PickupWaitPhase.billable || PickupWaitPhase.stopped => (
        phase == PickupWaitPhase.stopped
            ? 'wait_stopped'.tr()
            : 'wait_billable'.tr(),
        [
          if (rate != null && rate > 0) 'wait_rate'.tr(args: [_rupees(rate)]),
          if (charge != null && charge > 0)
            'wait_charge'.tr(args: [_rupees(charge)]),
        ].join(' · '),
      ),
      PickupWaitPhase.counting => ('Waiting Time', ''),
    };
    final color = phase == PickupWaitPhase.billable
        ? themed(0xFFD64545)
        : colorsecondary;

    return Container(
      key: ValueKey('pickup-waiting-${phase.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.timer_outlined, color: color, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLocalizedText(
                  title,
                  style: TextStyle(
                    fontFamily: Fonts.satoshiBold,
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
                if (subtitle.isNotEmpty)
                  AppLocalizedText(
                    subtitle,
                    translate: false,
                    style: TextStyle(
                      fontFamily: Fonts.satoshiRegular,
                      fontSize: Fonts.sizeRegular,
                      color: colorRegularSubText,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          AppLocalizedText(
            phase == PickupWaitPhase.unknown ? '—' : TripDetention.format(time),
            translate: false,
            style: TextStyle(
              fontFamily: Fonts.satoshiBold,
              fontSize: Fonts.sizeBold,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
