import 'package:movezodriver/core/widgets/movezo_primary_button.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:provider/provider.dart';
import '../models/trip_offer_data.dart';
import '../provider/trip_provider.dart';
import '../screens/support_dispute_screen.dart';
import 'customer_dialer.dart';
import '../../../core/widgets/movezo_dialog.dart';

/// DP-08. No alternate-recipient request or local support bypass is permitted.
class PickupOtpHelpSheet extends StatefulWidget {
  const PickupOtpHelpSheet({
    super.key,
    required this.tripId,
    required this.offerData,
  });
  final String tripId;
  final Map<String, dynamic> offerData;
  @override
  State<PickupOtpHelpSheet> createState() => _PickupOtpHelpSheetState();
}

class _PickupOtpHelpSheetState extends State<PickupOtpHelpSheet> {
  bool _busy = false;
  String? _message;

  Future<void> _action(Future<String> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final message = await action();
      if (mounted) setState(() => _message = message);
    } catch (_) {
      if (mounted) setState(() => _message = 'pickup_help_action_failed'.tr());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TripProvider>();
    final offer = TripOfferData(
      provider.dataForTrip(widget.tripId, widget.offerData),
    );
    final receiver = offer.receiverPhone;
    final site = offer.gateContactPhone;
    final contact = receiver != '—' && receiver.isNotEmpty ? receiver : site;
    final disabled = _busy || provider.isLoading;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          25,
          16,
          25,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'pickup_help_title'.tr(),
                    style: const TextStyle(
                      fontSize: Fonts.sizeTitle,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context, false),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Text('pickup_help_no_bypass'.tr()),
            if (_busy) const LinearProgressIndicator(),
            ExpansionTile(
              initiallyExpanded: true,
              tilePadding: EdgeInsets.zero,
              title: Text('pickup_help_not_received'.tr()),
              children: [
                Text('pickup_help_resend_note'.tr()),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      key: const ValueKey('pickup-help-resend'),
                      onPressed: disabled
                          ? null
                          : () => _action(() async {
                              final ok = await provider.resendPickupOtp(
                                widget.tripId,
                              );
                              return ok
                                  ? 'pickup_help_resend_requested'.tr()
                                  : (provider.errorMessage ??
                                            'pickup_help_action_failed')
                                        .tr();
                            }),
                      child: Text('pickup_help_resend'.tr()),
                    ),
                    TextButton(
                      onPressed: disabled
                          ? null
                          : () => dialCustomer(
                              context,
                              tripId: widget.tripId,
                              offerData: widget.offerData,
                            ),
                      child: Text('pickup_help_call'.tr()),
                    ),
                  ],
                ),
              ],
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('pickup_help_absent'.tr()),
              children: [
                Text(
                  'pickup_help_contact'.tr(
                    args: [
                      contact.isEmpty || contact == '—'
                          ? 'pickup_help_contact_missing'.tr()
                          : contact,
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text('pickup_help_customer_confirmation'.tr()),
                Text('pickup_help_contact_unavailable'.tr()),
              ],
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('pickup_help_not_accepted'.tr()),
              children: [
                Text('pickup_help_support_process'.tr()),
                TextButton(
                  onPressed: () => showMovezoDialog<void>(
                    context,
                    title: 'pickup_help_support'.tr(),
                    message: 'pickup_help_support_unavailable'.tr(),
                    actions: [
                      MovezoDialogAction(
                        label: 'ok'.tr(),
                        value: null,
                        primary: true,
                      ),
                    ],
                  ),
                  child: Text('pickup_help_support'.tr()),
                ),
              ],
            ),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  _message!,
                  key: const ValueKey('pickup-help-message'),
                ),
              ),
            MovezoOutlinedButton(
              label: 'pickup_help_check_status'.tr(),
              onPressed: disabled
                  ? null
                  : () => _action(() async {
                      final verified = await provider.confirmPickupVerification(
                        widget.tripId,
                      );
                      if (verified && context.mounted) {
                        Navigator.pop(context, true);
                      }
                      return verified
                          ? 'pickup_help_verified'.tr()
                          : 'pickup_help_pending'.tr();
                    }),
            ),
            // DA-17: the other way out when the OTP cannot be verified.
            TextButton.icon(
              key: const ValueKey('pickup-help-dispute'),
              onPressed: disabled
                  ? null
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => SupportDisputeScreen(
                          tripId: widget.tripId,
                          offerData: widget.offerData,
                        ),
                      ),
                    ),
              icon: const Icon(Icons.report_problem_outlined),
              label: Text('btn_raise_dispute'.tr()),
            ),
          ],
        ),
      ),
    );
  }
}
