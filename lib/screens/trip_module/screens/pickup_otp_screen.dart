import '../../../core/widgets/field_error_text.dart';
import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/constants/common_images.dart';
import '../models/trip_offer_data.dart';
import '../provider/trip_provider.dart';
import '../widgets/auto_pickup_waiting_card.dart';
import '../widgets/cancel_job_sheet.dart';
import '../widgets/customer_dialer.dart';
import '../widgets/trip_components.dart';
import '../widgets/pickup_otp_help_sheet.dart';
import 'loading_checklist_screen.dart';
import '../../../core/constants/design_metrics.dart';

class PickupOtpScreen extends StatefulWidget {
  const PickupOtpScreen({
    super.key,
    required this.tripId,
    required this.offerData,
  });
  final String tripId;
  final Map<String, dynamic> offerData;
  @override
  State<PickupOtpScreen> createState() => _PickupOtpScreenState();
}

class _PickupOtpScreenState extends State<PickupOtpScreen> {
  String _otp = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<TripProvider>().loadOtpAttempts(widget.tripId);
      }
    });
  }

  /// DA-17: the last OTP was wrong (red boxes + attempts left).
  bool _wrong = false;

  /// DA-17: matched: green tick, then on to the Loading Checklist.
  bool _verified = false;
  String? _otpError;

  Future<void> _verify() async {
    if (_otp.length != 5) {
      setState(() => _otpError = 'trip_stop_otp_incomplete'.tr());
      return;
    }
    final provider = context.read<TripProvider>();
    // A Scheduled trip starts from the slot's start, not before.
    final offer = TripOfferData(
      provider.dataForTrip(widget.tripId, widget.offerData),
    );
    final slotStart = offer.scheduledAt;
    if (offer.isScheduled &&
        slotStart != null &&
        DateTime.now().isBefore(slotStart)) {
      setState(
        () => _otpError = 'pickup_otp_too_early'.tr(
          args: [TripOfferData.clockLabel(slotStart)],
        ),
      );
      return;
    }
    final success = await provider.verifyPickupOtp(
      tripId: widget.tripId,
      otp: _otp,
    );
    // Cancelled meanwhile: the trip lock says so and leaves the screen.
    if (!mounted || provider.isCancelledElsewhere(widget.tripId)) return;
    if (success) {
      setState(() => _verified = true);
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (!mounted) return;
      _openChecklist();
      return;
    }
    if (provider.pickupOtpWrong || provider.isPickupOtpLocked(widget.tripId)) {
      setState(() => _wrong = true);
      return;
    }
    setState(
      () => _otpError = provider.errorMessage ?? 'OTP verification failed',
    );
  }

  void _openChecklist() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => LoadingChecklistScreen(
          tripId: widget.tripId,
          offerData: widget.offerData,
        ),
      ),
    );
  }

  Future<void> _help() async {
    final verified = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => PickupOtpHelpSheet(
        tripId: widget.tripId,
        offerData: widget.offerData,
      ),
    );
    if (mounted && verified == true) _openChecklist();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TripProvider>();
    final locked = provider.isPickupOtpLocked(widget.tripId);
    final attemptsLeft = provider.pickupOtpAttemptsLeft(widget.tripId);
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    // Waiting time runs from arrival at the pickup (server time if sent).
    final offer = TripOfferData(
      provider.dataForTrip(widget.tripId, widget.offerData),
    );
    return TripFlowLock(
      tripId: widget.tripId,
      loadId: TripOfferData(widget.offerData).loadId,
      child: Scaffold(
        backgroundColor: colorbackground,
        // The bar is in the body, not a bottom bar, so Verify OTP stays above
        // the keyboard.
        body: SafeArea(
          bottom: _verified,
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(25, 4, 25, 22),
                  child: Column(
                    children: [
                      TripPageHeader(
                        showBack: false,
                        title: 'Verify Trip',
                        subtitle: 'Shipment in Progress',
                      ),
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
                        decoration: BoxDecoration(
                          color: colorSurface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          children: [
                            if (locked && !_verified) ...[
                              const _LockedBanner(),
                              const SizedBox(height: 20),
                            ],
                            AppLocalizedText(
                              'Enter the 5 Digit OTP',
                              style: TextStyle(
                                fontFamily: Fonts.satoshiBold,
                                color: colorregulartext,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 7),
                            AppLocalizedText(
                              'Ask the customer for the OTP to verify pickup and start the trip.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: Fonts.sizeRegular,
                                color: colorregulartext,
                              ),
                            ),
                            const SizedBox(height: 24),
                            TripOtpFields(
                              key: const ValueKey('pickup-otp-fields'),
                              length: 5,
                              hasError: _wrong || locked,
                              success: _verified,
                              enabled: !locked && !_verified,
                              onChanged: (value) {
                                _otp = value;
                                if (value.isNotEmpty &&
                                    (_wrong || _otpError != null)) {
                                  setState(() {
                                    _wrong = false;
                                    _otpError = null;
                                  });
                                }
                              },
                            ),
                            if (_otpError != null)
                              Center(child: FieldErrorText(_otpError!)),
                            if (_wrong && !locked) ...[
                              const SizedBox(height: 10),
                              AppLocalizedText(
                                'pickup_otp_incorrect_${switch (attemptsLeft) {
                                      0 => 'zero',
                                      1 => 'one',
                                      _ => 'other',
                                    }}'
                                    .tr(args: ['$attemptsLeft']),
                                key: const ValueKey('pickup-otp-incorrect'),
                                translate: false,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: themed(0xFFD32F2F),
                                  fontSize: Fonts.sizeRegular,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                            if (_verified || locked) const SizedBox(height: 22),
                            if (_verified)
                              Row(
                                key: const ValueKey('pickup-otp-verified'),
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.check_circle_rounded,
                                    color: colorStatusGreen,
                                    size: 28,
                                  ),
                                  const SizedBox(width: 8),
                                  AppLocalizedText(
                                    'pickup_otp_verified'.tr(),
                                    style: TextStyle(
                                      color: colorStatusGreen,
                                      fontSize: Fonts.sizeBold + 2,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              )
                            else if (locked)
                              _LockedOtp(
                                onCall: () => dialCustomer(
                                  context,
                                  tripId: widget.tripId,
                                  offerData: widget.offerData,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      if (locked && !_verified)
                        TextButton(
                          onPressed: provider.isLoading ? null : _help,
                          child: AppLocalizedText(
                            'Unable to verify?',
                            style: TextStyle(
                              color: themed(0xFF262AC1),
                              fontSize: Fonts.sizeRegular,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.underline,
                              decorationColor: themed(0xFF262AC1),
                            ),
                          ),
                        )
                      else
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: OutlinedButton(
                            style: ButtonStyle(
                              side: WidgetStateProperty.all(
                                BorderSide(color: themed(0xFF262AC1), width: 1),
                              ),
                              shape: WidgetStateProperty.all(
                                RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    DesignMetrics.buttonRadius,
                                  ),
                                ),
                              ),
                            ),
                            onPressed: provider.isLoading || _verified
                                ? null
                                : _help,
                            child: AppLocalizedText(
                              'Unable to Verify?',
                              style: TextStyle(
                                color: colorregulartext,
                                fontSize: Fonts.sizeRegular,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      // DA-22: the driver is at the pickup, so cancelling here
                      // pauses the account (the sheet warns first).
                      if (!_verified) ...[
                        const SizedBox(height: 6),
                        TextButton(
                          key: const ValueKey('pickup-otp-cancel'),
                          onPressed: provider.isLoading
                              ? null
                              : () => CancelJobSheet.show(
                                  context,
                                  tripId: widget.tripId,
                                  offer: TripOfferData(
                                    provider.dataForTrip(
                                      widget.tripId,
                                      widget.offerData,
                                    ),
                                  ),
                                  reachedPickup: true,
                                ),
                          child: AppLocalizedText(
                            'cancel_job_button'.tr(),
                            style: TextStyle(
                              color: themed(0xFFC62828),
                              fontSize: Fonts.sizeRegular,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (!_verified)
                TripBottomBar(
                  children: [
                    if (!typing)
                      AutoPickupWaitingCard(
                        tripId: widget.tripId,
                        offer: offer,
                      ),
                    if (!locked) ...[
                      if (!typing) const SizedBox(height: 10),
                      TripPrimaryButton(
                        label: 'Verify OTP',
                        height: 48,
                        loading: provider.isLoading,
                        onPressed: _verify,
                      ),
                    ],
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// DA-17: too many wrong OTPs: red banner with the lock icon.
class _LockedBanner extends StatelessWidget {
  const _LockedBanner();

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('pickup-otp-locked'),
    width: double.infinity,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: themed(0xFFFDECEA),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: themed(0xFFF5C2BE)),
    ),
    child: Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: themed(0xFFE53935),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Image.asset(
            CommonImages.lock,
            color: Colors.white,
            width: 16,
            height: 16,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppLocalizedText(
                'pickup_otp_locked'.tr(
                  args: ['${TripProvider.pickupOtpMaxAttempts}'],
                ),
                translate: false,
                style: TextStyle(
                  color: themed(0xFFD32F2F),
                  fontSize: Fonts.sizeRegular,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              AppLocalizedText(
                'pickup_otp_locked_sub'.tr(),
                translate: false,
                style: TextStyle(
                  color: themed(0xFFD32F2F),
                  fontSize: Fonts.sizeRegular - 2,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// DA-17 locked footer: hint + Call Customer.
class _LockedOtp extends StatelessWidget {
  const _LockedOtp({required this.onCall});

  final VoidCallback onCall;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      AppLocalizedText(
        'pickup_otp_locked_hint'.tr(),
        translate: false,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: Fonts.sizeRegular - 1,
          color: colorRegularSubText,
        ),
      ),
      const SizedBox(height: 16),
      TripPrimaryButton(
        label: 'pickup_otp_call_customer'.tr(),
        height: 48,
        onPressed: onCall,
      ),
    ],
  );
}
