import 'package:movezodriver/core/services/scheduled_job_limit.dart';
import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/movezo_confirm_sheet.dart';
import '../../driver/driver_availability.dart';
import '../../driver/provider/driver_home_provider.dart';
import '../../orders/models/driver_bid.dart';
import '../../orders/widgets/bid_card.dart';
import '../../trip_module/models/trip_offer_data.dart';
import '../../trip_module/widgets/trip_components.dart';
import '../../trip_module/widgets/trip_extra_stops.dart';
import '../../trip_module/provider/trip_provider.dart';
import '../../trip_module/screens/pickup_direction_screen.dart';
import '../../vehicle/provider/vehicle_provider.dart';
import '../../vehicle/vehicle_expiry.dart';
import '../models/active_search_job.dart';
import '../provider/active_search_provider.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';

/// DA-01: the Job Board (from the Home card): nearby deliveries and scheduled
/// shifting requests, refreshed every 15 seconds, each with Accept.
class ActiveJobSearchScreen extends StatelessWidget {
  const ActiveJobSearchScreen({super.key, this.provider, this.initialTab = 0});

  /// The index of the My Bids tab.
  static const myBidsTab = 2;

  /// My Bids is hidden for now; true shows the tab again.
  static const showMyBids = false;

  /// The tab open at the start (Available Now).
  final int initialTab;

  /// The Job Board opened on My Bids.
  static Route<void> myBidsRoute() => MaterialPageRoute<void>(
    builder: (_) => const ActiveJobSearchScreen(initialTab: myBidsTab),
  );

  /// For tests; otherwise one is created for the screen.
  final ActiveSearchProvider? provider;

  @override
  Widget build(BuildContext context) => provider == null
      ? ChangeNotifierProvider(
          create: (_) => ActiveSearchProvider(),
          child: _ActiveJobSearchView(initialTab),
        )
      : ChangeNotifierProvider.value(
          value: provider!,
          child: _ActiveJobSearchView(initialTab),
        );
}

class _ActiveJobSearchView extends StatefulWidget {
  const _ActiveJobSearchView(this.initialTab);
  final int initialTab;

  @override
  State<_ActiveJobSearchView> createState() => _ActiveJobSearchViewState();
}

class _ActiveJobSearchViewState extends State<_ActiveJobSearchView>
    with WidgetsBindingObserver {
  /// Ticks the offer countdowns.
  Timer? _clock;

  /// Kept to stop its refreshes when the screen closes.
  late final ActiveSearchProvider _search;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _search = context.read<ActiveSearchProvider>()
      ..addListener(_syncSuspension);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _search.start();
      // For vehicle names, the vehicle to accept with and (DA-01) the
      // radius for the vehicle class.
      final vehicles = context.read<VehicleProvider?>();
      if (vehicles != null) {
        _vehicles = vehicles..addListener(_applyAutoRadius);
        _applyAutoRadius();
        if (vehicles.vehicles.isEmpty) vehicles.loadVehicles();
        if (vehicles.vehicleClasses.isEmpty) vehicles.loadVehicleClasses();
      }
      // My Bids.
      context.read<TripProvider?>()?.loadOrders();
    });
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final search = context.read<ActiveSearchProvider>();
      if (search.isSuspended) {
        // At zero the feed is refreshed; the server decides eligibility.
        if (search.suspensionRemaining == Duration.zero &&
            !search.isLoading &&
            !_refreshedAtZero) {
          _refreshedAtZero = true;
          search.load(quiet: true);
        }
        setState(() {});
      } else if (search.jobs.any((job) => job.deadline != null)) {
        setState(() {});
      }
    });
  }

  /// One feed refresh per suspension end, not one every second.
  bool _refreshedAtZero = false;
  DateTime? _syncedSuspension;

  /// Passes the server's suspension (`meta.suspension`) to Home, so going
  /// online and offers follow it too.
  void _syncSuspension() {
    if (!mounted || !_search.loaded) return;
    final until = _search.suspendedUntil;
    if (until != _syncedSuspension) {
      _syncedSuspension = until;
      _refreshedAtZero = false;
      context.read<DriverHomeProvider?>()?.syncSuspension(until);
    }
  }

  /// PDF §3: refresh the feed (and the countdown) when the app resumes.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _search.load(quiet: true);
  }

  VehicleProvider? _vehicles;

  /// DA-01: the radius follows the driver's vehicle class.
  void _applyAutoRadius() {
    final km = _vehicles?.autoRadiusKm;
    if (km != null && mounted) _search.applyAutoRadius(km);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _search.removeListener(_syncSuspension);
    _vehicles?.removeListener(_applyAutoRadius);
    _clock?.cancel();
    _search.stop();
    super.dispose();
  }

  void _message(String text, {bool success = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: AppLocalizedText(text),
          behavior: SnackBarBehavior.floating,
          backgroundColor: success
              ? Colors.green.shade700
              : Colors.red.shade700,
        ),
      );
  }

  /// Usable vehicles (not expired, inactive or under review), those of the
  /// job's class first.
  List<Map<String, dynamic>> _vehiclesFor(ActiveSearchJob job) {
    final all =
        context
            .read<VehicleProvider?>()
            ?.vehicles
            .where(
              (vehicle) => const {
                VehicleExpiryState.active,
                VehicleExpiryState.expiring,
              }.contains(VehicleExpiry.of(vehicle).state),
            )
            .toList() ??
        const [];
    final matching = all
        .where(
          (vehicle) =>
              job.vehicleClass.isEmpty ||
              vehicle['vehicleClass']?.toString() == job.vehicleClass,
        )
        .toList();
    return matching.isNotEmpty ? matching : all;
  }

  /// An accepted job's trip is loading before its screen opens.
  bool _openingTrip = false;

  /// The accept sheet for a scheduled job: slot, route, earning and whether
  /// it overlaps a job already accepted.
  Future<bool> _confirmScheduled(ActiveSearchJob job, TripProvider? trips) {
    final slot = job.scheduledAt;
    final end = TripOfferData(job.raw).scheduledWindowEnd;
    final clash = slot == null
        ? null
        : _clashWith(trips?.upcomingOrders ?? const [], slot, end);
    final lines = [
      if (slot != null) _JobCard._slotText(job, slot),
      [job.pickupArea, job.dropArea].where((p) => p.isNotEmpty).join(' → '),
      if (job.earning != null)
        '${'next_job_you_earn'.tr()} ${_FareLine._rupees(job.earning!)}',
      clash == null
          ? 'sched_accept_no_clash'.tr()
          : 'sched_accept_clash'.tr(args: [clash]),
    ].where((line) => line.isNotEmpty).join('\n');
    return showMovezoConfirmSheet(
      context,
      title: 'sched_accept_title',
      message: lines,
      confirmLabel: 'sched_accept_confirm',
      cancelLabel: 'sched_accept_back',
    );
  }

  /// The accepted job whose slot overlaps [start]–[end] (a job with no
  /// window counts as two hours), "10:00 AM", or null.
  static String? _clashWith(
    List<Map<String, dynamic>> accepted,
    DateTime start,
    DateTime? end,
  ) {
    final stop = end != null && end.isAfter(start)
        ? end
        : start.add(const Duration(hours: 2));
    for (final data in accepted) {
      final offer = TripOfferData(data);
      final other = offer.scheduledAt;
      if (other == null) continue;
      final otherEnd = offer.scheduledWindowEnd;
      final otherStop = otherEnd != null && otherEnd.isAfter(other)
          ? otherEnd
          : other.add(const Duration(hours: 2));
      if (start.isBefore(otherStop) && other.isBefore(stop)) {
        return TripOfferData.clockLabel(other);
      }
    }
    return null;
  }

  Future<void> _accept(ActiveSearchJob job) async {
    final garage = context.read<VehicleProvider?>();
    if (garage != null && garage.awaitingVehicleVerification) {
      // It may have been verified since the list was loaded.
      await garage.loadVehicles();
      if (!mounted) return;
      if (garage.awaitingVehicleVerification) {
        _message('vehicle_pending_no_jobs'.tr());
        return;
      }
    }
    // A delivery is taken with the vehicle the driver is online with;
    // shifting jobs are matched separately.
    final home = context.read<DriverHomeProvider?>();
    var vehicleId = '';
    if (!job.isShifting && home != null) {
      if (!home.isOnline) {
        _message('go_online_to_receive_jobs'.tr());
        return;
      }
      vehicleId = home.onlineVehicleId ?? '';
    }
    if (vehicleId.isEmpty) {
      final vehicles = _vehiclesFor(job);
      if (vehicles.isEmpty) {
        _message('active_search_no_vehicle'.tr());
        return;
      }
      // One usable vehicle: it is the one; else the driver picks.
      final vehicle = vehicles.length == 1
          ? vehicles.single
          : await showModalBottomSheet<Map<String, dynamic>>(
              context: context,
              backgroundColor: colorSurface,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
              ),
              builder: (_) => _VehiclePicker(vehicles: vehicles),
            );
      if (vehicle == null || !mounted) return;
      vehicleId = vehicle['id']?.toString() ?? '';
    }
    // Read before accepting: an Available Now job's time may pass meanwhile.
    final availableNow = !job.isFutureJob;
    final search = context.read<ActiveSearchProvider>();
    // Another accept is still going: this one would not be sent.
    if (search.isBusy) return;
    final trips = context.read<TripProvider?>();
    // On a trip already: this one is the next trip, not the live one.
    final onTrip = DriverAvailability.hasLiveJob(context, listen: false);
    if (job.isFutureJob && trips != null && !trips.canAcceptScheduled) {
      _message(ScheduledJobLimit.message());
      return;
    }
    // A scheduled job: confirm the slot, the earning and any clash first.
    if (job.isFutureJob && !job.isShifting) {
      final confirmed = await _confirmScheduled(job, trips);
      if (!confirmed || !mounted) return;
    }
    final error = await search.accept(job, vehicleId);
    if (!mounted) return;
    if (error != null) {
      unawaited(home?.refreshOnlineLocation() ?? Future.value(false));
      // Refused: the accepted jobs are read again too.
      if (trips != null) unawaited(trips.loadOrders());
      _message(error.tr());
      return;
    }
    _message('active_search_accepted'.tr(), success: true);
    final tripId = search.acceptedTripId;
    // Home and My Orders show the new job straight away.
    if (trips != null) unawaited(trips.loadOrders());
    // Shifting and scheduled jobs stay on the Job Board.
    if (availableNow && !job.isShifting && tripId != null) {
      if (onTrip && trips != null) {
        await trips.reserveNextTrip(tripId, job.tripData(tripId));
        if (mounted) _message('next_trip_reserved_message'.tr(), success: true);
        return;
      }
      await _openPickupDirection(job, tripId);
    }
  }

  /// An Available Now delivery goes straight to Direction to Pick-up.
  Future<void> _openPickupDirection(ActiveSearchJob job, String tripId) async {
    final trips = context.read<TripProvider?>();
    if (trips == null) return;
    setState(() => _openingTrip = true);
    // So the app resumes on this screen if it is closed now.
    await trips.saveResumeStage(tripId, TripResumeStage.pickupDirection);
    // Customer and map points; the job's own details do if this is slow.
    await trips
        .refreshActiveTrip(tripId)
        .timeout(const Duration(seconds: 6), onTimeout: () {});
    if (!mounted) return;
    await Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => PickupDirectionScreen(
          tripId: tripId,
          offerData: job.tripData(tripId),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final search = context.watch<ActiveSearchProvider>();
    final onJob = DriverAvailability.hasLiveJob(context);
    final now = search.jobs.where((job) => !job.isFutureJob).toList();
    final later = search.jobs.where((job) => job.isFutureJob).toList();
    final bids = (context.watch<TripProvider?>()?.myBids ?? const [])
        .where((bid) => bid.isOpen)
        .toList();
    Widget tab(String key, int count, {bool muted = false}) => Tab(
      height: 36,
      child: Opacity(
        opacity: muted ? 0.45 : 1,
        child: AppLocalizedText(
          '${key.tr()} · $count',
          translate: false,
          maxLines: 1,
        ),
      ),
    );
    const tabCount = ActiveJobSearchScreen.showMyBids ? 3 : 2;
    return DefaultTabController(
      length: tabCount,
      // Links to the hidden My Bids tab open Available Now.
      initialIndex: widget.initialTab < tabCount ? widget.initialTab : 0,
      child: Scaffold(
        backgroundColor: colorbackground,
        appBar: const CommonAppBar(
          title: 'active_jobs',
          subtitle: 'active_search_subtitle',
        ),
        body: Column(
          children: [
            // DA-01: Available Now | Scheduled | My Bids (see showMyBids).
            Container(
              margin: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: colorSurface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: themed(0xFFEDECEF)),
              ),
              child: TabBar(
                key: const ValueKey('job-board-tabs'),
                labelColor: Colors.white,
                unselectedLabelColor: colorregulartext,
                indicator: BoxDecoration(
                  gradient: primaryGradient,
                  borderRadius: BorderRadius.circular(7),
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                labelStyle: const TextStyle(
                  fontSize: Fonts.sizeRegular + 1,
                  fontWeight: FontWeight.w700,
                ),
                tabs: [
                  // DA-06: greyed while on a job.
                  tab('job_board_available_now', now.length, muted: onJob),
                  tab('job_board_scheduled', later.length),
                  if (ActiveJobSearchScreen.showMyBids)
                    tab('my_bids', bids.length),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _jobList(search, now, onJob: onJob, instant: true),
                  _jobList(search, later, onJob: onJob, instant: false),
                  if (ActiveJobSearchScreen.showMyBids) _bidList(bids),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _jobList(
    ActiveSearchProvider search,
    List<ActiveSearchJob> jobs, {
    required bool onJob,
    required bool instant,
  }) => RefreshIndicator(
    onRefresh: search.load,
    child: ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
      children: [
        if (search.isSuspended) ...[
          _SuspensionBanner(remaining: search.suspensionRemaining),
          const SizedBox(height: 14),
        ],
        if (onJob && instant) ...[
          const _OnJobBanner(),
          const SizedBox(height: 14),
        ],
        if (!search.loaded)
          const Padding(
            padding: EdgeInsets.only(top: 80),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (search.error != null && search.jobs.isEmpty)
          _EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'active_search_error_title',
            body: search.error!,
            onRetry: search.load,
          )
        else if (jobs.isEmpty)
          _EmptyState(
            icon: instant ? Icons.radar_rounded : Icons.event_busy_rounded,
            title: instant
                ? 'active_search_empty_title'
                : 'job_board_no_scheduled',
            body: 'active_search_empty_body',
          )
        else
          for (final job in jobs) ...[
            _JobCard(
              key: ValueKey('active-job-${job.key}'),
              job: job,
              accepting: search.isAccepting(job),
              // DA-06: instant jobs wait until the current job is done.
              blocked:
                  _openingTrip || search.isBusy || (onJob && !job.isFutureJob),
              onAccept: () => _accept(job),
              onDecline: () => search.decline(job),
            ),
            const SizedBox(height: 12),
          ],
      ],
    ),
  );

  Widget _bidList(List<DriverBid> bids) => RefreshIndicator(
    onRefresh: () async => context.read<TripProvider?>()?.loadOrders(),
    child: ListView(
      key: const ValueKey('job-board-bids'),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
      children: [
        if (bids.isEmpty)
          const _EmptyState(
            icon: Icons.gavel_rounded,
            title: 'job_board_no_bids',
            body: 'job_board_no_bids_body',
          )
        else
          for (final bid in bids) ...[
            BidCard(bid: bid),
            const SizedBox(height: 12),
          ],
      ],
    ),
  );
}

class _JobCard extends StatelessWidget {
  const _JobCard({
    super.key,
    required this.job,
    required this.accepting,
    required this.onAccept,
    required this.onDecline,
    this.blocked = false,
  });

  final ActiveSearchJob job;
  final bool accepting;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  /// On a job: an instant job can be seen but not accepted.
  final bool blocked;

  static String _slotText(ActiveSearchJob job, DateTime at) {
    final end = TripOfferData(job.raw).scheduledWindowEnd;
    final day = DateFormat('d MMM').format(at);
    return end == null || !end.isAfter(at)
        ? DateFormat('d MMM, h:mm a').format(at)
        : '$day, ${TripOfferData.clockLabel(at)} – ${TripOfferData.clockLabel(end)}';
  }

  /// "Today, 10 Dec" over "Slot: 6:00 PM - 8:00 PM".
  String _schedule(DateTime at) {
    final end = TripOfferData(job.raw).scheduledWindowEnd;
    final day = DateFormat('d MMM').format(at);
    final slot = end != null && end.isAfter(at)
        ? '${TripOfferData.clockLabel(at)} - ${TripOfferData.clockLabel(end)}'
        : TripOfferData.clockLabel(at);
    return '${DateUtils.isSameDay(at, DateTime.now()) ? '${'next_job_today'.tr()}, ' : ''}$day\n'
        '${'job_slot'.tr(args: [slot])}';
  }

  @override
  Widget build(BuildContext context) {
    final expired = job.deadline?.isBefore(DateTime.now()) ?? false;
    final at = job.isFutureJob ? job.scheduledAt : null;
    final amount = job.earning ?? job.fare;
    final trip = job.tripDistanceKm;
    // To the pickup, then on to the drop.
    final total = trip == null ? null : trip + (job.distanceKm ?? 0);
    final totalText = total == null
        ? ''
        : 'job_total_km'.tr(args: [TripOfferData.kmLabel(total)]);
    final left = expired
        ? 'active_search_offer_expired'.tr()
        : at != null
        ? _schedule(at)
        : totalText;
    const white = TextStyle(fontSize: 13, color: Colors.white, height: 1.6);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: themed(0xFFF9F9F9),
        borderRadius: BorderRadius.circular(10),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colorDashedBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(gradient: primaryGradient),
            child: Row(
              children: [
                Expanded(
                  child: AppLocalizedText(
                    left,
                    translate: false,
                    style: at != null
                        ? white.copyWith(fontSize: 15)
                        // Larger than Figma's 12 to be readable; the price
                        // beside it stays the larger of the two.
                        : white.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  key: ValueKey('job-earning-${job.key}'),
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // A scheduled card's distance sits over the amount.
                    if ((at != null || expired) && totalText.isNotEmpty)
                      AppLocalizedText(
                        totalText,
                        translate: false,
                        style: white.copyWith(fontSize: 12),
                      ),
                    if (amount != null)
                      AppLocalizedText(
                        _FareLine._rupees(amount),
                        translate: false,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: _Route(
              pickup: job.pickup,
              drop: job.drop,
              pickupKm: job.distanceKm,
              dropKm: trip,
            ),
          ),
          TripExtraStops(
            addresses: TripOfferData(job.raw).stopAddresses,
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
          ),
          // DA-01: Pickup ₹X + Drop ₹Y = Total ₹Z, when the feed splits it.
          if (job.earning == null &&
              job.fare != null &&
              job.pickupFare != null &&
              job.dropFare != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: _FareLine(job: job),
            ),
          if (job.isShifting)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: AppLocalizedText(
                job.kind == ActiveJobKind.officeShifting
                    ? 'active_job_office_shifting'
                    : 'active_job_home_shifting',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: colorsecondary,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 16, 10, 12),
            child: Row(
              children: [
                Expanded(
                  child: KeyedSubtree(
                    key: ValueKey('active-job-decline-${job.key}'),
                    child: TripSecondaryButton(
                      label: 'decline_job'.tr(),
                      onPressed: accepting ? null : onDecline,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: KeyedSubtree(
                    key: ValueKey('active-job-accept-${job.key}'),
                    child: TripPrimaryButton(
                      label: 'accept_job'.tr(),
                      loading: accepting,
                      showArrow: true,
                      height: 46,
                      onPressed: blocked ? null : onAccept,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown while the server suspends rides after a driver cancellation, with
/// the time left (counted down from the server's `remainingSeconds`).
class _SuspensionBanner extends StatelessWidget {
  const _SuspensionBanner({required this.remaining});
  final Duration remaining;

  String get _clock {
    final minutes = remaining.inMinutes.toString().padLeft(2, '0');
    final seconds = (remaining.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('active-search-suspended'),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: themed(0xFFFDECEA),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: themed(0xFFF5B7B1)),
    ),
    child: Row(
      children: [
        Icon(Icons.timer_outlined, color: themed(0xFFC62828)),
        const SizedBox(width: 10),
        Expanded(
          child: AppLocalizedText(
            'job_board_suspended'.tr(args: [_clock]),
            translate: false,
            style: TextStyle(
              fontSize: Fonts.sizeRegular + 0.5,
              fontWeight: FontWeight.w600,
              color: themed(0xFFB71C1C),
            ),
          ),
        ),
      ],
    ),
  );
}

/// DA-06: shown on the Job Board while the driver is on a job.
class _OnJobBanner extends StatelessWidget {
  const _OnJobBanner();

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('active-search-on-job'),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: themed(0xFFFFF3DD),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: themed(0xFFF2C46D)),
    ),
    child: Row(
      children: [
        Icon(Icons.local_shipping_rounded, color: colorStatusAmber),
        const SizedBox(width: 10),
        Expanded(
          child: AppLocalizedText(
            'on_job_board_banner'.tr(),
            style: TextStyle(
              fontSize: Fonts.sizeRegular + 0.5,
              fontWeight: FontWeight.w600,
              color: themed(0xFF7A4A00),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Pickup and drop-off on a small vertical timeline.
class _Route extends StatelessWidget {
  const _Route({
    required this.pickup,
    required this.drop,
    this.pickupKm,
    this.dropKm,
  });
  final String pickup;
  final String drop;

  /// "Pickup (1.2 km)", "Drop-off (3 km)".
  final double? pickupKm;
  final double? dropKm;

  /// One end of the route: a dot on a vertical line, then "Pickup (1.2 km)"
  /// over the address.
  Widget _stop(
    String label,
    String address,
    Color color,
    double? km, {
    required bool first,
  }) {
    final dot = Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    final line = Expanded(
      child: Container(width: 2, color: themed(0xFFEDECEF)),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: first
                ? [const SizedBox(height: 2), dot, line]
                : [line, dot, const SizedBox(height: 4)],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!first) ...[Divider(height: 25, color: themed(0xFFEDECEF))],
                AppLocalizedText(
                  km == null
                      ? label.tr()
                      : '${label.tr()} (${TripOfferData.kmLabel(km)})',
                  translate: false,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: colorRegularSubText,
                  ),
                ),
                const SizedBox(height: 2),
                AppLocalizedText(
                  address.isEmpty ? 'active_search_no_address'.tr() : address,
                  translate: false,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    height: 1.4,
                    color: colorregulartext,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      _stop(
        'active_search_pickup',
        pickup,
        colorsecondary,
        pickupKm,
        first: true,
      ),
      _stop(
        'active_search_drop',
        drop,
        themed(0xFFBA1A1A),
        dropKm,
        first: false,
      ),
    ],
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.body,
    this.onRetry,
  });
  final IconData icon;
  final String title;
  final String body;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 50),
    child: Column(
      children: [
        Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: themed(0xFFEFF3FF),
          ),
          child: Icon(icon, size: 40, color: colorsecondary),
        ),
        const SizedBox(height: 14),
        AppLocalizedText(
          title.tr(),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: Fonts.sizeBold + 1,
            fontWeight: FontWeight.w700,
            color: colorregulartext,
          ),
        ),
        const SizedBox(height: 6),
        AppLocalizedText(
          body.tr(),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: Fonts.sizeRegular + 0.5,
            height: 1.4,
            color: colorRegularSubText,
          ),
        ),
        if (onRetry != null) ...[
          const SizedBox(height: 10),
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: AppLocalizedText('retry'.tr()),
          ),
        ],
      ],
    ),
  );
}

/// Which vehicle to accept with, when there is more than one.
class _VehiclePicker extends StatelessWidget {
  const _VehiclePicker({required this.vehicles});
  final List<Map<String, dynamic>> vehicles;

  @override
  Widget build(BuildContext context) {
    final provider = context.read<VehicleProvider?>();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppLocalizedText(
              'active_search_pick_vehicle'.tr(),
              style: TextStyle(
                fontSize: Fonts.sizeBold + 2,
                fontWeight: FontWeight.w700,
                color: colorregulartext,
              ),
            ),
            const SizedBox(height: 10),
            for (final vehicle in vehicles)
              ListTile(
                key: ValueKey('active-search-vehicle-${vehicle['id']}'),
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: themed(0xFFEFF3FF),
                  child: AppIcon(
                    CommonImages.tabler_truck,
                    color: colorsecondary,
                  ),
                ),
                title: AppLocalizedText(
                  vehicle['registrationNumber']?.toString() ?? '—',
                  translate: false,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
                subtitle: AppLocalizedText(
                  provider?.vehicleClassName(
                        vehicle['vehicleClass']?.toString() ?? '',
                      ) ??
                      '',
                  translate: false,
                ),
                trailing: AppIcon(
                  CommonImages.Arrow_right,
                  color: colorRegularSubText,
                ),
                onTap: () => Navigator.pop(context, vehicle),
              ),
          ],
        ),
      ),
    );
  }
}

/// DA-01: "Pickup ₹X + Drop ₹Y = Total ₹Z" on a Job Board card (the total
/// alone when the feed has no split).

class _FareLine extends StatelessWidget {
  const _FareLine({required this.job});
  final ActiveSearchJob job;

  static String _rupees(num value) => NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: value % 1 == 0 ? 0 : 2,
  ).format(value);

  @override
  Widget build(BuildContext context) {
    final pickup = job.pickupFare;
    final drop = job.dropFare;
    final partStyle = TextStyle(
      fontSize: Fonts.sizeRegular + 1,
      fontWeight: FontWeight.w600,
      color: colorregulartext,
    );
    return Container(
      key: ValueKey('job-fare-${job.key}'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: themed(0xFFF3FAF5),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: AppLocalizedText(
                pickup != null && drop != null
                    ? '${'fare_pickup'.tr()} ${_rupees(pickup)}  +  '
                          '${'fare_drop'.tr()} ${_rupees(drop)}  ='
                    : 'fare_total'.tr(),
                translate: false,
                style: partStyle,
              ),
            ),
          ),
          const SizedBox(width: 8),
          AppLocalizedText(
            _rupees(job.fare!),
            translate: false,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: colorStatusGreen,
            ),
          ),
        ],
      ),
    );
  }
}
