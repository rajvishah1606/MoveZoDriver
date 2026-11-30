part of 'trip_components.dart';

/// Keeps the driver inside an accepted trip until it is delivered: the
/// phone's back button (and back gesture) does nothing except say so.
/// The trip's own buttons (next step, cancel / can't reach customer) are
/// the only ways forward or out. Pair with `TripPageHeader(showBack: false)`.
///
/// Given a [tripId], it also notices when the customer cancels the trip
/// (socket `trip:status` / `load:cancelled`, with a slow status check as a
/// fallback for a missed event), tells the driver and returns home. It also
/// loads the trip as the active one, which starts the driver's trip location
/// feed (`DriverHomeProvider.trackTrip`).
class TripFlowLock extends StatefulWidget {
  const TripFlowLock({
    super.key,
    required this.child,
    this.tripId,
    this.loadId,
  });

  final Widget child;
  final String? tripId;
  final String? loadId;

  @override
  State<TripFlowLock> createState() => _TripFlowLockState();
}

class _TripFlowLockState extends State<TripFlowLock>
    with WidgetsBindingObserver {
  static const _checkEvery = Duration(seconds: 10);
  Timer? _timer;
  bool _handled = false;

  String get _tripId => widget.tripId?.trim() ?? '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_tripId.isNotEmpty) {
      _timer = Timer.periodic(_checkEvery, (_) => _poll());
      // After the first frame: loading notifies listeners.
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadActiveTrip());
    }
  }

  /// Accepting a trip only keeps its id, so fetch the trip here: without it
  /// the customer gets no driver location or ETA.
  void _loadActiveTrip() {
    if (_handled || !mounted) return;
    final trips = context.read<TripProvider?>();
    if (trips != null) unawaited(trips.refreshActiveTrip(_tripId));
  }

  /// Back in the app: a cancellation may have happened meanwhile.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_poll());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    if (_handled || !mounted) return;
    final trips = context.read<TripProvider?>();
    if (trips == null || trips.cancelledByDriverHere(_tripId)) return;
    if (await trips.isTripCancelledOnServer(_tripId)) {
      _onCancelled();
    } else if (mounted && trips.trackableTripId != _tripId) {
      _loadActiveTrip(); // The first load failed: try again.
    }
  }

  bool _cancelledBySocket(DriverSocketProvider socket) {
    final status = socket.statusForTrip(_tripId)?.toLowerCase();
    if (status == 'cancelled' || status == 'canceled') return true;
    final loadId = widget.loadId?.trim() ?? '';
    return loadId.isNotEmpty && socket.isLoadCancelled(loadId);
  }

  Future<void> _onCancelled() async {
    if (_handled || !mounted) return;
    _handled = true;
    _timer?.cancel();
    final trips = context.read<TripProvider?>();
    // Another trip screen underneath is already telling the driver.
    if (trips != null && !trips.claimCancellationNotice(_tripId)) return;
    await AppPreferences.removeTripProgress(_tripId);
    await AppPreferences.removeTripDeliveryOtp(_tripId);
    await AppPreferences.removeTripDetention(_tripId);
    if (!mounted) return;
    // Refresh the lists so the cancelled job leaves Active orders.
    if (trips != null) unawaited(trips.loadOrders());
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        // Figma DA-11 (without its outdated compensation card): the
        // customer-cancelled art, a red banner and Back to Home.
        child: AlertDialog(
          key: const ValueKey('trip-cancelled-by-customer'),
          contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                CommonImages.customerCancelled,
                key: const ValueKey('trip-cancelled-art'),
                height: 110,
                fit: BoxFit.contain,
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: themed(0xFFFDECEC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: themed(0xFFF5B5B5)),
                ),
                child: Column(
                  children: [
                    AppLocalizedText(
                      'trip_cancelled_by_customer_title'.tr(),
                      translate: false,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: themed(0xFFC62828),
                      ),
                    ),
                    const SizedBox(height: 4),
                    AppLocalizedText(
                      'trip_cancelled_by_customer_body'.tr(),
                      translate: false,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              key: const ValueKey('trip-cancelled-home'),
              onPressed: () => Navigator.pop(dialogContext),
              child: AppLocalizedText(
                'trip_cancelled_back_home'.tr(),
                translate: false,
              ),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, Routes.driverHome, (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    if (_tripId.isNotEmpty && !_handled) {
      final socket = context.watch<DriverSocketProvider?>();
      final trips = context.watch<TripProvider?>();
      if (((socket != null && _cancelledBySocket(socket)) ||
              (trips?.isCancelledElsewhere(_tripId) ?? false)) &&
          !(trips?.cancelledByDriverHere(_tripId) ?? false)) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _onCancelled());
      }
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              key: const ValueKey('trip-locked-message'),
              behavior: SnackBarBehavior.floating,
              content: AppLocalizedText('trip_locked_message'.tr()),
            ),
          );
      },
      child: widget.child,
    );
  }
}
