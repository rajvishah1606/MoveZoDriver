import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../driver/provider/driver_home_provider.dart';
import '../models/trip_offer_data.dart';
import '../provider/trip_provider.dart';
import '../../../core/constants/design_metrics.dart';

/// DA-22: "Cancel this job?" before a partner cancels an accepted job, with
/// what it costs and why. On confirm `POST /trips/{id}/cancel` runs (it takes
/// no body, so the reason stays on the phone); only after it succeeds the
/// sheet closes, the driver is suspended until the server's
/// `rideSuspendedUntil`, lands on Home and sees "Job cancelled".
abstract final class CancelJobSheet {
  static const reasons = [
    'cancel_reason_vehicle',
    'cancel_reason_customer',
    'cancel_reason_pickup',
    'cancel_reason_emergency',
  ];

  static Future<void> show(
    BuildContext context, {
    required String tripId,
    required TripOfferData offer,
    bool? reachedPickup,
  }) async {
    final cancelled = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: colorSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _CancelJobSheet(
        tripId: tripId,
        offer: offer,
        reachedPickup: reachedPickup ?? offer.reachedPickup,
      ),
    );
    if (cancelled != true || !context.mounted) return;
    final overlay = Navigator.of(context, rootNavigator: true).overlay;
    // The server's message when it sends one (it states the suspension).
    final serverMessage = context.read<TripProvider>().lastCancelMessage;
    Navigator.of(context).popUntil((route) => route.isFirst);
    if (overlay != null) _showCancelled(overlay, serverMessage);
  }

  static void _showCancelled(OverlayState overlay, String? message) {
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => JobCancelledBanner(
        message: message,
        onClose: () {
          if (entry.mounted) entry.remove();
        },
      ),
    );
    overlay.insert(entry);
  }
}

class _CancelJobSheet extends StatefulWidget {
  const _CancelJobSheet({
    required this.tripId,
    required this.offer,
    required this.reachedPickup,
  });

  final String tripId;
  final TripOfferData offer;

  /// Cancelling now pauses the account for 1 hour.
  final bool reachedPickup;

  @override
  State<_CancelJobSheet> createState() => _CancelJobSheetState();
}

class _CancelJobSheetState extends State<_CancelJobSheet> {
  String? _reason;

  Future<void> _confirm() async {
    final provider = context.read<TripProvider>();
    final home = context.read<DriverHomeProvider>();
    final ok = await provider.cancelByDriver(widget.tripId);
    if (ok) await home.suspend(until: provider.lastSuspendedUntil);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.red.shade700,
        content: AppLocalizedText(
          (provider.errorMessage ?? 'cant_reach_cancel_failed').tr(),
        ),
      ),
    );
  }

  /// "ORD-458921 · Prahladnagar Garden → Iscon Arcade".
  String get _jobLine {
    final offer = widget.offer;
    String short(String address) => address.split(',').first.trim();
    return [
      offer.orderId,
      '${short(offer.pickupAddress)} → ${short(offer.dropAddress)}',
    ].where((part) => part.trim().isNotEmpty && part != '—').join(' · ');
  }

  Widget _cost(String label, String value, Color color) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      children: [
        Expanded(
          child: AppLocalizedText(
            label,
            translate: false,
            style: TextStyle(
              fontSize: Fonts.sizeRegular,
              color: colorRegularSubText,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: AppLocalizedText(
            '− $value',
            translate: false,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: Fonts.sizeRegular + 1,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _reasonRow(String key) {
    final chosen = _reason == key;
    return InkWell(
      key: ValueKey(key),
      onTap: () => setState(() => _reason = key),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Icon(
              chosen
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 22,
              color: chosen ? colorsecondary : colorDarkGrey,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppLocalizedText(
                key.tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeBold,
                  color: colorregulartext,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loading = context.watch<TripProvider>().isLoading;
    final danger = themed(0xFFC62828);
    // What it costs, only as the server sends it.
    final (:points, :fee) = widget.offer.driverCancellationPenalty;
    return SafeArea(
      child: SingleChildScrollView(
        key: const ValueKey('cancel-job-sheet'),
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: danger.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.error_rounded, size: 34, color: danger),
              ),
            ),
            const SizedBox(height: 14),
            AppLocalizedText(
              'cancel_job_title'.tr(),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: Fonts.satoshiBold,
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: colorregulartext,
              ),
            ),
            if (_jobLine.isNotEmpty) ...[
              const SizedBox(height: 4),
              AppLocalizedText(
                _jobLine,
                translate: false,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  color: colorRegularSubText,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Container(
              key: const ValueKey('cancel-job-penalty'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: themed(0xFFFDECEA),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.warning_rounded, size: 18, color: danger),
                      const SizedBox(width: 8),
                      Expanded(
                        child: AppLocalizedText(
                          'cancel_job_costs_title'.tr(),
                          style: TextStyle(
                            fontSize: Fonts.sizeBold,
                            fontWeight: FontWeight.w700,
                            color: danger,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (points != null)
                    _cost(
                      'cancel_job_points_label'.tr(),
                      'cancel_job_points_value'.tr(args: ['$points']),
                      danger,
                    ),
                  if (fee != null)
                    _cost('cancel_job_fee_label'.tr(), '₹$fee', danger),
                  if (points == null && fee == null) ...[
                    const SizedBox(height: 8),
                    AppLocalizedText(
                      'cancel_job_penalty_generic'.tr(),
                      style: TextStyle(
                        fontSize: Fonts.sizeRegular,
                        color: colorregulartext,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  // Cancelling on the way to the pickup does not suspend; once
                  // the driver has reached it, the account is paused 1 hour.
                  if (widget.reachedPickup)
                    AppLocalizedText(
                      'cancel_job_suspension_warning'.tr(),
                      key: const ValueKey('cancel-job-suspension'),
                      style: TextStyle(
                        fontSize: Fonts.sizeRegular,
                        fontWeight: FontWeight.w700,
                        color: danger,
                      ),
                    )
                  else
                    AppLocalizedText(
                      'cancel_job_no_suspension'.tr(),
                      key: const ValueKey('cancel-job-no-suspension'),
                      style: TextStyle(
                        fontSize: Fonts.sizeRegular,
                        fontWeight: FontWeight.w700,
                        color: colorStatusGreen,
                      ),
                    ),
                  const SizedBox(height: 4),
                  AppLocalizedText(
                    'cancel_job_note'.tr(),
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular - 1,
                      color: colorRegularSubText,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            AppLocalizedText(
              'cancel_reason_title'.tr(),
              style: TextStyle(
                fontSize: Fonts.sizeBold,
                fontWeight: FontWeight.w700,
                color: colorregulartext,
              ),
            ),
            for (final reason in CancelJobSheet.reasons) _reasonRow(reason),
            const SizedBox(height: 12),
            FilledButton(
              key: const ValueKey('cancel-job-keep'),
              onPressed: loading ? null : () => Navigator.pop(context, false),
              style: FilledButton.styleFrom(
                backgroundColor: colorsecondary,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    DesignMetrics.buttonRadius,
                  ),
                ),
              ),
              child: AppLocalizedText(
                'cancel_job_keep'.tr(),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              key: const ValueKey('cancel-job-confirm'),
              // A reason is chosen first.
              onPressed: loading || _reason == null ? null : _confirm,
              style: OutlinedButton.styleFrom(
                foregroundColor: colorregulartext,
                side: BorderSide(color: colorsecondary),
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    DesignMetrics.buttonRadius,
                  ),
                ),
              ),
              child: loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : AppLocalizedText(
                      fee == null
                          ? 'cancel_job_confirm'.tr()
                          : 'cancel_job_confirm_fee'.tr(args: ['₹$fee']),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// DA-22: "Job cancelled" across the top of Home; goes by itself.
class JobCancelledBanner extends StatefulWidget {
  const JobCancelledBanner({super.key, required this.onClose, this.message});

  /// The server's message; our own words without one.
  final String? message;
  final VoidCallback onClose;

  static const shownFor = Duration(seconds: 6);

  @override
  State<JobCancelledBanner> createState() => _JobCancelledBannerState();
}

class _JobCancelledBannerState extends State<JobCancelledBanner> {
  late final Timer _timer = Timer(JobCancelledBanner.shownFor, widget.onClose);

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final danger = themed(0xFFC62828);
    final message = widget.message;
    return Positioned(
      top: MediaQuery.paddingOf(context).top + 8,
      left: 20,
      right: 20,
      child: Material(
        key: const ValueKey('job-cancelled-banner'),
        color: themed(0xFFFDECEA),
        elevation: 6,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: widget.onClose,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: danger,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppLocalizedText(
                        'cancel_job_done'.tr(),
                        style: TextStyle(
                          fontSize: Fonts.sizeBold,
                          fontWeight: FontWeight.w700,
                          color: danger,
                        ),
                      ),
                      AppLocalizedText(
                        message ?? 'cancel_job_banner_body'.tr(),
                        translate: false,
                        style: TextStyle(
                          fontSize: Fonts.sizeRegular,
                          color: colorregulartext,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
