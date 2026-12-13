import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'dart:async';
import 'dart:io';
import 'package:easy_localization/easy_localization.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/widgets/in_app_camera.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../driver/provider/driver_socket_provider.dart';
import '../models/trip_offer_data.dart';
import '../provider/trip_provider.dart';
import '../widgets/trip_components.dart';
import 'delivery_verification_screen.dart';
import 'package:movezodriver/core/constants/common_font.dart';

class ReceiverVerificationScreen extends StatefulWidget {
  const ReceiverVerificationScreen({
    super.key,
    required this.tripId,
    required this.offerData,
  });
  final String tripId;
  final Map<String, dynamic> offerData;
  @override
  State<ReceiverVerificationScreen> createState() =>
      _ReceiverVerificationScreenState();
}

class _ReceiverVerificationScreenState
    extends State<ReceiverVerificationScreen> {
  String otp = '';
  String? _validationMessage;
  bool _resending = false;
  StreamSubscription<Map<String, dynamic>>? _otpSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<TripProvider>().refreshActiveTrip(widget.tripId);
      context.read<TripProvider>().loadOtpAttempts(widget.tripId);
      _otpSubscription = context
          .read<DriverSocketProvider>()
          .chatSocket
          .deliveryOtpEvents
          .listen((event) {
            final id = (event['tripId'] ?? event['trip_id'])?.toString();
            if (mounted && id == widget.tripId) {
              // Refresh recipient details; never auto-fill or verify a server OTP.
              context.read<TripProvider>().refreshActiveTrip(widget.tripId);
            }
          });
    });
  }

  @override
  void dispose() {
    _otpSubscription?.cancel();
    super.dispose();
  }

  Future<void> _resendOtp() async {
    final provider = context.read<TripProvider>();
    if (_resending || provider.isLoading) return;
    setState(() {
      _resending = true;
      _validationMessage = null;
    });
    final success = await provider.resendDeliveryOtp(widget.tripId);
    if (!mounted) return;
    setState(() {
      _resending = false;
      if (!success) {
        _validationMessage =
            provider.errorMessage ?? 'Unable to resend the delivery OTP.';
      }
    });
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: AppLocalizedText(
            provider.deliveryOtpResendResult['message']?.toString() ??
                'Delivery OTP resend requested.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final socket = context.watch<DriverSocketProvider>();
    final initialData = context.watch<TripProvider>().dataForTrip(
      widget.tripId,
      widget.offerData,
    );
    final tripData = socket.dataForTrip(widget.tripId, initialData);
    final offer = TripOfferData(tripData);
    return TripFlowLock(
      tripId: widget.tripId,
      loadId: TripOfferData(widget.offerData).loadId,
      child: Scaffold(
        backgroundColor: colorbackground,
        // In the body, not a bottom bar, so it stays above the keyboard.
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(25, 4, 25, 20),
                  children: [
                    TripPageHeader(
                      showBack: false,
                      title: 'Receiver Verification',
                      subtitle: 'Shipment in Progress',
                    ),
                    const SizedBox(height: 10),
                    ShipmentProgressCard(
                      offer: offer,
                      tripId: widget.tripId,
                      currentStep:
                          socket.stepForTrip(widget.tripId) ??
                          DriverSocketProvider.tripStep(
                            offer.raw['tripStatus']?.toString() ??
                                offer.raw['status']?.toString(),
                          ) ??
                          3,
                    ),
                    const SizedBox(height: 12),
                    TripReceiverDetails(offer: offer),
                    const SizedBox(height: 18),
                    // DA-21 step 3: delivery OTP, or the receiver's signature on
                    // orders the backend marks for it (large orders).
                    if (offer.requiresSignature)
                      _ReceiverSignature(
                        onContinue: (signaturePath) => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => DeliveryVerificationScreen(
                              tripId: widget.tripId,
                              offerData: {
                                ...tripData,
                                'signaturePath': signaturePath,
                              },
                            ),
                          ),
                        ),
                      )
                    else ...[
                      AppLocalizedText(
                        'Enter the 5 Digit OTP to verify receiver',
                        style: TextStyle(
                          fontSize: Fonts.sizeBold,
                          fontWeight: FontWeight.w700,
                          color: colorregulartext,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colorSurface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          children: [
                            TripOtpFields(
                              length: 5,
                              enabled: !context
                                  .watch<TripProvider>()
                                  .isDeliveryOtpLocked(widget.tripId),
                              onChanged: (value) {
                                otp = value;
                                if (_validationMessage != null) {
                                  setState(() => _validationMessage = null);
                                }
                              },
                            ),
                            if (_validationMessage != null) ...[
                              const SizedBox(height: 9),
                              AppLocalizedText(
                                _validationMessage!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: error,
                                  fontSize: Fonts.sizeRegular,
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            if (context
                                .watch<TripProvider>()
                                .isDeliveryOtpLocked(widget.tripId))
                              AppLocalizedText(
                                'delivery_otp_locked'.tr(),
                                key: const ValueKey('delivery-otp-locked'),
                                translate: false,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: error,
                                  fontSize: Fonts.sizeRegular,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                AppLocalizedText(
                                  "Haven't received any OTP yet? ",
                                  style: TextStyle(
                                    color: colorRegularSubText,
                                    fontSize: Fonts.sizeRegular,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                                GestureDetector(
                                  onTap:
                                      _resending ||
                                          context
                                              .watch<TripProvider>()
                                              .isLoading
                                      ? null
                                      : _resendOtp,
                                  child: AppLocalizedText(
                                    _resending ? 'Sending…' : 'Send Again!',
                                    style: TextStyle(
                                      color: colorsecondary,
                                      fontSize: Fonts.sizeBold,
                                      fontWeight: FontWeight.w700,
                                      decoration: TextDecoration.underline,
                                      decorationColor: colorsecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    TripSupportActions(
                      tripId: widget.tripId,
                      tripData: tripData,
                    ),
                  ],
                ),
              ),
              if (!offer.requiresSignature)
                TripBottomBar(
                  children: [
                    TripPrimaryButton(
                      label: 'Verify OTP',
                      loading: context.watch<TripProvider>().isLoading,
                      onPressed:
                          context.watch<TripProvider>().isDeliveryOtpLocked(
                            widget.tripId,
                          )
                          ? null
                          : () async {
                              if (otp.length != 5) {
                                setState(() {
                                  _validationMessage =
                                      'Enter the complete 5 digit OTP.';
                                });
                                return;
                              }
                              final provider = context.read<TripProvider>();
                              final verified = await provider.verifyDeliveryOtp(
                                tripId: widget.tripId,
                                deliveryOtp: otp,
                              );
                              if (!mounted) return;
                              if (!verified) {
                                setState(() {
                                  _validationMessage =
                                      provider.errorMessage ??
                                      'Unable to verify the delivery OTP.';
                                });
                                return;
                              }
                              await provider.saveDeliveryOtp(
                                widget.tripId,
                                otp,
                              );
                              await provider.saveResumeStage(
                                widget.tripId,
                                TripResumeStage.deliveryVerification,
                              );
                              if (!context.mounted) return;
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => DeliveryVerificationScreen(
                                    tripId: widget.tripId,
                                    offerData: {
                                      ...tripData,
                                      'deliveryOtp': otp,
                                      'deliveryOtpVerified': true,
                                    },
                                  ),
                                ),
                              );
                            },
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// DA-21: a photo of the receiver's signature, for signature orders.
class _ReceiverSignature extends StatefulWidget {
  const _ReceiverSignature({required this.onContinue});

  final ValueChanged<String> onContinue;

  @override
  State<_ReceiverSignature> createState() => _ReceiverSignatureState();
}

class _ReceiverSignatureState extends State<_ReceiverSignature> {
  XFile? _signature;

  Future<void> _capture() async {
    final image = await pickPhoto(
      context,
      ImageSource.camera,
      picker: ImagePicker(),
      imageQuality: 75,
      maxWidth: 1600,
    );
    if (image != null && mounted) setState(() => _signature = image);
  }

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey('receiver-signature'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppLocalizedText(
        'Receiver Signature',
        style: TextStyle(
          fontSize: Fonts.sizeBold,
          fontWeight: FontWeight.w700,
          color: colorregulartext,
        ),
      ),
      const SizedBox(height: 4),
      AppLocalizedText(
        'delivery_signature_hint'.tr(),
        style: TextStyle(
          fontSize: Fonts.sizeRegular,
          color: colorRegularSubText,
        ),
      ),
      const SizedBox(height: 12),
      InkWell(
        onTap: _capture,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 150,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: colorSurface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colorAppBarButtonBorder),
          ),
          child: _signature == null
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.draw_outlined, color: colorRegularSubText),
                    const SizedBox(height: 6),
                    AppLocalizedText(
                      'delivery_signature_capture'.tr(),
                      style: TextStyle(
                        fontSize: Fonts.sizeRegular,
                        color: colorRegularSubText,
                      ),
                    ),
                  ],
                )
              : Image.file(File(_signature!.path), fit: BoxFit.cover),
        ),
      ),
      const SizedBox(height: 14),
      TripPrimaryButton(
        label: 'Continue',
        onPressed: _signature == null
            ? null
            : () => widget.onContinue(_signature!.path),
      ),
    ],
  );
}
