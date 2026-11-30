import '../../../core/constants/common_images.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../active_search/screens/active_job_search_screen.dart';
import '../provider/driver_socket_provider.dart';
import 'request_closed_overlay.dart';

/// A request's countdown ran out on this phone. The popup is shorter than the
/// server's offer, so "missed", "taken" or "cancelled" is only said when the
/// server agrees; a request that is still open just closes. Nothing is said
/// while the app is in the background or the phone is locked.
Future<void> explainTimedOutRequest(
  NavigatorState navigator,
  DriverSocketProvider socket,
  String loadId,
) async {
  bool away() {
    final state = WidgetsBinding.instance.lifecycleState;
    return state != null && state != AppLifecycleState.resumed;
  }

  if (away()) return;
  final closed = await socket.whyOfferClosed(loadId);
  if (closed == null || !navigator.mounted || away()) return;
  if (closed == RequestClosedKind.expired) {
    await MissedOrderDialog.show(navigator);
  } else {
    await RequestClosedOverlay.show(navigator, closed);
  }
}

/// Shown when a new request's time runs out unanswered: "You missed this
/// order", with the way to other jobs.
class MissedOrderDialog extends StatelessWidget {
  const MissedOrderDialog({super.key});

  static Future<void> show(NavigatorState navigator) => navigator.push(
    DialogRoute<void>(
      context: navigator.context,
      barrierColor: Colors.black26,
      builder: (_) => const MissedOrderDialog(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(5),
    );
    return Dialog(
      key: const ValueKey('offer-missed'),
      alignment: Alignment.topCenter,
      backgroundColor: colorSurface,
      insetPadding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Figma DA-15 "Time's up" 3D art (on white, as exported).
              Container(
                height: 120,
                color: colorSurface,
                alignment: Alignment.center,
                child: Image.asset(
                  CommonImages.timesUp,
                  key: const ValueKey('missed-order-art'),
                  height: 110,
                  fit: BoxFit.contain,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppLocalizedText(
                      'request_missed_title'.tr(),
                      translate: false,
                      style: TextStyle(
                        fontSize: Fonts.sizeBold + 4,
                        fontWeight: FontWeight.w700,
                        color: colorregulartext,
                      ),
                    ),
                    const SizedBox(height: 4),
                    AppLocalizedText(
                      'request_missed_body'.tr(),
                      translate: false,
                      style: TextStyle(
                        fontSize: Fonts.sizeRegular + 1,
                        color: colorRegularSubText,
                      ),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      key: const ValueKey('offer-missed-more'),
                      onPressed: () => Navigator.pushReplacement(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const ActiveJobSearchScreen(),
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colorsecondary,
                        side: BorderSide(color: colorAppBarButtonBorder),
                        minimumSize: const Size(0, 44),
                        shape: buttonShape,
                      ),
                      child: AppLocalizedText('request_missed_more'.tr()),
                    ),
                    TextButton(
                      key: const ValueKey('offer-missed-close'),
                      onPressed: () => Navigator.pop(context),
                      style: TextButton.styleFrom(
                        foregroundColor: colorsecondary,
                        shape: buttonShape,
                      ),
                      child: AppLocalizedText('request_close'.tr()),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
