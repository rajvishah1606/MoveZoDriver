import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../settings/data/help_support_api.dart';
import '../../settings/screens/help_support_screen.dart';
import '../screens/trip_chat_screen.dart';
import '../../../core/constants/design_metrics.dart';

/// "Call Movezo support" once the trip is under way, when it can no longer be
/// cancelled: opens the app's chat screen for the trip. Without a trip it
/// dials the support number from Help & Support, else opens that screen.
class CallSupportButton extends StatefulWidget {
  const CallSupportButton({super.key, this.api, this.tripId, this.orderId});

  /// The trip whose chat opens.
  final String? tripId;
  final String? orderId;

  /// Tests pass their own.
  final HelpSupportApi? api;

  @override
  State<CallSupportButton> createState() => _CallSupportButtonState();
}

class _CallSupportButtonState extends State<CallSupportButton> {
  bool _busy = false;

  Future<void> _call() async {
    if (_busy) return;
    final trip = widget.tripId;
    if (trip != null && trip.isNotEmpty) {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => TripChatScreen(
            tripId: trip,
            orderId: widget.orderId,
            title: 'Movezo Support',
          ),
        ),
      );
      return;
    }
    setState(() => _busy = true);
    var dialled = false;
    try {
      final topics = await (widget.api ?? HelpSupportApi()).topics();
      final phone = topics
          .map((topic) => topic.phone.replaceAll(RegExp(r'[^0-9+]'), ''))
          .firstWhere((phone) => phone.isNotEmpty, orElse: () => '');
      if (phone.isNotEmpty) {
        dialled = await launchUrl(Uri(scheme: 'tel', path: phone));
      }
    } catch (error) {}
    if (!mounted) return;
    setState(() => _busy = false);
    if (!dialled) {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const HelpSupportScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    child: OutlinedButton.icon(
      key: const ValueKey('call-movezo-support'),
      onPressed: _busy ? null : _call,
      style: OutlinedButton.styleFrom(
        foregroundColor: colorregulartext,
        side: BorderSide(color: colorsecondary),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
        ),
      ),
      icon: Icon(Icons.support_agent_rounded, size: 18, color: colorsecondary),
      label: AppLocalizedText(
        'call_movezo_support'.tr(),
        style: const TextStyle(
          fontSize: Fonts.sizeRegular,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}
