import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show MaterialPageRoute, NavigatorState;

import '../../screens/driver/screens/driver_shell_screen.dart';
import '../../screens/trip_module/screens/trip_chat_screen.dart';
import '../../screens/vehicle/screens/vehicle_list_screen.dart';
import '../routes/app_navigator.dart';
import '../routes/app_pages.dart';
import 'push_notice.dart';
import 'push_notification_payload.dart';
import 'shared_preferences.dart';

/// Where a tapped notification leads.
enum NotificationTarget {
  /// The Jobs tab: trips, bids, queued and accepted jobs.
  jobs,

  /// The Wallet tab: payments, payouts, dues.
  wallet,

  /// The Home tab (a request that went away; nothing more to open).
  home,

  /// The notifications list.
  list,

  /// The vehicle list (an RC review), reloaded on open.
  vehicles,

  /// The KYC screen (a KYC review), reloaded on open.
  kyc,

  /// The trip's chat; needs the notification's `tripId`.
  chat,
}

/// Opens the screen a notification is about, whether it was tapped in the
/// background, from the closed app, or on the in-app popup. New requests
/// have their own popup and are not routed here.
abstract final class NotificationRouter {
  static Map<String, dynamic>? _pending;
  static bool _listening = false;

  /// The screen for [data]; null when it needs none (a new request, a
  /// Flex refresh).
  static NotificationTarget? targetFor(Map<String, dynamic> data) {
    final values = PushNotificationPayload.normalize(data);
    if (PushNotificationPayload.isNamedLoadOffer(values) ||
        PushNotificationPayload.isFlex(values)) {
      return null;
    }
    final event = DriverEvent.of(values);
    switch (event?.name) {
      case 'shifting_request':
        return null;
      case 'load_cancelled':
      case 'load_unavailable':
      case 'shifting_cancelled':
      case 'shifting_unavailable':
        return NotificationTarget.home;
      case 'vehicle_rc_approved':
      case 'vehicle_rc_rejected':
        return NotificationTarget.vehicles;
      case 'driver_kyc_approved':
      case 'driver_kyc_rejected':
        return NotificationTarget.kyc;
      case 'chat_message':
        return _tripId(values).isEmpty
            ? NotificationTarget.list
            : NotificationTarget.chat;
      case 'payment_collected':
      case 'payout_update':
      case 'dues_cleared':
        return NotificationTarget.wallet;
      case 'load_queued':
      case 'load_accepted':
      case 'trip_status':
      case 'trip_next_activated':
      case 'bid_new':
      case 'bid_updated':
      case 'bid_withdrawn':
      case 'bid_accepted':
      case 'bid_rejected':
      case 'shifting_accepted':
      case 'shifting_status':
        return NotificationTarget.jobs;
    }
    return switch (PushNotificationPayload.category(values)) {
      'payout' => NotificationTarget.wallet,
      _ => NotificationTarget.list,
    };
  }

  static String _tripId(Map<String, dynamic> values) =>
      values['tripId']?.toString().trim() ?? '';

  /// Opens the screen for [data] now, or as soon as the app is ready (it
  /// may still be starting, or signed out).
  static void open(Map<String, dynamic> data) {
    final target = targetFor(data);
    if (target == null) return;
    if (!_listening) {
      _listening = true;
      AppPreferences.sessionEnded.addListener(() => _pending = null);
    }
    if (!_go(target, data)) _pending = data;
  }

  /// Opens a notification tapped before the app was ready.
  static void flush() {
    final data = _pending;
    if (data == null) return;
    final target = targetFor(data);
    _pending = null;
    if (target != null && !_go(target, data)) _pending = data;
  }

  static bool _go(NotificationTarget target, Map<String, dynamic> data) {
    final navigator = AppNavigator.navigatorKey.currentState;
    if (navigator == null || !DriverShellScreen.isShown) return false;
    switch (target) {
      case NotificationTarget.home:
        DriverShellScreen.showTab(0);
      case NotificationTarget.jobs:
        _tabOrList(navigator, 1);
      case NotificationTarget.wallet:
        _tabOrList(navigator, 2);
      case NotificationTarget.list:
        navigator.pushNamed(Routes.notifications);
      case NotificationTarget.vehicles:
        navigator.push<void>(
          MaterialPageRoute(builder: (_) => const VehicleListScreen()),
        );
      case NotificationTarget.kyc:
        navigator.pushNamed(Routes.kycOnboarding);
      case NotificationTarget.chat:
        final tripId = _tripId(PushNotificationPayload.normalize(data));
        navigator.push<void>(
          MaterialPageRoute(builder: (_) => TripChatScreen(tripId: tripId)),
        );
    }
    return true;
  }

  /// The tab when the shell is on top; else the notifications list over
  /// whatever is open (a trip in progress is left alone).
  static void _tabOrList(NavigatorState navigator, int tab) {
    if (!DriverShellScreen.showTab(tab)) {
      navigator.pushNamed(Routes.notifications);
    }
  }

  @visibleForTesting
  static Map<String, dynamic>? get pending => _pending;
}
