import 'package:movezodriver/core/widgets/app_localized_text.dart';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_text_styles.dart';
import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/constants/design_metrics.dart';
import '../../../core/constants/otp_origin.dart';
import '../../../core/routes/app_navigator.dart';
import '../../../core/routes/app_pages.dart';
import '../../../core/utils/phone_number_utils.dart';
import '../../../core/widgets/movezo_auth_header.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../../core/widgets/movezo_text_field.dart';
import '../provider/otp_provider.dart';

class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key});

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  bool _showError = false;
  bool _didInitializeOtp = false;
  late final OtpProvider _otp;
  String _phone = '';
  OtpOrigin _origin = OtpOrigin.login;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final arguments = ModalRoute.of(context)?.settings.arguments;
    if (arguments is Map && arguments['phone'] is String) {
      final value = arguments['phone'] as String;
      if (value.isNotEmpty) _phone = value;
      _origin = OtpOrigin.from(arguments['origin']);
    }
    if (!_didInitializeOtp) {
      _otp = context.read<OtpProvider>();
      _otp.clearOtp();
      _didInitializeOtp = true;
      // The code was just sent: "Send Again" waits 30 seconds. Started after
      // this frame so no listener is notified while building.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _otp.startResendTimer();
      });
    }
  }

  @override
  void dispose() {
    // The provider outlives this screen: don't leave its timer running.
    _otp.stopResendTimer();
    super.dispose();
  }

  /// The OTP screen replaced the screen it came from, so going back opens
  /// that one again: Login, or the sign-up form.
  void _goBack() {
    AppNavigator.pushReplacement(
      context,
      _origin == OtpOrigin.registration ? Routes.signupDetails : Routes.login,
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OtpProvider>();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goBack();
      },
      child: Scaffold(
        backgroundColor: colorbackground,
        body: SafeArea(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(25, 0, 25, 28),
            child: AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: IconButton(
                        onPressed: _goBack,
                        icon: const Icon(Icons.chevron_left_rounded),
                        constraints: const BoxConstraints.tightFor(
                          width: 32,
                          height: 32,
                        ),
                        padding: EdgeInsets.zero,
                        style: IconButton.styleFrom(
                          backgroundColor: colorSurface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              DesignMetrics.fieldRadius,
                            ),
                            side: BorderSide(color: colorborder),
                          ),
                        ),
                      ),
                    ),
                  ),
                  MovezoAuthHeader(
                    title: 'enter_otp'.tr(),
                    // Only the last 4 digits are shown.
                    subtitle: 'otp_sent_to'.tr(
                      namedArgs: {'phone': PhoneNumberUtils.masked(_phone)},
                    ),
                    subtitleMaxLines: 2,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(5, (index) {
                      final focusNode = provider.otpFocusNodes[index];
                      return AnimatedBuilder(
                        animation: focusNode,
                        builder: (context, child) {
                          final hasFocus = focusNode.hasFocus;
                          return AnimatedContainer(
                            key: ValueKey('otp-box-$index'),
                            duration: const Duration(milliseconds: 150),
                            curve: Curves.easeOut,
                            width: 50.8,
                            height: 48,
                            padding: const EdgeInsets.all(1),
                            decoration: BoxDecoration(
                              color: hasFocus ? null : colorborder,
                              gradient: hasFocus ? primaryGradient : null,
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: hasFocus
                                  ? [
                                      BoxShadow(
                                        color: colorborder,
                                        blurRadius: 0,
                                        spreadRadius: 2,
                                      ),
                                    ]
                                  : const [],
                            ),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: colorSurface,
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: child,
                            ),
                          );
                        },
                        child: Center(
                          // Backspace on an empty box moves back and clears
                          // the previous digit (no text change fires then).
                          child: Focus(
                            canRequestFocus: false,
                            skipTraversal: true,
                            onKeyEvent: (_, event) {
                              if (event is KeyDownEvent &&
                                  event.logicalKey ==
                                      LogicalKeyboardKey.backspace &&
                                  index > 0 &&
                                  provider.otpControllers[index].text.isEmpty) {
                                provider.otpControllers[index - 1].clear();
                                provider.otpFocusNodes[index - 1]
                                    .requestFocus();
                                return KeyEventResult.handled;
                              }
                              return KeyEventResult.ignored;
                            },
                            child: MovezoTextField(
                              controller: provider.otpControllers[index],
                              focusNode: focusNode,
                              keyboardType: TextInputType.number,
                              textInputAction: index == 4
                                  ? TextInputAction.done
                                  : TextInputAction.next,
                              autofillHints: index == 0
                                  ? const [AutofillHints.oneTimeCode]
                                  : null,
                              textAlign: TextAlign.center,
                              textAlignVertical: TextAlignVertical.center,
                              // Medium-size, regular-weight OTP digits.
                              style: AppTextStyles.regular.copyWith(
                                fontSize: 18,
                                height: 1.2,
                                color: colorregulartext,
                              ),
                              decoration: const InputDecoration(
                                isCollapsed: true,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                disabledBorder: InputBorder.none,
                                errorBorder: InputBorder.none,
                                focusedErrorBorder: InputBorder.none,
                                contentPadding: EdgeInsets.zero,
                              ),
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(1),
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              onChanged: (value) {
                                if (value.isNotEmpty && index < 4) {
                                  FocusScope.of(context).requestFocus(
                                    provider.otpFocusNodes[index + 1],
                                  );
                                } else if (value.isEmpty && index > 0) {
                                  FocusScope.of(context).requestFocus(
                                    provider.otpFocusNodes[index - 1],
                                  );
                                }
                                if (_showError) {
                                  setState(() => _showError = false);
                                }
                              },
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 16),
                  MovezoPrimaryButton(
                    label: provider.isLoading
                        ? 'please_wait'.tr()
                        : 'verify_otp'.tr(),
                    onPressed: provider.isLoading ? null : _verifyOtp,
                    height: 45,
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      // 30 seconds of "Resend OTP in 00:30", then the prompt
                      // with "Send Again!".
                      child: provider.resendSecondsLeft > 0
                          ? _resendCountdown(provider)
                          : _sendAgain(provider),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _verifyOtp() async {
    final provider = context.read<OtpProvider>();
    if (!provider.isOtpComplete) {
      setState(() => _showError = true);
      _showErrorSnackBar('otp_incomplete'.tr());
      final emptyIndex = provider.otpControllers.indexWhere(
        (controller) => controller.text.isEmpty,
      );
      provider.otpFocusNodes[emptyIndex < 0 ? 0 : emptyIndex].requestFocus();
      return;
    }
    FocusScope.of(context).unfocus();
    if (_phone.isEmpty) {
      _showErrorSnackBar('phone_missing'.tr());
      return;
    }
    final success = await provider.verifyOtp(phone: _phone, otp: provider.otp);
    if (!mounted) return;
    if (success) {
      AppNavigator.pushReplacement(
        context,
        _origin.requiresKyc ? Routes.kycOnboarding : Routes.driverHome,
      );
    } else {
      setState(() => _showError = true);
      _showErrorSnackBar(provider.errorMessage ?? 'network_error'.tr());
    }
  }

  void _showErrorSnackBar(String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: AppLocalizedText(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.redAccent,
        ),
      );
  }

  Future<void> _resendOtp() async {
    final provider = context.read<OtpProvider>();
    if (!provider.canResend) return;
    if (_phone.isEmpty) {
      _showErrorSnackBar('phone_missing'.tr());
      return;
    }
    final sent = await provider.resendOtp(
      phone: _phone,
      // The app locale (EasyLocalization feeds it to MaterialApp).
      language: Localizations.localeOf(context).languageCode,
    );
    if (!mounted) return;
    if (sent) {
      setState(() => _showError = false);
      provider.otpFocusNodes.first.requestFocus();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: AppLocalizedText('ui_otp_sent_again'.tr()),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } else {
      _showErrorSnackBar(provider.errorMessage ?? 'network_error'.tr());
    }
  }

  /// "Resend OTP in 00:30", the time in bold primary.
  Widget _resendCountdown(OtpProvider provider) {
    final time = provider.resendCountdownLabel;
    final text = 'otp_resend_in'.tr(args: [time]);
    final start = text.lastIndexOf(time);
    final base = TextStyle(
      color: colorregulartext,
      fontSize: Fonts.sizeRegular,
      fontWeight: FontWeight.w400,
      height: 15 / 13,
    );
    return Text.rich(
      TextSpan(
        style: base,
        children: start < 0
            ? [TextSpan(text: text)]
            : [
                TextSpan(text: text.substring(0, start)),
                TextSpan(
                  text: time,
                  style: TextStyle(
                    color: colorPrimary,
                    fontWeight: FontWeight.w700,
                    // Equal-width digits: the text doesn't jitter each second.
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                TextSpan(text: text.substring(start + time.length)),
              ],
      ),
      key: const ValueKey('otp-resend-countdown'),
      textAlign: TextAlign.center,
    );
  }

  /// "Haven't received any OTP yet? Send Again!"
  Widget _sendAgain(OtpProvider provider) {
    final enabled = provider.canResend;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        AppLocalizedText(
          'otp_not_received_short'.tr(),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: colorregulartext,
            fontSize: Fonts.sizeRegular,
            fontWeight: FontWeight.w400,
            height: 15 / 13,
          ),
        ),
        const SizedBox(width: 4),
        Semantics(
          button: true,
          enabled: enabled,
          child: GestureDetector(
            key: const ValueKey('otp-send-again'),
            behavior: HitTestBehavior.opaque,
            onTap: enabled ? _resendOtp : null,
            child: AppLocalizedText(
              'send_again'.tr(),
              style: TextStyle(
                // Greyed while the request is in flight.
                color: enabled ? colorPrimary : colorRegularSubText,
                fontSize: Fonts.sizeBold,
                fontWeight: FontWeight.w700,
                fontFamily: Fonts.satoshiRegular,
                height: 15 / 13,
                decoration: TextDecoration.underline,
                decorationColor: enabled ? colorPrimary : colorRegularSubText,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
