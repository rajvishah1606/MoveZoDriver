import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/common_font.dart';
import '../../../core/services/head_out.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../models/trip_offer_data.dart';

/// "Head out by 9:25 AM" for a scheduled job on its day, refreshed with the
/// driver's position. Empty until it can be worked out.
class HeadOutLine extends StatefulWidget {
  const HeadOutLine({
    super.key,
    required this.offer,
    required this.color,
    this.pausesRequests = false,
    this.fontSize = Fonts.sizeRegular,
  });

  final TripOfferData offer;
  final Color color;
  final double fontSize;

  /// Set on the next job only: new requests stop from its head-out time.
  final bool pausesRequests;

  static const refresh = Duration(minutes: 2);

  @override
  State<HeadOutLine> createState() => _HeadOutLineState();
}

class _HeadOutLineState extends State<HeadOutLine> {
  Timer? _timer;
  DateTime? _headOut;

  @override
  void initState() {
    super.initState();
    _update();
    _timer = Timer.periodic(HeadOutLine.refresh, (_) => _update());
  }

  @override
  void didUpdateWidget(HeadOutLine old) {
    super.didUpdateWidget(old);
    if (old.offer.scheduledAt != widget.offer.scheduledAt) {
      _headOut = null;
      _update();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _update() async {
    final offer = widget.offer;
    final at = offer.scheduledAt;
    if (at == null) return;
    final now = DateTime.now();
    final until = HeadOut.slotEndOf(offer, at);
    if (at.difference(now) > HeadOut.lookAhead || !now.isBefore(until)) {
      if (widget.pausesRequests) await HeadOut.clear();
      if (mounted) setState(() => _headOut = null);
      return;
    }
    final headOut = await HeadOut.estimate(offer);
    if (!mounted || headOut == null) return;
    if (widget.pausesRequests) await HeadOut.pause(headOut, until);
    if (mounted) setState(() => _headOut = headOut);
  }

  @override
  Widget build(BuildContext context) {
    final headOut = _headOut;
    if (headOut == null) return const SizedBox.shrink();
    final due = !DateTime.now().isBefore(headOut);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: AppLocalizedText(
        due
            ? (widget.pausesRequests ? 'head_out_now_paused' : 'head_out_now')
                  .tr()
            : 'head_out_by'.tr(args: [TripOfferData.clockLabel(headOut)]),
        key: const ValueKey('head-out-line'),
        translate: false,
        style: TextStyle(
          color: widget.color,
          fontSize: widget.fontSize,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
