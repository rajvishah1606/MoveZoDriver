import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/constants/common_images.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/constants/design_metrics.dart';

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

  static final _explained = <String, DateTime>{};

  /// True the first time a load's closing is told within a minute: the trip
  /// screen and the notification popup both hear a customer's cancel, and
  /// only one card should say it.
  static bool claim(String? loadId) {
    final id = loadId?.trim() ?? '';
    if (id.isEmpty) return true;
    final now = DateTime.now();
    _explained.removeWhere((_, at) => now.difference(at).inMinutes >= 1);
    return _explained.putIfAbsent(id, () => now) == now;
  }

  /// The popup's route, for a caller that tracks it (see [show]).
  /// [message]: the server's own words, in place of the standard ones (an
  /// accepted trip the customer cancelled is not "while you were viewing it").
  static DialogRoute<void> route(
    NavigatorState navigator,
    RequestClosedKind kind, {
    String? message,
  }) => DialogRoute<void>(
    context: navigator.context,
    barrierDismissible: true,
    barrierColor: const Color(0x66000000),
    builder: (_) => _RequestClosedCard(kind: kind, message: message),
  );

  static Future<void> show(
    NavigatorState navigator,
    RequestClosedKind kind,
  ) async {
    final route = RequestClosedOverlay.route(navigator, kind);
    final timer = Timer(duration, () {
      if (route.isActive) navigator.removeRoute(route);
    });
    await navigator.push(route);
    timer.cancel();
  }
}

class _RequestClosedCard extends StatefulWidget {
  const _RequestClosedCard({required this.kind, this.message});

  final RequestClosedKind kind;
  final String? message;

  @override
  State<_RequestClosedCard> createState() => _RequestClosedCardState();
}

class _RequestClosedCardState extends State<_RequestClosedCard>
    with SingleTickerProviderStateMixin {
  /// Fills over [RequestClosedOverlay.duration]: the bar and "in N s".
  late final AnimationController _progress = AnimationController(
    vsync: this,
    duration: RequestClosedOverlay.duration,
  )..forward();

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.kind;
    final (image, title, body) = switch (kind) {
      RequestClosedKind.taken => (
        CommonImages.partnerJobTaken,
        'request_taken_title',
        'request_taken_body',
      ),
      RequestClosedKind.expired => (
        CommonImages.partnerTimesUp,
        'request_expired_title',
        'request_expired_body',
      ),
      RequestClosedKind.customerCancelled => (
        CommonImages.partnerCustomerCancelled,
        'request_cancelled_title',
        'request_cancelled_body',
      ),
    };
    return Center(
      child: Material(
        key: ValueKey('request-closed-${kind.name}'),
        color: colorSurface,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 300,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: IconButton(
                  key: const ValueKey('request-closed-close'),
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  style: IconButton.styleFrom(
                    side: BorderSide(color: themed(0xFFEDEDED)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        DesignMetrics.buttonRadius,
                      ),
                    ),
                  ),
                ),
              ),
              Image.asset(image, height: 130, fit: BoxFit.contain),
              const SizedBox(height: 14),
              AppLocalizedText(
                title.tr(),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: Fonts.satoshiBold,
                  fontSize: Fonts.sizeTitle,
                  fontWeight: FontWeight.w700,
                  color: colorregulartext,
                ),
              ),
              const SizedBox(height: 6),
              AppLocalizedText(
                widget.message ?? body.tr(),
                translate: widget.message == null,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  color: colorRegularSubText,
                ),
              ),
              if (kind == RequestClosedKind.customerCancelled) ...[
                const SizedBox(height: 10),
                Container(
                  key: const ValueKey('request-closed-no-penalty'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: themed(0xFFE8F6EA),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_rounded,
                        size: 14,
                        color: themed(0xFF18AE00),
                      ),
                      const SizedBox(width: 4),
                      AppLocalizedText(
                        'request_no_penalty'.tr(),
                        style: TextStyle(
                          fontSize: Fonts.sizeRegular,
                          fontWeight: FontWeight.w600,
                          color: themed(0xFF18AE00),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              AnimatedBuilder(
                animation: _progress,
                builder: (context, _) {
                  final left =
                      (RequestClosedOverlay.duration.inSeconds *
                              (1 - _progress.value))
                          .ceil()
                          .clamp(1, RequestClosedOverlay.duration.inSeconds);
                  return Column(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          key: const ValueKey('request-closed-progress'),
                          value: _progress.value,
                          minHeight: 4,
                          color: colorsecondary,
                          backgroundColor: themed(0xFFE7E7E7),
                        ),
                      ),
                      const SizedBox(height: 10),
                      AppLocalizedText(
                        'request_back_to_board'.tr(args: ['$left']),
                        translate: false,
                        style: TextStyle(
                          fontSize: Fonts.sizeCaption,
                          color: colorRegularSubText,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
