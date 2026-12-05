import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../screens/trip_module/models/trip_offer_data.dart';
import 'road_route_service.dart';

/// Scheduled delivery, partner side (B1 step 5): on the day, the partner
/// heads out by slot start − live travel time − 10 min. From then until the
/// slot ends, no new requests are offered.
class HeadOut {
  HeadOut._();

  static const buffer = Duration(minutes: 10);

  /// Used when the booking carries no slot end.
  static const slotLength = Duration(hours: 2);

  /// The head-out time is worked out this long before the slot.
  static const lookAhead = Duration(hours: 12);

  static const _fromKey = 'head_out_from';
  static const _untilKey = 'head_out_until';

  static DateTime? _from;
  static DateTime? _until;

  static DateTime timeFor(DateTime pickupAt, double travelSeconds) => pickupAt
      .subtract(Duration(seconds: travelSeconds.ceil()))
      .subtract(buffer);

  static DateTime slotEndOf(TripOfferData offer, DateTime pickupAt) {
    final end = offer.scheduledWindowEnd;
    return end != null && end.isAfter(pickupAt)
        ? end
        : pickupAt.add(slotLength);
  }

  static bool _within(DateTime? from, DateTime? until, DateTime now) =>
      from != null &&
      until != null &&
      !now.isBefore(from) &&
      now.isBefore(until);

  /// The head-out times worked out so far, by pickup time and place.
  static final _times = <(DateTime, String), DateTime>{};

  /// Grows when one of them changes, so start buttons can check again.
  static final ValueNotifier<int> changed = ValueNotifier(0);

  /// The head-out time last worked out for [offer], if any.
  static DateTime? timeOf(TripOfferData offer) {
    final at = offer.scheduledAt;
    return at == null ? null : _times[(at, offer.pickupAddress)];
  }

  /// Keeps [headOut] for [offer] and returns the time that now counts: one
  /// already reached stays, so driving closer cannot lock the start again.
  static DateTime remember(
    TripOfferData offer,
    DateTime headOut, {
    DateTime? now,
  }) {
    final at = offer.scheduledAt;
    if (at == null) return headOut;
    final key = (at, offer.pickupAddress);
    final known = _times[key];
    if (known != null &&
        !known.isAfter(now ?? DateTime.now()) &&
        headOut.isAfter(known)) {
      return known;
    }
    if (known != headOut) {
      _times[key] = headOut;
      changed.value++;
    }
    return headOut;
  }

  /// Whether new requests are paused for the next scheduled job.
  static bool isPaused([DateTime? now]) =>
      _within(_from, _until, now ?? DateTime.now());

  /// Pauses new requests between [from] and [until].
  static Future<void> pause(DateTime from, DateTime until) async {
    _from = from;
    _until = until;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_fromKey, from.millisecondsSinceEpoch);
      await prefs.setInt(_untilKey, until.millisecondsSinceEpoch);
    } catch (error) {
      debugPrint('[Head out] not saved: $error');
    }
  }

  /// No scheduled job ahead: nothing to pause for.
  static Future<void> clear() async {
    _from = null;
    _until = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_fromKey);
      await prefs.remove(_untilKey);
    } catch (error) {
      debugPrint('[Head out] not cleared: $error');
    }
  }

  /// [isPaused] from storage, for the background notification isolate.
  static Future<bool> isPausedInStorage([DateTime? now]) async {
    final prefs = await SharedPreferences.getInstance();
    DateTime? read(String key) {
      final value = prefs.getInt(key);
      return value == null ? null : DateTime.fromMillisecondsSinceEpoch(value);
    }

    return _within(read(_fromKey), read(_untilKey), now ?? DateTime.now());
  }

  /// Where the driver is now; tests pass their own.
  @visibleForTesting
  static Future<LatLng?> Function() position = _devicePosition;

  static Future<LatLng?> _devicePosition() async {
    try {
      final fix =
          await Geolocator.getLastKnownPosition() ??
          await Geolocator.getCurrentPosition().timeout(
            const Duration(seconds: 8),
          );
      return LatLng(fix.latitude, fix.longitude);
    } catch (_) {
      return null;
    }
  }

  /// The head-out time for [offer] by road from here (a straight-line
  /// estimate when the router can't be reached); null when the location or
  /// the pickup is unknown.
  static Future<DateTime?> estimate(TripOfferData offer) async {
    final at = offer.scheduledAt;
    final pickup = offer.pickupPoint;
    if (at == null || pickup == null) return null;
    final source = await position();
    if (source == null) return null;
    final destination = LatLng(pickup.latitude, pickup.longitude);
    RoadRouteResult? route;
    try {
      route = await RoadRouteService.route(
        source: source,
        destination: destination,
      ).timeout(const Duration(seconds: 8));
    } catch (_) {
      route = null;
    }
    route ??= RoadRouteService.straightLine(source, destination);
    return remember(offer, timeFor(at, route.durationSeconds));
  }
}
