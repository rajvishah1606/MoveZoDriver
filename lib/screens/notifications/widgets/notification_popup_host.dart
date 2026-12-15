import 'dart:async';
import 'dart:collection';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/constants/common_images.dart';
import '../../../core/routes/app_navigator.dart';
import '../../../core/services/notification_router.dart';
import '../../../core/services/push_notice.dart';
import '../../../core/services/push_notification_service.dart';
import '../../../core/services/shared_preferences.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../driver/widgets/driver_request_overlay.dart';
import '../../driver/widgets/request_closed_overlay.dart';

/// Shows each notification received while the app is open as a popup over
/// whatever screen the driver is on, one at a time, without leaving it. A
/// new request's popup comes first: others wait until it closes.
class NotificationPopupHost extends StatefulWidget {
  const NotificationPopupHost({required this.child, this.notices, super.key});

  final Widget child;

  /// Tests pass their own.
  final Stream<PushNotice>? notices;

  @override
  State<NotificationPopupHost> createState() => _NotificationPopupHostState();
}

class _NotificationPopupHostState extends State<NotificationPopupHost> {
  StreamSubscription<PushNotice>? _subscription;
  final _waiting = Queue<PushNotice>();

  /// Ids already queued or shown (the latest ones).
  final _seen = <String>{};
  static const _remembered = 50;

  Route<void>? _shown;

  @override
  void initState() {
    super.initState();
    _subscription = (widget.notices ?? PushNotificationService.instance.notices)
        .listen(_add);
    DriverRequestOverlay.requestOnScreen.addListener(_showNextSoon);
    AppPreferences.sessionEnded.addListener(_forgetSignedOutUser);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    DriverRequestOverlay.requestOnScreen.removeListener(_showNextSoon);
    AppPreferences.sessionEnded.removeListener(_forgetSignedOutUser);
    super.dispose();
  }

  void _add(PushNotice notice) {
    if (!_seen.add(notice.id)) return;
    if (_seen.length > _remembered) _seen.remove(_seen.first);
    _waiting.add(notice);
    _showNext();
  }

  void _forgetSignedOutUser() {
    _waiting.clear();
    _seen.clear();
    final route = _shown;
    if (route != null && route.isActive) {
      AppNavigator.navigatorKey.currentState?.removeRoute(route);
    }
  }

  /// After the current work: the request popup may be closing right now.
  void _showNextSoon() => scheduleMicrotask(_showNext);

  void _showNext() {
    if (!mounted ||
        _shown != null ||
        _waiting.isEmpty ||
        DriverRequestOverlay.requestOnScreen.value) {
      return;
    }
    final navigator = AppNavigator.navigatorKey.currentState;
    if (navigator == null) return;
    final notice = _waiting.removeFirst();
    // A request that closed gets its DA-15 popup, which closes by itself:
    // taken by another driver, or cancelled by the customer. Every other
    // notice is the plain popup with OK.
    final closed = switch (notice.event) {
      'load_unavailable' || 'shifting_unavailable' => RequestClosedKind.taken,
      'load_cancelled' ||
      'shifting_cancelled' => RequestClosedKind.customerCancelled,
      // An accepted trip the customer cancelled: same card, not "Update".
      _ when _isCancellation(notice) => RequestClosedKind.customerCancelled,
      _ => null,
    };
    // The trip screen may have told it already.
    if (closed != null &&
        !RequestClosedOverlay.claim('${notice.data['loadId'] ?? ''}')) {
      return _showNextSoon();
    }
    final route = closed != null
        ? RequestClosedOverlay.route(
            navigator,
            closed,
            message: notice.event.isEmpty && notice.message.isNotEmpty
                ? notice.message
                : null,
          )
        : DialogRoute<void>(
            context: navigator.context,
            builder: (_) => NotificationPopup(notice: notice),
          );
    _shown = route;
    if (closed != null) {
      Timer(RequestClosedOverlay.duration, () {
        if (route.isActive) navigator.removeRoute(route);
      });
    }
    // Closed by the driver, or removed with the screens under it.
    route.completed.whenComplete(() {
      if (!identical(_shown, route)) return;
      _shown = null;
      _showNextSoon();
    });
    navigator.push(route);
  }

  /// A booking or trip cancelled, whatever event name the push came with.
  static bool _isCancellation(PushNotice notice) {
    final data = notice.data;
    final status = '${data['status'] ?? data['tripStatus'] ?? ''}';
    return [
      notice.event,
      '${data['event'] ?? data['type'] ?? ''}',
      status,
      notice.title,
    ].any((text) => text.toLowerCase().contains('cancel'));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The popup, styled like a lock-screen live card: MoveZo logo, a small
/// heading, a big bold headline, the message and an illustration, with the
/// actions on a grey strip underneath.
class NotificationPopup extends StatelessWidget {
  const NotificationPopup({required this.notice, super.key});

  final PushNotice notice;

  @override
  Widget build(BuildContext context) {
    final target = NotificationRouter.targetFor(notice.data);
    final canView = target != null && target != NotificationTarget.home;
    final (label, art) = switch (notice.category) {
      'payout' => ('Payout', CommonImages.rupees),
      'promotion' => ('Offer', CommonImages.crew),
      _ => ('Update', CommonImages.driver),
    };
    final hasTitle = notice.title.isNotEmpty;
    return Dialog(
      key: const ValueKey('notification-popup'),
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                color: colorSurface,
                padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.asset(
                                  CommonImages.movzologo,
                                  width: 30,
                                  height: 30,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'MoveZo Partner',
                                style: TextStyle(
                                  fontSize: Fonts.sizeBold,
                                  fontWeight: FontWeight.w800,
                                  color: colorsecondary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Text(
                            label,
                            style: TextStyle(
                              fontSize: Fonts.sizeRegular,
                              color: colorRegularSubText,
                            ),
                          ),
                          if (hasTitle) ...[
                            const SizedBox(height: 2),
                            // The server's words, not translation keys.
                            AppLocalizedText(
                              notice.title,
                              translate: false,
                              style: TextStyle(
                                fontSize: Fonts.sizeHeading,
                                height: 1.15,
                                fontWeight: FontWeight.w900,
                                color: colorregulartext,
                              ),
                            ),
                          ],
                          if (notice.message.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            AppLocalizedText(
                              notice.message,
                              translate: false,
                              style: TextStyle(
                                fontSize: Fonts.sizeRegular,
                                color: colorRegularSubText,
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          // Brand track with the M marker, as on the live card.
                          _BrandTrack(),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Image.asset(art, width: 84, height: 84),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                color: colorSurface == Colors.white
                    ? const Color(0xFFE9EAEE)
                    : colorSurface.withValues(alpha: 0.9),
                child: Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        key: const ValueKey('notification-popup-ok'),
                        style: TextButton.styleFrom(
                          minimumSize: const Size.fromHeight(54),
                          foregroundColor: colorregulartext,
                          shape: const RoundedRectangleBorder(),
                        ),
                        onPressed: () => Navigator.pop(context),
                        child: Text(
                          'ok'.tr(),
                          style: TextStyle(
                            fontSize: Fonts.sizeBold,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    if (canView) ...[
                      Container(
                        width: 1,
                        height: 28,
                        color: colorRegularSubText.withValues(alpha: 0.3),
                      ),
                      Expanded(
                        child: TextButton(
                          key: const ValueKey('notification-popup-view'),
                          style: TextButton.styleFrom(
                            minimumSize: const Size.fromHeight(54),
                            foregroundColor: colorsecondary,
                            shape: const RoundedRectangleBorder(),
                          ),
                          // Opens the screen the notification is about.
                          onPressed: () {
                            Navigator.pop(context);
                            NotificationRouter.open(notice.data);
                          },
                          child: AppLocalizedText(
                            'view_notification'.tr(),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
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

/// A rounded track, filled in the brand colour up to the M marker.
class _BrandTrack extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 24,
      child: LayoutBuilder(
        builder: (context, box) {
          final marker = box.maxWidth * 0.45;
          return Stack(
            alignment: Alignment.centerLeft,
            children: [
              Container(
                height: 10,
                decoration: BoxDecoration(
                  color: colorRegularSubText.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
              Container(
                width: marker,
                height: 10,
                decoration: BoxDecoration(
                  color: colorsecondary,
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
              Positioned(
                left: marker - 12,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.asset(
                    CommonImages.movzologo,
                    width: 24,
                    height: 24,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
