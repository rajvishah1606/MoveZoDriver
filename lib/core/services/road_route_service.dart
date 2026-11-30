import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class RoadRouteResult {
  const RoadRouteResult({
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
    this.approximate = false,
  });

  final List<LatLng> points;
  final double distanceMeters;
  final double durationSeconds;

  /// A straight source → destination line used when no road route could be
  /// fetched; distance and time are estimates.
  final bool approximate;
}

/// Where a position falls on a route: the nearest point on the line, how
/// far off the line it is, and the segment it is on.
class RouteProgress {
  const RouteProgress({
    required this.snapped,
    required this.offRouteMeters,
    required this.segment,
  });

  /// The nearest point on the route.
  final LatLng snapped;

  /// Distance from the position to the route.
  final double offRouteMeters;

  /// The route runs `points[segment] → points[segment + 1]` at [snapped].
  final int segment;

  /// The part of [points] still ahead: [snapped], then the rest.
  List<LatLng> remaining(List<LatLng> points) => [
    snapped,
    ...points.skip(segment + 1),
  ];
}

class RoadRouteService {
  RoadRouteService._();

  static const _host = 'router.project-osrm.org';
  static final Map<String, Future<RoadRouteResult?>> _cache = {};
  static const _distance = Distance();

  /// Replaces the road router in tests.
  @visibleForTesting
  static Future<RoadRouteResult?> Function(LatLng source, LatLng destination)?
  fetcher;

  /// Forgets cached routes (tests).
  @visibleForTesting
  static void clearCache() => _cache.clear();

  /// Rough truck speed for estimating time on a straight-line fallback.
  static const _fallbackSpeedMetersPerSecond = 30 * 1000 / 3600;

  /// The road route between two points, or `null` when the router could not
  /// be reached (callers can then use [straightLine]).
  static Future<RoadRouteResult?> route({
    required LatLng source,
    required LatLng destination,
  }) async {
    final key =
        '${source.latitude},${source.longitude};'
        '${destination.latitude},${destination.longitude}';
    final request = _cache.putIfAbsent(
      key,
      () => (fetcher ?? _fetch)(source, destination),
    );
    final result = await request;
    if (result == null) _cache.remove(key);
    return result;
  }

  /// Estimated driving time for [meters] when no router time is available.
  static double estimateSeconds(double meters) =>
      meters / _fallbackSpeedMetersPerSecond;

  /// A straight line between the points, so the map always shows the trip.
  static RoadRouteResult straightLine(LatLng source, LatLng destination) {
    final meters = _distance.as(LengthUnit.Meter, source, destination);
    return RoadRouteResult(
      points: [source, destination],
      distanceMeters: meters,
      durationSeconds: estimateSeconds(meters),
      approximate: true,
    );
  }

  /// Length of a polyline in metres.
  static double lengthOf(List<LatLng> points) {
    var meters = 0.0;
    for (var i = 1; i < points.length; i++) {
      meters += _distance.as(LengthUnit.Meter, points[i - 1], points[i]);
    }
    return meters;
  }

  /// Where [position] is on [route] (null for fewer than 2 points).
  /// Searches from [fromSegment] on, so the driver never "moves back" to an
  /// earlier, overlapping part of the road.
  static RouteProgress? progressOn(
    List<LatLng> route,
    LatLng position, {
    int fromSegment = 0,
  }) {
    if (route.length < 2) return null;
    // A local flat projection in metres around the position is accurate
    // enough at street scale.
    const metresPerDegreeLat = 110540.0;
    final metresPerDegreeLng =
        111320.0 * math.cos(position.latitude * math.pi / 180);
    double x(LatLng p) =>
        (p.longitude - position.longitude) * metresPerDegreeLng;
    double y(LatLng p) => (p.latitude - position.latitude) * metresPerDegreeLat;

    RouteProgress? best;
    final start = fromSegment.clamp(0, route.length - 2);
    for (var i = start; i < route.length - 1; i++) {
      final ax = x(route[i]), ay = y(route[i]);
      final bx = x(route[i + 1]), by = y(route[i + 1]);
      final dx = bx - ax, dy = by - ay;
      final lengthSquared = dx * dx + dy * dy;
      final t = lengthSquared == 0
          ? 0.0
          : ((-ax * dx - ay * dy) / lengthSquared).clamp(0.0, 1.0);
      final px = ax + dx * t, py = ay + dy * t;
      final off = math.sqrt(px * px + py * py);
      if (best == null || off < best.offRouteMeters) {
        best = RouteProgress(
          snapped: LatLng(
            position.latitude + py / metresPerDegreeLat,
            position.longitude + px / metresPerDegreeLng,
          ),
          offRouteMeters: off,
          segment: i,
        );
      }
    }
    return best;
  }

  /// Backend route geometry, only if it actually runs from [source] to
  /// [destination]. Geometry sent as [lat, lng] instead of GeoJSON's
  /// [lng, lat] is flipped back. Returns `null` when it doesn't match, so
  /// the caller asks the router instead of drawing a line somewhere else.
  static List<LatLng>? alignRoute(
    List<LatLng> points, {
    required LatLng source,
    required LatLng destination,
  }) {
    if (points.length < 2) return null;
    final span = _distance.as(LengthUnit.Meter, source, destination);
    // Endpoints may sit on the nearest road, so allow some slack.
    final tolerance = span * 0.25 < 1500 ? 1500.0 : span * 0.25;

    bool matches(List<LatLng> route) {
      double gap(LatLng a, LatLng b) => _distance.as(LengthUnit.Meter, a, b);
      final forward =
          gap(route.first, source) <= tolerance &&
          gap(route.last, destination) <= tolerance;
      final backward =
          gap(route.first, destination) <= tolerance &&
          gap(route.last, source) <= tolerance;
      return forward || backward;
    }

    if (matches(points)) return points;
    final swapped = <LatLng>[];
    for (final point in points) {
      final lat = point.longitude;
      final lng = point.latitude;
      if (lat < -90 || lat > 90) return null;
      swapped.add(LatLng(lat, lng));
    }
    return matches(swapped) ? swapped : null;
  }

  /// Google Maps key for the Directions API: the same key the map SDK uses
  /// (AndroidManifest / AppDelegate); override with
  /// `--dart-define=GOOGLE_MAPS_API_KEY=...`. If Google rejects it (API not
  /// enabled, key restricted) the OSRM router is used, whose roads can
  /// differ from what Google Maps shows.
  static const _googleKey = String.fromEnvironment(
    'GOOGLE_MAPS_API_KEY',
    defaultValue: 'AIzaSyBlN34jBkah4V57skBVQVr1j5jCUHerqSA',
  );

  /// The route as Google Maps itself would draw it, so the line follows the
  /// same roads and the distance / time match the Google Maps app.
  static Future<RoadRouteResult?> _fetchGoogle(
    LatLng source,
    LatLng destination,
  ) async {
    if (_googleKey.isEmpty) return null;
    final uri = Uri.https('maps.googleapis.com', '/maps/api/directions/json', {
      'origin': '${source.latitude},${source.longitude}',
      'destination': '${destination.latitude},${destination.longitude}',
      'mode': 'driving',
      'key': _googleKey,
    });
    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 12));
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      return parseGoogleResponse(response.body);
    } catch (_) {
      return null;
    }
  }

  static RoadRouteResult? parseGoogleResponse(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map || decoded['status'] != 'OK') return null;
      final routes = decoded['routes'];
      if (routes is! List || routes.isEmpty) return null;
      final route = routes.first as Map;
      final legs = (route['legs'] as List? ?? const []).whereType<Map>();
      final points = <LatLng>[];
      var meters = 0.0, seconds = 0.0;
      for (final leg in legs) {
        meters += (leg['distance']?['value'] as num?)?.toDouble() ?? 0;
        seconds += (leg['duration']?['value'] as num?)?.toDouble() ?? 0;
        // Step polylines are more detailed than the overview line.
        for (final step
            in (leg['steps'] as List? ?? const []).whereType<Map>()) {
          final encoded = step['polyline']?['points'];
          if (encoded is String) points.addAll(decodePolyline(encoded));
        }
      }
      if (points.length < 2) {
        final encoded = route['overview_polyline']?['points'];
        if (encoded is! String) return null;
        points
          ..clear()
          ..addAll(decodePolyline(encoded));
      }
      if (points.length < 2) return null;
      return RoadRouteResult(
        points: points,
        distanceMeters: meters > 0 ? meters : lengthOf(points),
        durationSeconds: seconds > 0
            ? seconds
            : estimateSeconds(lengthOf(points)),
      );
    } catch (_) {
      return null;
    }
  }

  /// Decodes a Google encoded polyline.
  static List<LatLng> decodePolyline(String encoded) {
    final points = <LatLng>[];
    var index = 0, lat = 0, lng = 0;
    int next() {
      var result = 0, shift = 0;
      int byte;
      do {
        byte = encoded.codeUnitAt(index++) - 63;
        result |= (byte & 0x1f) << shift;
        shift += 5;
      } while (byte >= 0x20);
      return (result & 1) != 0 ? ~(result >> 1) : result >> 1;
    }

    while (index < encoded.length) {
      lat += next();
      lng += next();
      points.add(LatLng(lat / 1e5, lng / 1e5));
    }
    return points;
  }

  static Future<RoadRouteResult?> _fetch(
    LatLng source,
    LatLng destination,
  ) async {
    final google = await _fetchGoogle(source, destination);
    if (google != null) return google;
    final coordinates =
        '${source.longitude},${source.latitude};'
        '${destination.longitude},${destination.latitude}';
    final uri = Uri.https(_host, '/route/v1/driving/$coordinates', const {
      'overview': 'full',
      'geometries': 'geojson',
      'steps': 'false',
    });

    // One retry: the public router occasionally drops or rate-limits a call.
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final response = await http
            .get(uri, headers: const {'User-Agent': 'MoveZoPartner/1.0'})
            .timeout(const Duration(seconds: 12));
        if (response.statusCode >= 200 && response.statusCode < 300) {
          final parsed = parseResponse(response.body);
          if (parsed != null) return parsed;
        }
      } catch (_) {
        // Retry once, then give up.
      }
      if (attempt == 0) await Future<void>.delayed(const Duration(seconds: 1));
    }
    return null;
  }

  static RoadRouteResult? parseResponse(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map || decoded['routes'] is! List) return null;
      final routes = decoded['routes'] as List;
      if (routes.isEmpty || routes.first is! Map) return null;
      final route = Map<String, dynamic>.from(routes.first as Map);
      final geometry = route['geometry'];
      if (geometry is! Map || geometry['coordinates'] is! List) return null;
      final points = (geometry['coordinates'] as List)
          .whereType<List>()
          .where((coordinate) => coordinate.length >= 2)
          .map(
            (coordinate) => LatLng(
              (coordinate[1] as num).toDouble(),
              (coordinate[0] as num).toDouble(),
            ),
          )
          .toList();
      if (points.length < 2) return null;
      return RoadRouteResult(
        points: points,
        distanceMeters: (route['distance'] as num?)?.toDouble() ?? 0,
        durationSeconds: (route['duration'] as num?)?.toDouble() ?? 0,
      );
    } catch (_) {
      return null;
    }
  }
}
