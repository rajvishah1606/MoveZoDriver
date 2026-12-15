import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';

import '../../../core/services/head_out.dart';
import '../../../core/routes/app_navigator.dart';
import '../../../core/services/push_notification_payload.dart';
import '../../../core/services/push_notification_service.dart';
import '../../../core/services/shared_preferences.dart';
import '../provider/driver_home_provider.dart';
import '../../trip_module/provider/trip_provider.dart';
import '../provider/driver_socket_provider.dart';
import 'load_offer_popup.dart';
import 'request_closed_overlay.dart';
import '../../trip_module/models/trip_offer_data.dart';
import '../../vehicle/provider/vehicle_provider.dart';
import '../screens/driver_home_screen.dart';
import '../../shifting/screens/shifting_driver_screen.dart';
import '../../shifting/models/shifting_driver_data.dart';

/// Presents driver load offers above the root navigator so they remain visible
/// regardless of which app screen is currently open.
class DriverRequestOverlay extends StatefulWidget {
  const DriverRequestOverlay({
    required this.child,
    this.startRing,
    this.stopRing,
    super.key,
  });

  final Widget child;

  /// A new request is being shown (or waits to be): other popups hold back.
  static final ValueNotifier<bool> requestOnScreen = ValueNotifier(false);

  /// The new-request notification; tests pass their own.
  final Future<void> Function(Map<String, dynamic> offer)? startRing;
  final Future<void> Function()? stopRing;

  @override
  State<DriverRequestOverlay> createState() => _DriverRequestOverlayState();
}

class _DriverRequestOverlayState extends State<DriverRequestOverlay> {
  DriverSocketProvider? _provider;
  StreamSubscription<Map<String, dynamic>>? _pushSubscription;
  Map<String, dynamic>? _queuedPushOffer;
  String? _shownLoadId;
  bool get _requestOpen => _open;
  set _requestOpen(bool value) {
    _open = value;
    DriverRequestOverlay.requestOnScreen.value = value;
  }

  bool _open = false;

  /// Accept or Reject tapped on a notification, for its request's popup.
  final _answer = ValueNotifier<BannerAnswer?>(null);

  /// When each request was closed, so a late second delivery (socket and
  /// push) doesn't pop it up again.
  final Map<String, DateTime> _closed = {};
  static const _duplicateWindow = Duration(seconds: 60);

  /// Loads closed because the customer changed them: offered again soon.
  final Set<String> _changedLoads = {};

  void _markClosed(String? loadId) {
    if (loadId == null) return;
    if (_changedLoads.remove(loadId)) {
      _closed.remove(loadId);
      return;
    }
    _closed[loadId] = DateTime.now();
  }

  bool _justClosed(String loadId) {
    final at = _closed[loadId];
    return at != null && DateTime.now().difference(at) < _duplicateWindow;
  }

  bool _accepting = false;

  /// Tells the request card on screen why the server closed it.
  ValueNotifier<RequestClosedKind?>? _closedBy;
  Route<void>? _requestRoute;
  final Set<String> _shownShiftingRequests = {};
  bool _shiftingRequestOpen = false;

  /// A request notified but not on screen yet: in the background no frame
  /// is drawn, so it waits for the driver to come back.
  Map<String, dynamic>? _waitingOffer;

  void _startRing(Map<String, dynamic> offer) => unawaited(
    (widget.startRing ?? PushNotificationService.instance.startRequestRing)(
      offer,
    ),
  );

  void _stopRing() => unawaited(
    (widget.stopRing ?? PushNotificationService.instance.stopRequestRing)(),
  );

  @override
  void initState() {
    super.initState();
    _pushSubscription = PushNotificationService.instance.offerMessages.listen(
      _handlePushOffer,
    );
    _queuedPushOffer = PushNotificationService.instance.takePendingOffer();
    AppPreferences.sessionEnded.addListener(_forgetSignedOutUser);
  }

  /// The next account may be offered the same requests.
  void _forgetSignedOutUser() {
    _shownShiftingRequests.clear();
    _closed.clear();
    _answer.value = null;
    _queuedPushOffer = null;
    _shownLoadId = null;
    if (_waitingOffer != null) {
      _waitingOffer = null;
      _requestOpen = false;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = context.read<DriverSocketProvider>();
    if (identical(provider, _provider)) return;
    _provider?.removeListener(_handleSocketUpdate);
    _provider = provider..addListener(_handleSocketUpdate);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _handleSocketUpdate();
      final queued = _queuedPushOffer;
      _queuedPushOffer = null;
      if (queued != null) _handlePushOffer(queued);
    });
  }

  @override
  void dispose() {
    AppPreferences.sessionEnded.removeListener(_forgetSignedOutUser);
    if (_open) DriverRequestOverlay.requestOnScreen.value = false;
    _dropWatch?.cancel();
    _pushSubscription?.cancel();
    _provider?.removeListener(_handleSocketUpdate);
    super.dispose();
  }

  Future<void> _handlePushOffer(Map<String, dynamic> offer) async {
    final provider = _provider;
    if (provider == null) {
      _queuedPushOffer = offer;
      return;
    }
    final accessToken = await AppPreferences.getAccessToken();
    if (!mounted || accessToken == null || accessToken.trim().isEmpty) return;
    final loadId = PushNotificationPayload.extractLoadId(offer);
    if (_justClosed(loadId)) return;
    // No jobs while suspended for cancelling an accepted trip, or once the
    // driver stopped new requests after the current job.
    if (_noNewRequests) return;
    final action = offer[requestActionKey];
    if (action != null && loadId.isNotEmpty) {
      _answer.value = (loadId: loadId, accept: action == acceptRequestAction);
    }
    provider.handlePushOffer(offer);
  }

  /// The server decides how near the final drop a request is sent mid-trip
  /// (`willQueue`). Without that flag, this distance in metres applies.
  static const _nextOrderRadius = 1000.0;

  /// A fix vaguer than this can't be trusted to open the popup.
  static const _nextOrderMaxAccuracy = 50.0;

  Timer? _dropWatch;
  Position? _dropFix;

  /// True while a trip is in progress and the next-trip slot is taken, or the
  /// driver is not yet near its final drop: by the server's radius, else
  /// within [_nextOrderRadius].
  bool _holdForDrop() {
    final trips = context.read<TripProvider?>();
    final trip = trips?.activeTrip;
    if (trips == null || trip == null) return false;
    // The queue holds one trip: no more until it starts.
    if (trips.nextTripQueued) return true;
    // Sent to be queued: the server has already checked its own radius.
    final offer = _provider?.offer;
    if (offer != null && TripOfferData(offer).willQueue) return false;
    final drop = TripOfferData(trip).dropPoint;
    final fix = _dropFix;
    // No coordinates for the drop: nothing to measure, so don't block.
    if (drop == null) return false;
    if (fix == null || fix.accuracy > _nextOrderMaxAccuracy) return true;
    return Geolocator.distanceBetween(
          fix.latitude,
          fix.longitude,
          drop.latitude,
          drop.longitude,
        ) >
        _nextOrderRadius;
  }

  void _watchDrop() {
    if (_dropWatch != null) return;
    Future<void> read() async {
      try {
        final fix = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 8),
          ),
        );
        if (!mounted) return;
        _dropFix = fix;
        if (!_holdForDrop()) _handleSocketUpdate();
      } catch (_) {}
    }

    read();
    _dropWatch = Timer.periodic(const Duration(seconds: 10), (_) {
      if (_provider?.offer == null) {
        _dropWatch?.cancel();
        _dropWatch = null;
        return;
      }
      read();
    });
  }

  bool get _noNewRequests {
    final home = context.read<DriverHomeProvider?>();
    // No jobs until a vehicle is verified.
    final vehicles = context.read<VehicleProvider?>();
    // Time to head out for a scheduled job pauses new requests too.
    return (vehicles?.awaitingVehicleVerification ?? false) ||
        HeadOut.isPaused() ||
        (home != null && (home.isSuspended || home.stopAfterJob));
  }

  void _handleSocketUpdate() {
    if (!mounted) return;
    final provider = _provider;
    if (provider == null) return;

    if (_requestOpen &&
        !_shiftingRequestOpen &&
        provider.dismissReason != null) {
      // While our Accept is being sent, its own reply says what happened.
      if (_accepting) {
        provider.clearDismissReason();
        return;
      }
      // A request still waiting to be drawn was never seen: close quietly.
      final seen = _waitingOffer == null;
      final route = _requestRoute;
      final reasonKey = provider.dismissReason!;
      // The customer changed the request: close it quietly, and let the
      // changed one (same load) show when it comes.
      if (reasonKey == DriverSocketProvider.requestUpdatedReason) {
        provider.clearDismissReason();
        final id = _shownLoadId;
        if (id != null) _changedLoads.add(id);
        if (route != null && route.isActive) {
          AppNavigator.navigatorKey.currentState?.removeRoute(route);
        }
        _requestOpen = false;
        _shownLoadId = null;
        _waitingOffer = null;
        _stopRing();
        return;
      }
      final closedKind = reasonKey == 'accepted'
          ? RequestClosedKind.taken
          : RequestClosedKind.fromReasonKey(reasonKey);
      // The request card says it in place: no second popup.
      if (seen &&
          route is DialogRoute &&
          route.isActive &&
          _closedBy != null &&
          closedKind != null) {
        provider.clearDismissReason();
        _stopRing();
        _closedBy!.value = closedKind;
        return;
      }
      if (route != null && route.isActive) {
        AppNavigator.navigatorKey.currentState?.removeRoute(route);
      }
      _markClosed(_shownLoadId);
      _requestOpen = false;
      _shownLoadId = null;
      _waitingOffer = null;
      _stopRing();
      final reason = provider.dismissReason!;
      provider.clearDismissReason();
      // DA-15: another driver accepting it counts as taken.
      final kind = reason == 'accepted'
          ? RequestClosedKind.taken
          : RequestClosedKind.fromReasonKey(reason);
      final navigator = AppNavigator.navigatorKey.currentState;
      if (!seen) return;
      if (kind != null && navigator != null) {
        RequestClosedOverlay.show(navigator, kind);
      } else {
        _showMessage(reason);
      }
      return;
    }

    if (!_requestOpen && _noNewRequests) return;
    // During a trip, new requests wait until the final drop is near.
    if (!_requestOpen && _holdForDrop()) {
      _watchDrop();
      return;
    }
    _dropWatch?.cancel();
    _dropWatch = null;

    final offer = provider.offer;
    if (offer == null && !_requestOpen) {
      final shifting = provider.shifting.offers.where(
        (item) =>
            !_shownShiftingRequests.contains('${item.key}:${item.requestId}'),
      );
      if (shifting.isNotEmpty) {
        final item = shifting.first;
        _shownShiftingRequests.add('${item.key}:${item.requestId}');
        _requestOpen = true;
        _shiftingRequestOpen = true;
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _showShiftingRequest(item),
        );
      }
      return;
    }
    final loadId = offer?['loadId']?.toString();
    // A card that only says why its request closed gives way to a new one.
    if (_requestOpen &&
        _waitingOffer == null &&
        _closedBy?.value != null &&
        loadId != null &&
        loadId != _shownLoadId) {
      final old = _requestRoute;
      if (old != null && old.isActive) {
        AppNavigator.navigatorKey.currentState?.removeRoute(old);
      }
      _requestOpen = false;
      _requestRoute = null;
      _closedBy = null;
    }
    if (offer == null ||
        provider.isLoadingOffer ||
        loadId == null ||
        loadId.isEmpty ||
        loadId == _shownLoadId ||
        _justClosed(loadId) ||
        // Not for the vehicle the driver is online with.
        TripOfferData(offer).excludesVehicle(
          context.read<DriverHomeProvider?>()?.onlineVehicleId,
        ) ||
        // A newer request replaces one still waiting to be shown.
        (_requestOpen && _waitingOffer == null)) {
      return;
    }

    _shownLoadId = loadId;
    _requestOpen = true;
    _waitingOffer = offer;
    // Notify now, not when the screen is drawn: in the background that is
    // only after the driver reopens the app.
    _startRing(offer);
    final received = DateTime.now();
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        // Closed or replaced while waiting: nothing to show.
        if (!identical(_waitingOffer, offer)) return;
        _waitingOffer = null;
        // Time spent waiting in the background comes off the countdown.
        final waited = DateTime.now().difference(received).inSeconds;
        if (waited < 1) {
          _showRequest(offer);
          return;
        }
        final left = TripOfferData(offer).remainingSeconds - waited;
        if (left <= 0) {
          // It ran out unseen: no popup and no "you missed it".
          _markClosed(loadId);
          _requestOpen = false;
          _shownLoadId = null;
          _stopRing();
          _provider?.clearOffer();
          return;
        }
        _showRequest(offerWithTimeLeft(offer, left));
      })
      // The callback alone doesn't ask for a frame.
      ..ensureVisualUpdate();
  }

  Future<void> _showShiftingRequest(ShiftingDriverData item) async {
    final navigator = AppNavigator.navigatorKey.currentState;
    if (!mounted ||
        navigator == null ||
        _provider?.shifting.dataFor(item.key) == null) {
      _requestOpen = false;
      _shiftingRequestOpen = false;
      return;
    }
    final route = MaterialPageRoute<void>(
      builder: (_) => ShiftingDriverScreen(initial: item),
    );
    _requestRoute = route;
    unawaited(PushNotificationService.instance.startRequestRing());
    await navigator.push(route);
    unawaited(PushNotificationService.instance.stopRequestRing());
    if (!mounted) return;
    _requestRoute = null;
    _requestOpen = false;
    _shiftingRequestOpen = false;
    _handleSocketUpdate();
  }

  /// A new request pops up over whatever screen the driver is on.
  Future<void> _showRequest(Map<String, dynamic> offer) async {
    final requestContext = AppNavigator.navigatorKey.currentContext;
    if (!mounted || requestContext == null) {
      _requestOpen = false;
      _shownLoadId = null;
      _stopRing();
      return;
    }
    final closed = Completer<void>();
    final closedBy = _closedBy = ValueNotifier<RequestClosedKind?>(null);
    unawaited(
      showDriverRequestPopup(
        requestContext,
        offer,
        answer: _answer,
        closedBy: closedBy,
        onRoute: (route) {
          _requestRoute = route;
          // Accepted, declined, expired or closed by the server.
          route.popped.whenComplete(() {
            if (!closed.isCompleted) closed.complete();
          });
        },
        onAcceptanceChanged: (accepting) => _accepting = accepting,
      ),
    );
    await closed.future;
    final loadId = offer['loadId']?.toString();
    _markClosed(loadId);
    // Replaced by a newer request meanwhile: that one owns the state now.
    if (!identical(_closedBy, closedBy) && _requestOpen) return;
    _closedBy = null;
    _stopRing();
    if (!mounted) return;
    if (_provider?.offer?['loadId']?.toString() == loadId) {
      _provider?.clearOffer();
    }
    _requestRoute = null;
    _accepting = false;
    _provider?.clearDismissReason();
    _requestOpen = false;
    _shownLoadId = null;
  }

  void _showMessage(String message) {
    final context = AppNavigator.navigatorKey.currentContext;
    if (context == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: AppLocalizedText(message),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
