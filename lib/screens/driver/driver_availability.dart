import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../orders/models/driver_order.dart';
import '../orders/models/order_tabs.dart';
import '../trip_module/provider/trip_provider.dart';
import 'provider/driver_socket_provider.dart';

/// DA-06: the three states of the online toggle.
enum DriverAvailability {
  /// Grey: not receiving jobs.
  offline,

  /// Green: receiving jobs.
  online,

  /// Amber, set automatically while a job is in progress. Instant jobs
  /// ("Available Now") are paused; upcoming jobs and bids stay open.
  onJob;

  /// Watches the trip and socket state from [context].
  static DriverAvailability of(BuildContext context, {required bool online}) {
    if (!online) return offline;
    return hasLiveJob(context) ? onJob : DriverAvailability.online;
  }

  /// Whether the driver has a job in progress right now (the Active tab),
  /// with live socket statuses applied so a just-delivered job drops out.
  /// Pass [listen] false from a tap handler.
  static bool hasLiveJob(BuildContext context, {bool listen = true}) {
    final trips = listen
        ? context.watch<TripProvider?>()
        : context.read<TripProvider?>();
    if (trips == null) return false;
    final socket = listen
        ? context.watch<DriverSocketProvider?>()
        : context.read<DriverSocketProvider?>();
    final groups = OrderGroups.from(
      trips,
      withStatus: socket == null
          ? null
          : (trip) {
              final tripId = DriverOrder.textValue(
                trip['tripId'] ??
                    trip['id'] ??
                    DriverOrder.mapValue(trip['trip'])['id'],
                '',
              );
              return socket.statusForTrip(tripId) == null
                  ? trip
                  : socket.dataForTrip(tripId, trip);
            },
    );
    return groups.active.any((order) => order.isActive);
  }
}
