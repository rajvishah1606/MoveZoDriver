part of 'trip_components.dart';

class _TripMapPanelState extends State<TripMapPanel>
    with SingleTickerProviderStateMixin {
  /// Further than this from the line counts as leaving it: the line is
  /// re-drawn from the driver (at most every
  /// [TripMapPanel.rerouteMinInterval]).
  static const _offRouteMeters = 40.0;

  /// Closer than this, the marker is drawn on the line (GPS is often a few
  /// metres off the road).
  static const _snapMeters = 30.0;

  static const _distance = Distance();

  /// GPS fixes vaguer than this are ignored once a good one is known (a
  /// network fix can be hundreds of metres off and makes the marker jump).
  static const _goodAccuracyMeters = 50.0;

  /// Never trusted, even as a first rough position.
  static const _maxAccuracyMeters = 200.0;

  /// The phone's last known location is used only if this recent.
  static const _lastKnownMaxAge = Duration(minutes: 2);

  /// The whole line as last routed, and where it runs from / to.
  List<LatLng> _roadRoute = const [];
  LatLng? _routeFrom;
  LatLng? _routeTo;

  /// The line starts at the driver (not at the pickup pin).
  bool _routeFromDriver = false;
  bool _loadingRoute = false;
  RoadRouteResult? _routeResult;
  int _requestVersion = 0;

  /// Bumped for each new line, so the camera re-fits only then.
  int _routeVersion = 0;
  DateTime? _routedAt;

  /// The driver's progress along [_roadRoute]; null when off the line.
  RouteProgress? _progress;

  /// The driver's live position (raw GPS), while it is followed.
  LatLng? _driver;
  StreamSubscription<Position>? _positionSubscription;

  /// The marker glides from where it is shown to each new position over
  /// about the time between fixes, instead of jumping.
  late final AnimationController _glide;
  LatLng? _glideFrom;
  LatLng? _glideTo;
  DateTime? _lastFixAt;

  /// Direction of travel in degrees (0 = north), for the marker arrow.
  double _heading = 0;

  /// A jump this long (e.g. GPS catching up after a tunnel) isn't animated.
  static const _maxGlideMeters = 500.0;

  /// Where the driver marker is drawn right now.
  LatLng? get _shownDriver {
    final from = _glideFrom, to = _glideTo;
    if (from == null || to == null) return _driver;
    final t = _glide.value;
    return LatLng(
      from.latitude + (to.latitude - from.latitude) * t,
      from.longitude + (to.longitude - from.longitude) * t,
    );
  }

  /// GPS is off, denied or failing.
  bool _locationFailed = false;

  bool get _followDriver => widget.navigateToPickup || widget.showDriver;

  /// Where the driver is heading: the pickup, then the drop.
  LatLng? get _target => widget.navigateToPickup ? _pickup : _drop;

  LatLng? get _pickup => widget.source == null
      ? null
      : LatLng(widget.source!.latitude, widget.source!.longitude);

  LatLng? get _drop => widget.destination == null
      ? null
      : LatLng(widget.destination!.latitude, widget.destination!.longitude);

  /// The line still ahead of the driver (the whole line until they are on
  /// it).
  List<LatLng> get _lineAhead => _progress?.remaining(_roadRoute) ?? _roadRoute;

  @override
  void initState() {
    super.initState();
    _glide = AnimationController(vsync: this, value: 1);
    if (_followDriver) unawaited(_followPosition());
    if (widget.navigateToPickup) {
      // Render the known trip endpoints immediately while GPS warms up. The
      // first driver fix replaces this with the live driver → pickup route.
      final pickup = _pickup;
      final drop = _drop;
      if (pickup != null && drop != null) {
        final fallback = RoadRouteService.straightLine(pickup, drop);
        _roadRoute = fallback.points;
        _routeFrom = pickup;
        _routeTo = drop;
        _routeResult = fallback;
        _routeVersion++;
        unawaited(_loadRoadRoute(from: pickup, to: drop));
      } else {
        _loadingRoute = true;
      }
    } else {
      // In transit: pickup → drop, followed live once the driver is known.
      unawaited(_loadRoadRoute(from: _pickup, to: _drop));
    }
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _glide.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant TripMapPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_samePoint(oldWidget.source, widget.source) ||
        !_samePoint(oldWidget.destination, widget.destination) ||
        !_sameRoutePoints(oldWidget.routePoints, widget.routePoints)) {
      final driver = _driver;
      if (widget.navigateToPickup && driver != null) {
        unawaited(_loadRoadRoute(from: driver, to: _pickup, fromDriver: true));
      } else if (widget.showDriver && driver != null) {
        // In transit, the next stop (or the drop) changed: route from where
        // the driver is now, so the line, distance and time follow at once.
        unawaited(_loadRoadRoute(from: driver, to: _drop, fromDriver: true));
      } else if (!widget.navigateToPickup || _locationFailed) {
        unawaited(_loadRoadRoute(from: _pickup, to: _drop));
      }
    }
  }

  static bool _samePoint(TripGeoPoint? a, TripGeoPoint? b) =>
      a?.latitude == b?.latitude && a?.longitude == b?.longitude;

  bool _sameRoutePoints(List<TripGeoPoint> a, List<TripGeoPoint> b) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (!_samePoint(a[index], b[index])) return false;
    }
    return true;
  }

  /// Follows the driver's GPS: moves the marker along the line on every fix
  /// and re-draws the line from the driver when they leave it.
  Future<void> _followPosition() async {
    Stream<Position> stream;
    if (widget.positions != null) {
      stream = widget.positions!();
    } else {
      try {
        if (!await Geolocator.isLocationServiceEnabled()) {
          return _onLocationFailed();
        }
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission != LocationPermission.whileInUse &&
            permission != LocationPermission.always) {
          return _onLocationFailed();
        }
      } catch (_) {
        return _onLocationFailed();
      }
      stream = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          // Small steps keep the marker's movement smooth.
          distanceFilter: 3,
        ),
      );
    }
    if (!mounted) return;
    _positionSubscription = stream.listen(
      _onPosition,
      onError: (Object _) => _onLocationFailed(),
    );
    // Draw straight away from the phone's last known location instead of
    // waiting for the first live fix (which can take a while).
    if (widget.positions == null) {
      try {
        final last = await Geolocator.getLastKnownPosition();
        final fresh =
            last != null &&
            DateTime.now().difference(last.timestamp) <= _lastKnownMaxAge &&
            last.accuracy <= _goodAccuracyMeters * 2;
        if (fresh && mounted && _driver == null) _onPosition(last);
      } catch (_) {
        // Not available: the live stream will provide the first fix.
      }
    }
  }

  void _onLocationFailed() {
    if (!mounted) return;
    setState(() => _locationFailed = true);
    // Without the driver's location, still show the trip (pickup → drop).
    if (widget.navigateToPickup && _driver == null) {
      unawaited(_loadRoadRoute(from: _pickup, to: _drop));
    }
  }

  void _onPosition(Position position) {
    if (!mounted) return;
    // Skip vague fixes: keep the last good position instead of jumping.
    if (position.accuracy > _maxAccuracyMeters ||
        (_driver != null && position.accuracy > _goodAccuracyMeters)) {
      return;
    }
    final driver = LatLng(position.latitude, position.longitude);
    // Where the driver is on the line (searching ahead of the last spot).
    final progress = RoadRouteService.progressOn(
      _roadRoute,
      driver,
      fromSegment: _progress?.segment ?? 0,
    );
    final onLine =
        progress != null && progress.offRouteMeters <= _offRouteMeters;
    final shownAt = progress != null && progress.offRouteMeters <= _snapMeters
        ? progress.snapped
        : driver;
    _glideTowards(shownAt, position);
    setState(() {
      _driver = driver;
      _progress = onLine ? progress : null;
      _locationFailed = false;
    });

    // Both stages follow the driver: the line runs from them to the pickup
    // (before pickup) or the drop (in transit), re-drawn when they leave
    // it. In transit the planned pickup → drop road stays underneath.
    final noDriverLine = widget.navigateToPickup
        ? !_routeFromDriver
        : !_routeFromDriver && !onLine;
    final leftLine =
        !onLine &&
        (_routedAt == null ||
            DateTime.now().difference(_routedAt!) >=
                TripMapPanel.rerouteMinInterval);
    if (noDriverLine || (_roadRoute.isNotEmpty && leftLine)) {
      unawaited(_loadRoadRoute(from: driver, to: _target, fromDriver: true));
    }
  }

  void _glideTowards(LatLng target, Position position) {
    final now = DateTime.now();
    final from = _shownDriver;
    final sinceLast = _lastFixAt == null
        ? Duration.zero
        : now.difference(_lastFixAt!);
    _lastFixAt = now;
    final moved = from == null
        ? 0.0
        : _distance.as(LengthUnit.Meter, from, target);
    // Face the way the driver is going: the GPS heading while moving,
    // else the direction of this step (ignoring GPS jitter).
    if (position.speed > 1.5 && position.heading >= 0) {
      _turnTo(position.heading);
    } else if (moved > 3 && from != null) {
      _turnTo(_distance.bearing(from, target));
    }
    if (from == null || moved > _maxGlideMeters) {
      _glideFrom = target;
      _glideTo = target;
      _glide.value = 1;
      return;
    }
    _glideFrom = from;
    _glideTo = target;
    final ms = sinceLast.inMilliseconds.clamp(400, 2000);
    _glide
      ..duration = Duration(milliseconds: ms)
      ..forward(from: 0);
  }

  /// Turns by the shortest way (359° → 1° is +2°, not −358°), keeping
  /// [_heading] continuous so the arrow never spins round.
  void _turnTo(double degrees) {
    final delta = ((degrees - _heading) % 360 + 540) % 360 - 180;
    _heading += delta;
  }

  /// Draws the road line [from] → [to]. A re-route keeps the old line on
  /// screen until the new one arrives.
  Future<void> _loadRoadRoute({
    required LatLng? from,
    required LatLng? to,
    bool fromDriver = false,
  }) async {
    final requestVersion = ++_requestVersion;
    if (from == null || to == null) {
      setState(() {
        _roadRoute = const [];
        _routeFrom = from;
        _routeTo = to;
        _progress = null;
        _loadingRoute = false;
        _routeResult = null;
      });
      return;
    }
    _routedAt = DateTime.now();
    if (_roadRoute.isEmpty) setState(() => _loadingRoute = true);

    final result =
        await RoadRouteService.route(source: from, destination: to) ??
        (fromDriver ? null : _backendRoute(from, to)) ??
        // Nothing reachable: still connect the pins (drawn dashed).
        RoadRouteService.straightLine(from, to);
    if (!mounted || requestVersion != _requestVersion) return;
    final driver = _driver;
    setState(() {
      _roadRoute = result.points;
      _routeFrom = from;
      _routeTo = to;
      _routeFromDriver = fromDriver;
      _routeVersion++;
      _loadingRoute = false;
      _routeResult = result;
      final progress = driver == null
          ? null
          : RoadRouteService.progressOn(result.points, driver);
      _progress = progress != null && progress.offRouteMeters <= _offRouteMeters
          ? progress
          : null;
    });
  }

  /// The backend's pickup → drop geometry, when it has real road points
  /// between the pins (flipped if sent as [lat, lng]).
  RoadRouteResult? _backendRoute(LatLng source, LatLng destination) {
    if (widget.routePoints.length < 3) return null;
    final aligned = RoadRouteService.alignRoute(
      widget.routePoints
          .map((point) => LatLng(point.latitude, point.longitude))
          .toList(),
      source: source,
      destination: destination,
    );
    if (aligned == null) return null;
    final meters = RoadRouteService.lengthOf(aligned);
    return RoadRouteResult(
      points: aligned,
      distanceMeters: meters,
      durationSeconds: RoadRouteService.estimateSeconds(meters),
      approximate: true,
    );
  }

  /// Distance and time still ahead: the routed figures scaled to the part
  /// of the line not yet driven.
  ({double meters, double seconds})? get _remaining {
    final result = _routeResult;
    if (result == null) return null;
    if (_progress == null || result.distanceMeters <= 0) {
      return (meters: result.distanceMeters, seconds: result.durationSeconds);
    }
    final total = RoadRouteService.lengthOf(_roadRoute);
    final ahead = RoadRouteService.lengthOf(_lineAhead);
    final share = total <= 0 ? 1.0 : (ahead / total).clamp(0.0, 1.0);
    return (
      meters: result.distanceMeters * share,
      seconds: result.durationSeconds * share,
    );
  }

  /// Opens Google Maps (app if installed, otherwise browser) with driving
  /// directions to where the driver is going next: the pickup before
  /// pickup, the drop in transit. The origin is left out so Google Maps
  /// starts from the phone's current location.
  Future<void> _openGoogleMaps() async {
    final destination = widget.navigateToPickup ? _pickup : _drop;
    if (destination == null) return;
    final uri = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': '${destination.latitude},${destination.longitude}',
      'travelmode': 'driving',
    });
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) await launchUrl(uri, mode: LaunchMode.platformDefault);
    } catch (_) {
      // Ignore: no app/browser available to handle the link.
    }
  }

  String? _reported;

  /// Passes the distance ahead to [TripMapPanel.onRemaining], after the frame
  /// (the listener rebuilds) and only when it changes by 100 m.
  void _report(({double meters, double seconds})? remaining) {
    final listener = widget.onRemaining;
    if (listener == null) return;
    final approximate = _routeResult?.approximate ?? false;
    final value = remaining == null
        ? ''
        : '${(remaining.meters / 100).round()}$approximate';
    if (value == _reported) return;
    _reported = value;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      listener(
        remaining == null
            ? null
            : (meters: remaining.meters, approximate: approximate),
      );
    });
  }

  List<Widget> _etaBadges(
    ({double meters, double seconds})? remaining,
    bool approximate,
  ) {
    final mark = approximate ? '~' : '';
    final minutes = remaining == null ? 0 : (remaining.seconds / 60).ceil();
    return [
      Positioned(
        left: 10,
        top: 10,
        child: _MapBadge(
          label: 'Distance',
          value: remaining == null
              ? '—'
              : '$mark${(remaining.meters / 1000).toStringAsFixed(1)} KM',
          note: 'Left',
          align: CrossAxisAlignment.start,
        ),
      ),
      Positioned(
        right: 10,
        top: 10,
        child: _MapBadge(
          label: 'ETA',
          value: remaining == null
              ? '—'
              : '$mark${DateFormat('hh:mm a').format(DateTime.now().add(Duration(minutes: minutes))).toUpperCase()}',
          note: remaining == null
              ? null
              : minutes >= 60
              ? 'trip_stop_time_left_hm'.tr(
                  args: ['${minutes ~/ 60}', '${minutes % 60}'],
                )
              : 'trip_stop_time_left_m'.tr(args: ['$minutes']),
          align: CrossAxisAlignment.end,
        ),
      ),
      // Above the map's own Google logo, which must stay visible.
      Positioned(
        left: 10,
        bottom: 34,
        child: Material(
          color: colorSurface,
          elevation: 2,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            key: const ValueKey('trip-map-google-maps'),
            borderRadius: BorderRadius.circular(10),
            onTap: _openGoogleMaps,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.map_rounded, size: 18, color: colorsecondary),
                  const SizedBox(width: 6),
                  AppLocalizedText(
                    'Google Maps',
                    translate: false,
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular,
                      fontWeight: FontWeight.w700,
                      color: colorRegularSubText,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.open_in_new_rounded,
                    size: 14,
                    color: colorRegularSubText,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    // Google Maps style: only where the driver is going next. Before pickup
    // that is the pickup pin; after pickup the pickup pin and the old
    // pickup road go, leaving driver → drop.
    final inTransit = widget.showDriver && !widget.navigateToPickup;
    const planned = <LatLng>[];
    final destination = _routeTo ?? _target;
    final driver = _followDriver ? _driver : null;
    final fitPoints = [
      ...(_roadRoute.isNotEmpty ? _roadRoute : [?_routeFrom, ?destination]),
      if (widget.navigateToPickup) ?_pickup,
      ?driver,
    ];
    // The stop screen's badges only speak of the driver's way: nothing until
    // a route from their position is in.
    final remaining = widget.etaBadges && !_routeFromDriver ? null : _remaining;

    _report(remaining);
    final approximate = _routeResult?.approximate ?? false;

    return AspectRatio(
      aspectRatio: widget.aspectRatio,
      child: Container(
        decoration: BoxDecoration(
          color: themed(0xFFE9EEF3),
          borderRadius: BorderRadius.circular(10),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Stack(
            children: [
              Positioned.fill(
                child: fitPoints.length >= 2
                    // The driver glides between GPS fixes: redrawn per frame.
                    ? AnimatedBuilder(
                        animation: _glide,
                        builder: (context, _) {
                          final scene = TripMapScene(
                            plannedLine: planned,
                            // Only the road still ahead.
                            liveLine: _lineAhead,
                            // Straight fallback lines have two points.
                            liveDashed: _roadRoute.length == 2,
                            pickup: inTransit ? null : _pickup,
                            drop: widget.navigateToPickup ? null : _drop,
                            driver: driver == null
                                ? null
                                : (_shownDriver ?? driver),
                            heading: _heading,
                            fitPoints: fitPoints,
                            fitVersion: _routeVersion,
                          );
                          return TripMapPanel.debugRenderer?.call(scene) ??
                              _GoogleTripMap(
                                scene: scene,
                                onTap: _openGoogleMaps,
                              );
                        },
                      )
                    : Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: AppLocalizedText(
                            _loadingRoute
                                ? 'Finding your location…'
                                : widget.navigateToPickup && _locationFailed
                                ? 'Enable location access to show directions to pickup.'
                                : 'Map location unavailable',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
              ),
              if (widget.etaBadges)
                ..._etaBadges(remaining, approximate)
              else ...[
                Positioned(
                  left: 12,
                  top: 12,
                  child: _MapBadge(
                    label: 'Distance',
                    value: remaining == null
                        ? '—'
                        : '${approximate ? '~' : ''}'
                              '${(remaining.meters / 1000).toStringAsFixed(1)} KM',
                  ),
                ),
                Positioned(
                  right: 12,
                  top: 12,
                  child: _MapBadge(
                    label: 'Travel time',
                    value: remaining == null
                        ? '—'
                        : '${approximate ? '~' : ''}'
                              '${(remaining.seconds / 60).ceil()} min',
                  ),
                ),
              ],
              if (_loadingRoute)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Center(
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: themed(0xFF1648FF),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What the trip map shows: the lines, the pins and the driver. Built by
/// [TripMapPanel]'s state and drawn on Google Maps (tests read it instead).
class TripMapScene {
  const TripMapScene({
    required this.plannedLine,
    required this.liveLine,
    required this.liveDashed,
    required this.pickup,
    required this.drop,
    required this.driver,
    required this.heading,
    required this.fitPoints,
    required this.fitVersion,
  });

  /// In transit, the planned pickup → drop road, drawn faintly.
  final List<LatLng> plannedLine;

  /// The road still ahead (driver → pickup, or → drop).
  final List<LatLng> liveLine;

  /// Only a straight-line estimate (no road route): drawn dashed.
  final bool liveDashed;
  final LatLng? pickup;
  final LatLng? drop;

  /// Where the driver is drawn (gliding between GPS fixes).
  final LatLng? driver;

  /// Direction of travel, degrees clockwise from north.
  final double heading;

  /// What the camera fits; re-fitted when [fitVersion] changes (a new line).
  final List<LatLng> fitPoints;
  final int fitVersion;
}

/// The trip map on Google Maps: the route line, pickup and drop pins and
/// the driver's arrow, turned to the direction of travel.
class _GoogleTripMap extends StatefulWidget {
  const _GoogleTripMap({required this.scene, required this.onTap});

  final TripMapScene scene;
  final VoidCallback onTap;

  @override
  State<_GoogleTripMap> createState() => _GoogleTripMapState();
}

class _GoogleTripMapState extends State<_GoogleTripMap> {
  gm.GoogleMapController? _controller;
  gm.BitmapDescriptor? _arrow;
  gm.BitmapDescriptor? _pickupDot;

  /// The route line: Google Maps' navigation blue.
  static const _routeBlue = Color(0xFF4C8DFF);
  int? _fittedVersion;

  static Future<gm.BitmapDescriptor>? _arrowIcon;
  static Future<gm.BitmapDescriptor>? _pickupMarker;

  /// The pickup: a green dot with a white ring, as on Google Maps.
  static Future<gm.BitmapDescriptor> _pickupIcon() =>
      _pickupMarker ??= () async {
        const size = 64.0;
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        const center = Offset(size / 2, size / 2);
        canvas.drawCircle(center, 28, Paint()..color = Colors.white);
        canvas.drawCircle(center, 20, Paint()..color = const Color(0xFF18AE00));
        canvas.drawCircle(center, 8, Paint()..color = Colors.white);
        final image = await recorder.endRecording().toImage(
          size.toInt(),
          size.toInt(),
        );
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        return gm.BitmapDescriptor.bytes(
          bytes!.buffer.asUint8List(),
          width: 22,
          height: 22,
        );
      }();

  @override
  void initState() {
    super.initState();
    _driverArrow().then((icon) {
      if (mounted) setState(() => _arrow = icon);
    });
    _pickupIcon().then((icon) {
      if (mounted) setState(() => _pickupDot = icon);
    });
  }

  @override
  void didUpdateWidget(covariant _GoogleTripMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new line: show all of it again.
    if (widget.scene.fitVersion != _fittedVersion) unawaited(_fit());
  }

  static gm.LatLng _g(LatLng point) =>
      gm.LatLng(point.latitude, point.longitude);

  /// The driver's arrow: a blue navigation arrow on a white disc.
  static Future<gm.BitmapDescriptor> _driverArrow() => _arrowIcon ??= () async {
    const size = 96.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const center = Offset(size / 2, size / 2);
    canvas.drawCircle(
      center + const Offset(0, 2),
      40,
      Paint()
        ..color = const Color(0x33000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawCircle(center, 40, Paint()..color = Colors.white);
    const icon = Icons.navigation_rounded;
    final painter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontSize: 60,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          color: const Color(0xFF1648FF),
        ),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      center - Offset(painter.width / 2, painter.height / 2),
    );
    final image = await recorder.endRecording().toImage(
      size.toInt(),
      size.toInt(),
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return gm.BitmapDescriptor.bytes(
      bytes!.buffer.asUint8List(),
      width: 40,
      height: 40,
    );
  }();

  Future<void> _fit() async {
    final controller = _controller;
    final points = widget.scene.fitPoints;
    if (controller == null || points.length < 2) return;
    _fittedVersion = widget.scene.fitVersion;
    var south = points.first.latitude, north = south;
    var west = points.first.longitude, east = west;
    for (final point in points) {
      south = point.latitude < south ? point.latitude : south;
      north = point.latitude > north ? point.latitude : north;
      west = point.longitude < west ? point.longitude : west;
      east = point.longitude > east ? point.longitude : east;
    }
    try {
      await controller.animateCamera(
        gm.CameraUpdate.newLatLngBounds(
          gm.LatLngBounds(
            southwest: gm.LatLng(south, west),
            northeast: gm.LatLng(north, east),
          ),
          56,
        ),
      );
    } catch (_) {
      // The map isn't laid out yet: fitted on the next new line.
      _fittedVersion = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scene = widget.scene;
    final first = scene.fitPoints.first;
    return gm.GoogleMap(
      // Always Google's light map, also on phones in dark mode.
      colorScheme: gm.MapColorScheme.light,
      initialCameraPosition: gm.CameraPosition(target: _g(first), zoom: 13),
      onMapCreated: (controller) {
        _controller = controller;
        // Let the map lay out before fitting the route.
        Future<void>.delayed(const Duration(milliseconds: 300), _fit);
      },
      onTap: (_) => widget.onTap(),
      myLocationEnabled: false,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      compassEnabled: false,
      // Inside a scrolling page: the map still pans and zooms.
      gestureRecognizers: {
        Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
      },
      polylines: {
        if (scene.plannedLine.length >= 2)
          gm.Polyline(
            polylineId: const gm.PolylineId('planned'),
            points: [for (final p in scene.plannedLine) _g(p)],
            color: colorsecondary.withValues(alpha: 0.4),
            width: 5,
            zIndex: 1,
          ),
        if (scene.liveLine.length >= 2)
          gm.Polyline(
            polylineId: const gm.PolylineId('route'),
            points: [for (final p in scene.liveLine) _g(p)],
            color: _routeBlue,
            width: 6,
            zIndex: 2,
            jointType: gm.JointType.round,
            startCap: gm.Cap.roundCap,
            endCap: gm.Cap.roundCap,
            patterns: scene.liveDashed
                ? [gm.PatternItem.dash(24), gm.PatternItem.gap(14)]
                : const [],
          ),
      },
      markers: {
        if (scene.pickup case final pickup?)
          gm.Marker(
            markerId: const gm.MarkerId('pickup'),
            position: _g(pickup),
            icon:
                _pickupDot ??
                gm.BitmapDescriptor.defaultMarkerWithHue(
                  gm.BitmapDescriptor.hueGreen,
                ),
            anchor: const Offset(0.5, 0.5),
            zIndexInt: 1,
          ),
        if (scene.drop case final drop?)
          gm.Marker(
            markerId: const gm.MarkerId('drop'),
            position: _g(drop),
            // The destination: a red-orange pin.
            icon: gm.BitmapDescriptor.defaultMarkerWithHue(
              gm.BitmapDescriptor.hueOrange,
            ),
            zIndexInt: 1,
          ),
        if (scene.driver case final driver?)
          gm.Marker(
            markerId: const gm.MarkerId('driver'),
            position: _g(driver),
            icon: _arrow ?? gm.BitmapDescriptor.defaultMarker,
            rotation: scene.heading % 360,
            flat: true,
            anchor: const Offset(0.5, 0.5),
            zIndexInt: 3,
          ),
      },
    );
  }
}
