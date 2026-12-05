import 'dart:async';
import 'dart:collection';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/routes/app_navigator.dart';
import '../../../core/services/notification_router.dart';
import '../../../core/services/push_notice.dart';
import '../../../core/services/push_notification_service.dart';
import '../../../core/services/shared_preferences.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/movezo_primary_button.dart';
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
      _ => null,
    };
    final route = closed != null
        ? RequestClosedOverlay.route(navigator, closed)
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

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The popup: what the notification says, and OK to close it.
class NotificationPopup extends StatelessWidget {
  const NotificationPopup({required this.notice, super.key});

  final PushNotice notice;

  @override
  Widget build(BuildContext context) {
    final target = NotificationRouter.targetFor(notice.data);
    final icon = switch (notice.category) {
      'payout' => Icons.account_balance_wallet_rounded,
      'promotion' => Icons.local_offer_rounded,
      _ => Icons.notifications_active_rounded,
    };
    return Dialog(
      key: const ValueKey('notification-popup'),
      backgroundColor: colorSurface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colorsecondary, width: 1.5),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: colorsecondary.withValues(alpha: 0.12),
                child: Icon(icon, color: colorsecondary, size: 26),
              ),
              if (notice.title.isNotEmpty) ...[
                const SizedBox(height: 12),
                // The server's words, not translation keys.
                AppLocalizedText(
                  notice.title,
                  translate: false,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: Fonts.sizeBold + 2,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
              ],
              if (notice.message.isNotEmpty) ...[
                const SizedBox(height: 6),
                AppLocalizedText(
                  notice.message,
                  translate: false,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular + 1,
                    color: colorRegularSubText,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              MovezoPrimaryButton(
                key: const ValueKey('notification-popup-ok'),
                label: 'ok'.tr(),
                icon: null,
                height: 44,
                onPressed: () => Navigator.pop(context),
              ),
              // Opens the screen the notification is about.
              if (target != null && target != NotificationTarget.home)
                TextButton(
                  key: const ValueKey('notification-popup-view'),
                  onPressed: () {
                    Navigator.pop(context);
                    NotificationRouter.open(notice.data);
                  },
                  child: AppLocalizedText('view_notification'.tr()),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
