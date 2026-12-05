import 'package:flutter/material.dart';

import '../provider/driver_socket_provider.dart';
import 'request_closed_overlay.dart';

/// A request's countdown ran out on this phone: the driver can no longer
/// accept it, so "Time's up" is always shown (the popup's window is shorter
/// than the server's offer, which may still be open). If the server says it
/// was taken or cancelled meanwhile, that is said instead. Nothing is shown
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
  final closed =
      await socket.whyOfferClosed(loadId) ?? RequestClosedKind.expired;
  if (!navigator.mounted || away()) return;
  await RequestClosedOverlay.show(navigator, closed);
}
