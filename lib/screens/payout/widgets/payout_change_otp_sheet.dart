import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../kyc/provider/bank_details_provider.dart';

/// DP-20: confirms a payout account change with an OTP sent to the login
/// phone. Pops true once the code is verified.
class PayoutChangeOtpSheet extends StatefulWidget {
  const PayoutChangeOtpSheet({super.key, required this.provider});
  final BankDetailsProvider provider;

  /// Shows the sheet; true when the OTP was verified.
  static Future<bool> show(
    BuildContext context,
    BankDetailsProvider provider,
  ) async =>
      await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: colorSurface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
        builder: (_) => PayoutChangeOtpSheet(provider: provider),
      ) ==
      true;

  @override
  State<PayoutChangeOtpSheet> createState() => _PayoutChangeOtpSheetState();
}

class _PayoutChangeOtpSheetState extends State<PayoutChangeOtpSheet> {
  static const _resendAfter = 30;

  final _otp = TextEditingController();
  bool _sending = true;
  bool _verifying = false;
  String? _error;
  int _wait = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _send();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otp.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    final error = await widget.provider.requestChangeOtp();
    if (!mounted) return;
    setState(() {
      _sending = false;
      _error = error;
    });
    if (error == null) _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _wait = _resendAfter);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _wait <= 1) {
        timer.cancel();
        if (mounted) setState(() => _wait = 0);
        return;
      }
      setState(() => _wait--);
    });
  }

  Future<void> _verify() async {
    if (_otp.text.length != 5) {
      setState(() => _error = 'payout_change_otp_invalid');
      return;
    }
    setState(() {
      _verifying = true;
      _error = null;
    });
    final error = await widget.provider.verifyChangeOtp(_otp.text);
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _verifying = false;
      _error = error;
    });
  }

  String get _maskedPhone {
    final phone = widget.provider.loginPhone;
    return phone.length < 4
        ? phone
        : '+91 ••••••${phone.substring(phone.length - 4)}';
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      22,
      18,
      22,
      22 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.lock_outline_rounded, color: colorsecondary),
            const SizedBox(width: 8),
            AppLocalizedText(
              'payout_change_otp_title'.tr(),
              style: TextStyle(
                fontSize: Fonts.sizeTitle,
                fontWeight: FontWeight.w700,
                color: colorregulartext,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        AppLocalizedText(
          'payout_change_otp_body'.tr(args: [_maskedPhone]),
          style: TextStyle(
            fontSize: Fonts.sizeRegular,
            height: 1.4,
            color: colorRegularSubText,
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const ValueKey('payout-change-otp'),
          controller: _otp,
          autofocus: true,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          maxLength: 5,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          onSubmitted: (_) => _verify(),
          style: TextStyle(
            fontSize: Fonts.sizeHeading,
            letterSpacing: 12,
            fontWeight: FontWeight.w700,
            color: colorregulartext,
          ),
          decoration: const InputDecoration(counterText: '', hintText: '•••••'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 6),
          AppLocalizedText(
            _error!.tr(),
            style: TextStyle(fontSize: Fonts.sizeRegular, color: error),
          ),
        ],
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _sending || _wait > 0 ? null : _send,
            child: AppLocalizedText(
              _wait > 0
                  ? 'payout_change_otp_resend_in'.tr(args: ['$_wait'])
                  : 'payout_change_otp_resend'.tr(),
            ),
          ),
        ),
        const SizedBox(height: 4),
        MovezoPrimaryButton(
          label: (_verifying ? 'please_wait' : 'payout_change_otp_verify').tr(),
          onPressed: _sending || _verifying ? null : _verify,
        ),
      ],
    ),
  );
}
