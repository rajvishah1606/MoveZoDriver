import 'package:flutter/material.dart';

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
  // Figma DA-15: the same card family for time's up, taken and cancelled.
  await RequestClosedOverlay.show(navigator, closed);
}
