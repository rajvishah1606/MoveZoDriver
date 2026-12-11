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
import '../../trip_module/widgets/trip_extra_stops.dart';
import '../../trip_module/provider/trip_provider.dart';
import '../../trip_module/screens/pickup_direction_screen.dart';
import '../../vehicle/provider/vehicle_provider.dart';
import '../../vehicle/vehicle_expiry.dart';
import '../models/active_search_job.dart';
import '../provider/active_search_provider.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';
import '../../../core/utils/vehicle_type_label.dart';

/// DA-01: the Job Board (from the Home card): nearby deliveries and scheduled
/// shifting requests, refreshed every 15 seconds, each with Accept.
class ActiveJobSearchScreen extends StatelessWidget {
  const ActiveJobSearchScreen({super.key, this.provider, this.initialTab = 0});

  /// The index of the My Bids tab.
  static const myBidsTab = 2;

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
      child: Opacity(
        opacity: muted ? 0.45 : 1,
        child: AppLocalizedText(
          '${key.tr()} ($count)',
          translate: false,
          maxLines: 1,
        ),
      ),
    );
    return DefaultTabController(
      length: 3,
      initialIndex: widget.initialTab,
      child: Scaffold(
        backgroundColor: colorbackground,
        appBar: const CommonAppBar(
          title: 'job_board',
          subtitle: 'active_search_subtitle',
        ),
        body: Column(
          children: [
            // DA-01: Available Now | Scheduled | My Bids.
            TabBar(
              key: const ValueKey('job-board-tabs'),
              labelColor: colorsecondary,
              unselectedLabelColor: colorRegularSubText,
              indicatorColor: colorsecondary,
              labelStyle: const TextStyle(
                fontSize: Fonts.sizeRegular + 1,
                fontWeight: FontWeight.w700,
              ),
              tabs: [
                // DA-06: greyed while on a job.
                tab('job_board_available_now', now.length, muted: onJob),
                tab('job_board_scheduled', later.length),
                tab('my_bids', bids.length),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _jobList(search, now, onJob: onJob, instant: true),
                  _jobList(search, later, onJob: onJob, instant: false),
                  _bidList(bids),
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
              // No offer countdown on either tab; only an ended offer is
              // marked.
              showOfferTime: false,
              onAccept: () => _accept(job),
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
    this.blocked = false,
    this.showOfferTime = true,
  });

  final ActiveSearchJob job;
  final bool accepting;
  final VoidCallback onAccept;

  /// On a job: an instant job can be seen but not accepted.
  final bool blocked;

  /// Whether the footer says when the offer ends. An ended offer is always
  /// marked as expired.
  final bool showOfferTime;

  /// Label key, icon and accent colour for each kind of job.
  (String, IconData, Color) get _style => switch (job.kind) {
    ActiveJobKind.delivery => (
      'active_job_delivery',
      Icons.local_shipping_rounded,
      themed(0xFF1648FF),
    ),
    ActiveJobKind.scheduledDelivery => (
      'active_job_scheduled_delivery',
      Icons.event_available_rounded,
      themed(0xFF7C3AED),
    ),
    ActiveJobKind.officeShifting => (
      'active_job_office_shifting',
      Icons.business_rounded,
      themed(0xFF0F766E),
    ),
    ActiveJobKind.homeShifting => (
      'active_job_home_shifting',
      Icons.home_rounded,
      themed(0xFFE8710A),
    ),
  };

  /// The vehicle type's name; without the vehicle types, its code made
  /// readable ("pickup_8ft" -> "Pickup 8ft").
  /// The vehicle type ("Two Wheeler", "Truck"…), from the class code or,
  /// when the code says nothing, its catalogue name.
  static String _vehicleName(VehicleProvider? vehicles, String code) {
    if (code.isEmpty) return '';
    if (vehicleTypeKey(code) != null) return vehicleTypeLabel(code);
    final name = vehicles?.vehicleClassName(code) ?? code;
    return vehicleTypeLabel(name);
  }

  static String _slotText(ActiveSearchJob job, DateTime at) {
    final end = TripOfferData(job.raw).scheduledWindowEnd;
    final day = DateFormat('d MMM').format(at);
    return end == null || !end.isAfter(at)
        ? DateFormat('d MMM, h:mm a').format(at)
        : '$day, ${TripOfferData.clockLabel(at)} – ${TripOfferData.clockLabel(end)}';
  }

  /// "Offer ends in 4:32", or the date when further than an hour away. Null
  /// when there is nothing to say about the offer.
  String? _deadlineLabel() {
    final deadline = job.deadline;
    if (deadline == null) return null;
    final left = deadline.difference(DateTime.now());
    if (left.isNegative) return 'active_search_offer_expired'.tr();
    if (!showOfferTime) return null;
    if (left.inHours >= 1) {
      return 'active_search_offer_until'.tr(
        args: [DateFormat('d MMM, h:mm a').format(deadline)],
      );
    }
    final seconds = (left.inSeconds % 60).toString().padLeft(2, '0');
    return 'active_search_offer_ends'.tr(args: ['${left.inMinutes}:$seconds']);
  }

  @override
  Widget build(BuildContext context) {
    final (label, icon, accent) = _style;
    final vehicles = context.watch<VehicleProvider?>();
    final vehicleName = _vehicleName(vehicles, job.vehicleClass);
    final deadline = _deadlineLabel();
    final urgent =
        deadline != null &&
        job.deadline!.difference(DateTime.now()).inMinutes < 5;
    return Container(
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: themed(0xFFE7EAF0)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D14251F),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, color: accent, size: 22),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // DA-01: the job type chip.
                      Container(
                        key: ValueKey('job-type-${job.key}'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: AppLocalizedText(
                          label.tr().toUpperCase(),
                          style: TextStyle(
                            fontSize: Fonts.sizeRegular - 0.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: accent,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      AppLocalizedText(
                        job.reference.isEmpty
                            ? 'active_search_request'.tr()
                            : 'active_search_request_ref'.tr(
                                args: [job.reference],
                              ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: Fonts.sizeBold + 1,
                          fontWeight: FontWeight.w700,
                          color: colorregulartext,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (job.distanceKm case final km?)
                      _Badge(
                        icon: Icons.near_me_rounded,
                        text: 'active_search_km_away'.tr(
                          args: [
                            km < 10
                                ? km.toStringAsFixed(1)
                                : km.round().toString(),
                          ],
                        ),
                        color: themed(0xFF1AA66A),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
            child: _Route(
              pickup: job.pickup,
              drop: job.drop,
              pickupArea: job.pickupArea,
              dropArea: job.dropArea,
            ),
          ),
          TripExtraStops(
            addresses: TripOfferData(job.raw).stopAddresses,
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
          ),
          // DA-01: Pickup ₹X + Drop ₹Y = Total ₹Z.
          if (job.earning != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: _EarningLine(job: job),
            )
          else if (job.fare != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: _FareLine(job: job),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (job.tripDistanceKm case final km?)
                  _Badge(
                    icon: Icons.route_rounded,
                    text: 'job_board_trip_km'.tr(
                      args: [
                        km < 10 ? km.toStringAsFixed(1) : km.round().toString(),
                      ],
                    ),
                    color: colorregulartext,
                  ),
                if (job.scheduledAt case final at?)
                  _Badge(
                    icon: Icons.calendar_month_rounded,
                    // "9 Dec, 6:00 PM – 8:00 PM" when the booking has a slot.
                    text: _slotText(job, at),
                    color: themed(0xFF7C3AED),
                  ),
                if (vehicleName.isNotEmpty)
                  _Badge(
                    icon: Icons.local_shipping_outlined,
                    text: vehicleName,
                    color: themed(0xFF1648FF),
                  ),
                if (job.status.isNotEmpty)
                  _Badge(
                    icon: Icons.info_outline_rounded,
                    text: _vehicleName(null, job.status),
                    color: colorRegularSubText,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: themed(0xFFEFF1F5)),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            child: Row(
              children: [
                Icon(
                  deadline == null
                      ? Icons.check_circle_outline_rounded
                      : Icons.timer_outlined,
                  size: 17,
                  color: urgent
                      ? Colors.red.shade700
                      : deadline == null
                      ? themed(0xFF1AA66A)
                      : themed(0xFF9A7B2F),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: AppLocalizedText(
                    deadline ?? 'active_search_available'.tr(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular + 0.5,
                      fontWeight: FontWeight.w600,
                      color: urgent ? Colors.red.shade700 : colorRegularSubText,
                    ),
                  ),
                ),
                FilledButton.icon(
                  key: ValueKey('active-job-accept-${job.key}'),
                  onPressed: accepting || blocked ? null : onAccept,
                  style: FilledButton.styleFrom(
                    backgroundColor: colorsecondary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                  icon: accepting
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_rounded, size: 18),
                  label: AppLocalizedText('active_search_accept'.tr()),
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
    this.pickupArea = '',
    this.dropArea = '',
  });
  final String pickup;
  final String drop;

  /// DA-01: the area, shown bold above the full address.
  final String pickupArea;
  final String dropArea;

  /// One end of the route: a dot on a vertical line, then the place and
  /// address.
  Widget _stop(
    String label,
    String address,
    Color color,
    String area, {
    required bool first,
  }) {
    final name = area.isNotEmpty && area != address ? area : address;
    final dot = Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    final line = Expanded(
      child: Container(width: 1.5, color: themed(0xFFE3E3E3)),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The pickup dot sits at the top, the drop dot at the bottom.
          Column(
            children: first
                ? [const SizedBox(height: 5), dot, line]
                : [line, dot, const SizedBox(height: 5)],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: first ? 12 : 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (name.isNotEmpty && name != address)
                    AppLocalizedText(
                      name,
                      translate: false,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: Fonts.sizeBold + 1,
                        fontWeight: FontWeight.w700,
                        color: colorregulartext,
                      ),
                    ),
                  AppLocalizedText(
                    address.isEmpty ? 'active_search_no_address'.tr() : address,
                    translate: false,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular + 1,
                      height: 1.3,
                      color: name == address
                          ? colorregulartext
                          : colorRegularSubText,
                    ),
                  ),
                ],
              ),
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
        colorStatusGreen,
        pickupArea,
        first: true,
      ),
      _stop(
        'active_search_drop',
        drop,
        themed(0xFFE11D48),
        dropArea,
        first: false,
      ),
    ],
  );
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.text, required this.color});
  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 4),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        AppLocalizedText(
          text,
          translate: false,
          style: TextStyle(
            fontSize: Fonts.sizeRegular - 0.5,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    ),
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

/// "You will earn ₹X": the partner's share, not the customer's total.
class _EarningLine extends StatelessWidget {
  const _EarningLine({required this.job});
  final ActiveSearchJob job;

  @override
  Widget build(BuildContext context) => Container(
    key: ValueKey('job-earning-${job.key}'),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(
      color: themed(0xFFF3FAF5),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      children: [
        Expanded(
          child: AppLocalizedText(
            'next_job_you_earn'.tr(),
            style: TextStyle(
              fontSize: Fonts.sizeRegular + 1,
              fontWeight: FontWeight.w600,
              color: colorregulartext,
            ),
          ),
        ),
        AppLocalizedText(
          _FareLine._rupees(job.earning!),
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
