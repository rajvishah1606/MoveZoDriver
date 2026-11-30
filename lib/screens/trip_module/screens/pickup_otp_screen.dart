import '../widgets/cancel_job_sheet.dart';
import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../models/trip_offer_data.dart';
import '../provider/trip_provider.dart';
import '../widgets/trip_components.dart';
import '../widgets/pickup_otp_help_sheet.dart';
import 'loading_checklist_screen.dart';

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
  static const _otpLength = 5;

  @override
  void initState() {
    super.initState();
    // After reopening the app: the saved arrival time for the waiting timer.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<TripProvider>().loadPickupArrivedAt(widget.tripId);
      }
    });
  }

  /// DA-17: the last OTP was wrong (red boxes + attempts left).
  bool _wrong = false;

  /// DA-17: matched: green tick, then on to the Loading Checklist.
  bool _verified = false;

  Future<void> _verify() async {
    if (_otp.length != _otpLength) {
      return _error('Enter the complete 5 digit OTP');
    }
    final provider = context.read<TripProvider>();
    final success = await provider.verifyPickupOtp(
      tripId: widget.tripId,
      otp: _otp,
    );
    // Cancelled meanwhile: the trip lock says so and leaves the screen.
    if (!mounted || provider.isCancelledElsewhere(widget.tripId)) return;
    if (success) {
      setState(() => _verified = true);
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (mounted) _openChecklist();
      return;
    }
    if (provider.pickupOtpWrong || provider.isPickupOtpLocked(widget.tripId)) {
      setState(() => _wrong = true);
      return;
    }
    _error(provider.errorMessage ?? 'OTP verification failed');
  }

  Future<void> _resend() async {
    final provider = context.read<TripProvider>();
    final ok = await provider.resendPickupOtp(widget.tripId);
    if (!mounted) return;
    if (ok) {
      setState(() => _wrong = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: AppLocalizedText('pickup_help_resend_requested'.tr()),
        ),
      );
    } else {
      _error(provider.errorMessage ?? 'Unable to resend OTP. Try again.');
    }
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
    // Waiting time runs from arrival at the pickup (server time if sent).
    final arrivedAt =
        TripOfferData(
          provider.dataForTrip(widget.tripId, widget.offerData),
        ).pickupArrivedAt ??
        provider.pickupArrivedAt(widget.tripId);
    return TripFlowLock(
      tripId: widget.tripId,
      loadId: TripOfferData(widget.offerData).loadId,
      child: Scaffold(
        backgroundColor: colorbackground,
        // Verify OTP is pinned at the bottom like "I Have Arrived", and
        // stays disabled until all 5 digits are in.
        bottomNavigationBar: _verified
            ? null
            : TripBottomBar(
                children: [
                  PickupWaitingCard(
                    arrivedAt: arrivedAt,
                    tripId: widget.tripId,
                  ),
                  if (!locked) ...[
                    const SizedBox(height: 10),
                    TripPrimaryButton(
                      key: const ValueKey('pickup-otp-verify'),
                      label: 'Verify OTP',
                      height: 48,
                      loading: provider.isLoading,
                      onPressed: _otp.length == _otpLength ? _verify : null,
                    ),
                  ],
                ],
              ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(25, 4, 25, 22),
            child: SingleChildScrollView(
              child: Column(
                children: [
                  const TripPageHeader(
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
                          length: _otpLength,
                          hasError: _wrong && !locked,
                          success: _verified,
                          enabled: !locked && !_verified,
                          onChanged: (value) => setState(() {
                            _otp = value;
                            if (value.isNotEmpty) _wrong = false;
                          }),
                        ),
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
                        const SizedBox(height: 22),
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
                            loading: provider.isLoading,
                            onResend: _resend,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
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
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                      ),
                      onPressed: provider.isLoading || _verified ? null : _help,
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
                  // Cancel the job (with its penalty shown first) stays
                  // available after arriving, until the OTP is verified.
                  if (!_verified) ...[
                    const SizedBox(height: 16),
                    TripSupportActions(
                      tripId: widget.tripId,
                      tripData: provider.dataForTrip(
                        widget.tripId,
                        widget.offerData,
                      ),
                      onCancelTap: () => CancelJobSheet.show(
                        context,
                        tripId: widget.tripId,
                        offer: TripOfferData(widget.offerData),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _error(String message) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: AppLocalizedText(message),
      behavior: SnackBarBehavior.floating,
      backgroundColor: Colors.red.shade700,
    ),
  );
}

/// DA-17: too many wrong OTPs. Only a resent OTP (or the help options)
/// can continue.
class _LockedOtp extends StatelessWidget {
  const _LockedOtp({required this.loading, required this.onResend});

  final bool loading;
  final VoidCallback onResend;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('pickup-otp-locked'),
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: themed(0xFFFDECEA),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: themed(0xFFD32F2F)),
    ),
    child: Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lock_rounded, color: themed(0xFFB71C1C), size: 20),
            const SizedBox(width: 6),
            Flexible(
              child: AppLocalizedText(
                'pickup_otp_locked'.tr(),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: themed(0xFFB71C1C),
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TripPrimaryButton(
          label: 'pickup_help_resend'.tr(),
          height: 44,
          loading: loading,
          onPressed: onResend,
        ),
      ],
    ),
  );
}
