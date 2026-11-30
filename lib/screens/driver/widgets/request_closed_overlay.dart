import '../../../core/constants/common_images.dart';
import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';

/// DA-15: why a request popup closed before the driver acted on it.
enum RequestClosedKind {
  /// Another driver accepted it first.
  taken,

  /// The response window ran out.
  expired,

  /// The customer cancelled the order.
  customerCancelled;

  /// The kind for a socket dismissal ([reason] as the server sent it).
  /// [cancelledEvent]: it came as `load:cancelled`.
  static RequestClosedKind fromReason(
    String reason, {
    bool cancelledEvent = false,
  }) {
    final text = reason.toLowerCase();
    if (text.contains('expire') ||
        text.contains('timeout') ||
        text.contains('timed_out') ||
        text.contains('time_up')) {
      return expired;
    }
    if (cancelledEvent || text.contains('cancel')) return customerCancelled;
    return taken;
  }

  /// The kind when accepting or declining failed because the request is
  /// already gone (another driver took it, it expired, or the customer
  /// cancelled), from the API error's code, message and status. Null for
  /// any other failure, which is shown as a normal error.
  static RequestClosedKind? fromApiError({
    int? statusCode,
    String? errorCode,
    String? message,
  }) {
    final text = '${errorCode ?? ''} ${message ?? ''}'.toLowerCase();
    if (const [
      'expire',
      'timeout',
      'timed out',
      'timed_out',
      'time_up',
      "time's up",
    ].any(text.contains)) {
      return expired;
    }
    if (text.contains('cancel')) return customerCancelled;
    if (const [
      'taken',
      'already',
      'accepted by',
      'assigned',
      'unavailable',
      'not available',
      'no longer',
    ].any(text.contains)) {
      return taken;
    }
    return switch (statusCode) {
      409 => taken,
      410 => expired,
      _ => null,
    };
  }

  /// Stored in [DriverSocketProvider.dismissReason].
  String get reasonKey => switch (this) {
    taken => 'request_taken',
    expired => 'request_expired',
    customerCancelled => 'request_customer_cancelled',
  };

  static RequestClosedKind? fromReasonKey(String key) {
    for (final kind in values) {
      if (kind.reasonKey == key) return kind;
    }
    return null;
  }
}

/// DA-15: a brief overlay explaining why the request went away. Closes on
/// its own after [duration]; the driver is back where they were (the Job
/// Board / Home) with nothing to do.
abstract final class RequestClosedOverlay {
  static const duration = Duration(seconds: 2);

  static Future<void> show(
    NavigatorState navigator,
    RequestClosedKind kind,
  ) async {
    final route = DialogRoute<void>(
      context: navigator.context,
      barrierDismissible: true,
      barrierColor: const Color(0x66000000),
      builder: (_) => _RequestClosedCard(kind: kind),
    );
    final timer = Timer(duration, () {
      if (route.isActive) navigator.removeRoute(route);
    });
    await navigator.push(route);
    timer.cancel();
  }
}

class _RequestClosedCard extends StatelessWidget {
  const _RequestClosedCard({required this.kind});

  final RequestClosedKind kind;

  @override
  Widget build(BuildContext context) {
    final (image, title, body) = switch (kind) {
      RequestClosedKind.taken => (
        CommonImages.jobTakenSad,
        'request_taken_title',
        'request_taken_body',
      ),
      RequestClosedKind.expired => (
        CommonImages.timesUp,
        'request_expired_title',
        'request_expired_body',
      ),
      RequestClosedKind.customerCancelled => (
        CommonImages.customerCancelled,
        'request_cancelled_title',
        'request_cancelled_body',
      ),
    };
    return Center(
      child: Material(
        key: ValueKey('request-closed-${kind.name}'),
        color: colorSurface,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Container(
          width: 280,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Figma: a 32 px close button in the top-right corner.
              Align(
                alignment: Alignment.topRight,
                child: InkWell(
                  key: const ValueKey('request-closed-close'),
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => Navigator.of(context).maybePop(),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFFEFEFEF)),
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: colorregulartext,
                    ),
                  ),
                ),
              ),
              // Figma DA-15: the 3D illustration for each reason.
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.asset(
                  image,
                  key: ValueKey('request-closed-art-${kind.name}'),
                  width: 120,
                  height: 120,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(height: 12),
              AppLocalizedText(
                title.tr(),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: Fonts.satoshiBold,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: colorregulartext,
                ),
              ),
              const SizedBox(height: 6),
              if (kind == RequestClosedKind.customerCancelled) ...[
                AppLocalizedText(
                  'request_cancelled_detail'.tr(),
                  translate: false,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular + 1,
                    color: colorRegularSubText,
                  ),
                ),
                const SizedBox(height: 8),
                // Figma: the "No penalty for you" line is a green chip.
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colorStatusGreen.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: AppLocalizedText(
                    body.tr(),
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular + 1,
                      fontWeight: FontWeight.w600,
                      color: colorStatusGreen,
                    ),
                  ),
                ),
              ] else
                AppLocalizedText(
                  body.tr(),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular + 1,
                    color: colorRegularSubText,
                  ),
                ),
              const SizedBox(height: 16),
              // Figma: a bar that runs out with the 2 s auto-close.
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 1, end: 0),
                duration: RequestClosedOverlay.duration,
                builder: (context, left, _) => Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: left,
                        minHeight: 4,
                        color: colorsecondary,
                        backgroundColor: colorsecondary.withValues(alpha: 0.15),
                      ),
                    ),
                    const SizedBox(height: 6),
                    AppLocalizedText(
                      'request_closed_back_in'.tr(
                        args: [
                          '${(left * RequestClosedOverlay.duration.inSeconds).ceil()}',
                        ],
                      ),
                      translate: false,
                      style: TextStyle(
                        fontSize: Fonts.sizeRegular,
                        color: colorRegularSubText,
                      ),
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
