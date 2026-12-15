import '../../active_search/screens/active_job_search_screen.dart';
import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/name_utils.dart';
import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_images.dart';
import '../../../core/routes/app_navigator.dart';
import '../../../core/routes/app_pages.dart';
import '../../trip_module/data/bid_repository.dart';
import '../widgets/load_offer_popup.dart';
import '../widgets/request_closed_overlay.dart';
import '../widgets/next_scheduled_job_card.dart';
import '../widgets/next_trip_card.dart';
import '../../trip_module/screens/new_request_screen.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../../core/services/background_location_service.dart';
import '../../../core/services/shared_preferences.dart';
import '../../../core/widgets/movezo_confirm_sheet.dart';
import '../../profile/provider/profile_provider.dart';
import '../../trip_module/models/trip_offer_data.dart';
import '../../trip_module/provider/trip_provider.dart';
import '../../trip_module/screens/pickup_direction_screen.dart';
import '../provider/daily_performance_provider.dart';
import '../provider/driver_home_provider.dart';
import '../provider/driver_socket_provider.dart';
import '../driver_availability.dart';
import '../widgets/online_vehicle_sheet.dart';
import '../../shifting/widgets/shifting_jobs_section.dart';
import '../../orders/models/order_tabs.dart';
import '../../orders/screens/order_navigation.dart';
import '../../wallet/provider/wallet_provider.dart';
import '../../vehicle/provider/vehicle_provider.dart';
import '../../vehicle/vehicle_image.dart';
import '../../wallet/screens/my_wallet_screen.dart';
import '../../wallet/screens/outstanding_dues_screen.dart';
// import '../../wallet/screens/withdraw_money_screen.dart';
import '../../wallet/widgets/wallet_components.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';

class DriverHomeScreen extends StatefulWidget {
  const DriverHomeScreen({
    super.key,
    this.isActive = true,
    this.onSeeAllOrders,
  });

  final bool isActive;
  final VoidCallback? onSeeAllOrders;

  @override
  State<DriverHomeScreen> createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends State<DriverHomeScreen>
    with WidgetsBindingObserver {
  DriverSocketProvider? _socketProvider;

  /// True while this screen has the driver live (socket open). Location
  /// itself is tracked by [DriverHomeProvider] for as long as the driver is
  /// online, including in the background.
  bool _isLive = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<DriverSocketProvider>();
      _socketProvider = provider;
      provider.acceptedTick.addListener(_onAccepted);
      provider.nextActivated.addListener(_onNextActivated);
      _home = context.read<DriverHomeProvider>()..addListener(_onHomeChanged);
      _loadDriverProfile();
      unawaited(_resumeLiveTrip());
      context.read<DailyPerformanceProvider>().load();
      _statsTimer = Timer.periodic(statsEvery, (_) => _refreshStats());
      // Vehicles and their types decide truck-only cards (Capacity Share).
      final vehicles = context.read<VehicleProvider?>();
      if (vehicles != null && vehicles.vehicles.isEmpty) {
        vehicles.loadVehicles();
      }
      if (vehicles != null && vehicles.vehicleClasses.isEmpty) {
        vehicles.loadVehicleClasses();
      }
    });
  }

  /// The current trip finished and the server started the queued one: its
  /// details are read again, then the driver is taken to it.
  Future<void> _onNextActivated() async {
    final id = _socketProvider?.nextActivated.value;
    if (id == null || !mounted) return;
    _socketProvider?.nextActivated.value = null;
    final trips = context.read<TripProvider>();
    // Already opened from the payment or earnings screen.
    if (trips.hasStarted(id)) return;
    // Delivered, but its payment or earnings screen is still open: never
    // cover that one. Leaving it starts the next trip.
    if (ModalRoute.of(context)?.isCurrent == false &&
        (trips.finishingTrip ||
            await AppPreferences.getPendingPayment() != null)) {
      await trips.holdActivatedTrip(id);
      return;
    }
    if (!mounted) return;
    final data = await trips.activateQueuedTrip(id);
    if (data == null || !mounted) return;
    final tripId = (data['tripId'] ?? data['id'])?.toString() ?? id;
    if (tripId.isEmpty) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => PickupDirectionScreen(tripId: tripId, offerData: data),
      ),
    );
  }

  /// An accepted load or bid: Upcoming and Home's next-job card refresh.
  void _onAccepted() {
    if (mounted) unawaited(context.read<TripProvider>().loadOrders());
  }

  /// How often Today's Earnings and the wallet balance are read again while
  /// Home is on screen.
  static const statsEvery = Duration(seconds: 30);
  Timer? _statsTimer;

  /// Home was covered by another screen at the last build.
  bool _wasCovered = false;

  void _refreshStats() {
    if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;
    if (_resumePending) unawaited(_resumeLiveTrip());
    context.read<DailyPerformanceProvider>().load();
    final wallet = context.read<WalletProvider?>();
    if (wallet != null) unawaited(wallet.loadSummary());
    // An admin may have verified the vehicle meanwhile.
    final vehicles = context.read<VehicleProvider?>();
    if (vehicles?.awaitingVehicleVerification ?? false) {
      unawaited(vehicles!.loadVehicles());
    }
  }

  /// The live trip is reopened at most once per app start.
  bool _resumedTrip = false;

  /// The jobs could not be read yet, or another screen was in the way: look
  /// again at the next refresh.
  bool _resumePending = false;
  bool _resuming = false;

  /// A driver who closed the app mid-trip (or installed it again and signed
  /// in) goes straight back into it: an accepted trip has to be finished
  /// before the rest of the app is used.
  Future<void> _resumeLiveTrip() async {
    if (_resuming || _resumedTrip) return;
    _resuming = true;
    try {
      await _openLiveTrip();
    } finally {
      _resuming = false;
    }
  }

  Future<void> _openLiveTrip() async {
    // First, a delivered trip still waiting for "Received" on Payment.
    final payment = await pendingPaymentScreen();
    if (!mounted || _resumedTrip) return;
    if (payment != null && ModalRoute.of(context)?.isCurrent != false) {
      _resumedTrip = true;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => payment),
      );
      return;
    }
    final trips = context.read<TripProvider>();
    await trips.loadOrders();
    if (!mounted) return;
    final live = OrderGroups.from(
      trips,
    ).active.where((order) => order.tripId.isNotEmpty).firstOrNull;
    // The job ended while the app was closed: go offline as asked.
    final home = context.read<DriverHomeProvider>();
    await home.loadStopAfterJob();
    if (!mounted) return;
    if (live == null &&
        !trips.isLoadingOrders &&
        trips.ordersErrorMessage == null) {
      await _finishStopAfterJob();
      if (!mounted) return;
    }
    if (_resumedTrip) return;
    final covered = ModalRoute.of(context)?.isCurrent == false;
    _resumePending = live == null ? trips.ordersErrorMessage != null : covered;
    // Not when another screen (e.g. the trip itself) is already on top.
    if (live == null || covered) return;
    _resumedTrip = true;
    await resumeOrderTrip(context, live);
  }

  ProfileProvider? _profile;
  DriverHomeProvider? _home;

  /// Taken offline from elsewhere (e.g. the server said KYC isn't
  /// verified): stop sending location and close the socket.
  void _onHomeChanged() {
    final home = _home;
    if (home == null || !mounted) return;
    if ((!home.canGoOnline || home.isSuspended || !home.isOnline) && _isLive) {
      _stopLocationHeartbeat();
      _socketProvider?.disconnect();
    }
  }

  /// Re-checks the online requirements whenever the profile changes, e.g.
  /// after KYC, a vehicle or bank details were completed from Profile.
  void _syncEligibility() {
    final profile = _profile;
    if (profile == null || !mounted) return;
    final home = context.read<DriverHomeProvider>();
    final wasAllowed = home.canGoOnline;
    // KYC counts only when the server marks it verified (isKycverified).
    home.setVerificationState(
      profile.user,
      vehicleAdded: (profile.vehicleCount ?? 0) > 0,
      bankAdded: (profile.paymentMethodCount ?? 0) > 0,
      // The KYC status endpoint says "approved" before the profile flag.
      kycApproved: profile.isKycVerified,
    );
    if (wasAllowed && !home.canGoOnline) {
      _stopLocationHeartbeat();
      _socketProvider?.disconnect();
    }
  }

  /// Online tapped while locked: reload the profile first (a step may have
  /// been finished since), then go online or say what is missing.
  Future<void> _onLockedOnlineTap() async {
    final home = context.read<DriverHomeProvider>();
    // What the phone already knows first: no waiting for a full reload.
    _syncEligibility();
    if (!home.canGoOnline) {
      await context.read<ProfileProvider>().load();
      if (!mounted) return;
      _syncEligibility();
    }
    if (home.canGoOnline) {
      await _updateOnline(true);
      return;
    }
    _showMessage(
      'online_missing_steps'.tr(
        args: [home.missingSetup.map((key) => key.tr()).join(', ')],
      ),
    );
  }

  Future<void> _loadDriverProfile() async {
    final profile = context.read<ProfileProvider>();
    if (_profile == null) {
      _profile = profile;
      profile.addListener(_syncEligibility);
    }
    await profile.load();
    if (!mounted) return;
    final home = context.read<DriverHomeProvider>();
    _syncEligibility();
    final storedOnline = await AppPreferences.getDriverOnline();
    if (!mounted) return;
    await home.loadOnlineVehicle();
    if (!mounted) return;
    home.setInitialOnline(storedOnline ?? profile.user['isOnline']);
    if (home.canGoOnline && home.isOnline) {
      await home.refreshOnlineLocation();
      if (!mounted) return;
      // Still online: keep tracking even if that first update failed (the
      // heartbeat retries it).
      if (home.isOnline) home.startTracking();
      await _socketProvider?.connect();
      _startLocationHeartbeat();
    } else {
      _stopLocationHeartbeat();
      _socketProvider?.disconnect();
    }
    if (profile.errorMessage != null) {
      _showMessage(profile.errorMessage!);
    }
    _recheckIncompleteSetup(profile);
  }

  /// Arriving here straight after finishing KYC, the server may not show the
  /// new status yet: look again shortly (twice) instead of keeping the
  /// "Complete your KYC" banner and the locked Online switch until a restart.
  void _recheckIncompleteSetup(ProfileProvider profile, {int attempt = 0}) {
    final incomplete =
        profile.kycLoaded &&
        (!profile.isKycComplete || !(_home?.canGoOnline ?? true));
    if (!incomplete || attempt >= 2) return;
    Future.delayed(const Duration(seconds: 5), () async {
      if (!mounted) return;
      await profile.load();
      if (!mounted) return;
      _syncEligibility();
      _recheckIncompleteSetup(profile, attempt: attempt + 1);
    });
  }

  /// Opens KYC to finish it, then reloads the profile for the new status.
  Future<void> _completeKyc() async {
    await AppNavigator.push(
      context,
      Routes.kycOnboarding,
      arguments: const {'isUpdate': true},
    );
    if (!mounted) return;
    await context.read<ProfileProvider>().load();
  }

  /// The online switch. Going offline within an hour of a scheduled pickup
  /// asks first.
  Future<void> _switchOnline(bool value) async {
    if (!value) {
      final now = DateTime.now();
      final soon = context.read<TripProvider>().upcomingOrders.any((order) {
        final at = TripOfferData(order).scheduledAt;
        return at != null &&
            at.isAfter(now) &&
            at.difference(now) <= const Duration(hours: 1);
      });
      if (soon) {
        final leave = await showMovezoConfirmSheet(
          context,
          title: 'offline_scheduled_title',
          message: 'offline_scheduled_body',
          confirmLabel: 'offline_scheduled_confirm',
          cancelLabel: 'stop_after_job_stay',
        );
        if (!leave || !mounted) return;
      }
    }
    await _updateOnline(value);
  }

  /// Whether the last build showed a job in progress.
  bool _wasOnJob = false;

  /// P-4: during a job, the switch only stops (or resumes) new requests.
  Future<void> _toggleStopAfterJob() async {
    final home = context.read<DriverHomeProvider>();
    if (home.stopAfterJob) {
      await home.setStopAfterJob(false);
      if (mounted) _showMessage('stop_after_job_resumed'.tr());
      return;
    }
    final stop = await showMovezoConfirmSheet(
      context,
      title: 'stop_after_job_title',
      message: 'stop_after_job_body',
      confirmLabel: 'stop_after_job_confirm',
      cancelLabel: 'stop_after_job_stay',
    );
    if (stop) await home.setStopAfterJob(true);
  }

  /// The last drop is done: go offline, if the driver asked to.
  Future<void> _finishStopAfterJob() async {
    final home = context.read<DriverHomeProvider>();
    if (!home.stopAfterJob) return;
    if (home.isOnline) {
      await _updateOnline(false);
    } else {
      await home.setStopAfterJob(false);
    }
  }

  /// True, after saying so, when unpaid dues froze the account: the driver
  /// must pay them before going online.
  Future<bool> _blockedByFrozenAccount() async {
    final wallet = context.read<WalletProvider?>();
    if (wallet == null) return false;
    await wallet.loadSummary();
    if (!mounted || !(wallet.summary?.isFrozen ?? false)) return false;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: AppLocalizedText('account_frozen_pay_first'.tr()),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'wallet_pay_now'.tr(),
            onPressed: () => AppNavigator.pushRoute(
              context,
              MaterialPageRoute(builder: (_) => const OutstandingDuesScreen()),
            ),
          ),
        ),
      );
    return true;
  }

  /// The server refused the vehicle (unverified, inactive or not theirs).
  static bool _needsAnotherVehicle(String? message) =>
      message?.toLowerCase().contains('rc-verified vehicle') ?? false;

  Future<void> _updateOnline(bool value, {bool pickAgain = false}) async {
    if (value && await _blockedByFrozenAccount()) return;
    if (!mounted) return;
    final home = context.read<DriverHomeProvider>();
    String? vehicleId;
    if (value && home.canGoOnline && !home.isSuspended) {
      final choice = await _chooseVehicle(home, always: pickAgain);
      if (!mounted || choice.cancelled) return;
      vehicleId = choice.id;
    }
    final success = await home.updateOnline(value, vehicleId: vehicleId);
    if (!mounted) return;
    if (success) {
      if (home.canGoOnline && home.isOnline) {
        await _socketProvider?.connect();
        _startLocationHeartbeat();
        unawaited(_askForAlwaysLocation());
        unawaited(_askForBackgroundActivity());
      } else {
        _stopLocationHeartbeat();
        _socketProvider?.disconnect();
      }
    } else if (home.isSuspended) {
      _showSuspended(home);
    } else if (home.errorMessage != null) {
      _showMessage(home.errorMessage!);
      // Ask once more, from a fresh vehicle list.
      if (value && !pickAgain && _needsAnotherVehicle(home.errorMessage)) {
        await _updateOnline(true, pickAgain: true);
      }
    }
  }

  /// iPhone: with "While Using" access the location stops when the app is
  /// closed; asks the driver to choose "Always" in Settings.
  Future<void> _askForAlwaysLocation() async {
    if (!await BackgroundLocationService.shouldAskForAlways() || !mounted) {
      return;
    }
    final open = await showMovezoConfirmSheet(
      context,
      title: 'location_always_title',
      message: 'location_always_body',
      confirmLabel: 'location_always_open_settings',
      cancelLabel: 'location_always_later',
    );
    if (open) await BackgroundLocationService.openSettings();
  }

  /// OnePlus/OPPO/Realme: asks the driver to allow background activity, or
  /// the phone freezes the app while the screen is off.
  Future<void> _askForBackgroundActivity() async {
    if (!await BackgroundLocationService.shouldAskBackgroundActivity() ||
        !mounted) {
      return;
    }
    final open = await showMovezoConfirmSheet(
      context,
      title: 'background_activity_title',
      message: 'background_activity_body',
      confirmLabel: 'location_always_open_settings',
      cancelLabel: 'location_always_later',
    );
    if (open) await BackgroundLocationService.openBackgroundActivitySettings();
  }

  /// Changes the vehicle while online.
  Future<void> _changeVehicle() async {
    final home = context.read<DriverHomeProvider>();
    final choice = await _chooseVehicle(home);
    final id = choice.id;
    if (!mounted || id == null || id == home.onlineVehicleId) return;
    final success = await home.switchVehicle(id);
    if (!mounted) return;
    if (success) {
      // A request for the old vehicle can no longer be accepted.
      _socketProvider?.clearOffer();
    } else if (home.errorMessage != null) {
      _showMessage(home.errorMessage!);
    }
  }

  /// The vehicle the driver is online with; null while it isn't known.
  Map<String, dynamic>? _onlineVehicle(String? id) {
    final vehicles = context.watch<VehicleProvider?>()?.vehicles ?? const [];
    return vehicles.where((item) => item['id']?.toString() == id).firstOrNull ??
        (vehicles.length == 1 ? vehicles.single : null);
  }

  /// The picture of that vehicle (bike, scooter…), when its type is known.
  String? _onlineVehicleImage(String? id) {
    final vehicle = _onlineVehicle(id);
    if (vehicle == null) return null;
    final code = vehicle['vehicleClass']?.toString() ?? '';
    final name = context.watch<VehicleProvider?>()?.vehicleClassName(code);
    return vehicleImageFor(
      '$name $code',
      subType: vehicle['vehicleSubType']?.toString() ?? '',
    );
  }

  /// "GJ01AB1234 · Two Wheeler" for that vehicle.
  String? _onlineVehicleLabel(String? id) {
    final garage = context.watch<VehicleProvider?>();
    final vehicle = _onlineVehicle(id);
    if (garage == null || vehicle == null) return null;
    final parts = [
      vehicle['registrationNumber']?.toString() ?? '',
      garage.vehicleClassName(vehicle['vehicleClass']?.toString() ?? ''),
    ].where((part) => part.isNotEmpty);
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// With several vehicles the driver picks one; dismissing stays offline.
  Future<({String? id, bool cancelled})> _chooseVehicle(
    DriverHomeProvider home, {
    bool always = false,
  }) async {
    final garage = context.read<VehicleProvider?>();
    if (garage == null) return (id: null, cancelled: false);
    await Future.wait([garage.loadVehicles(), garage.loadVehicleClasses()]);
    await home.loadOnlineVehicle();
    if (!mounted) return (id: null, cancelled: true);
    final vehicles = garage.vehicles;
    // One vehicle (or none known): nothing to ask.
    if (vehicles.length < 2 && !(always && vehicles.isNotEmpty)) {
      final only = vehicles.firstOrNull?['id']?.toString();
      return (id: only, cancelled: false);
    }
    final id = await showOnlineVehicleSheet(
      context,
      garage: garage,
      selectedId: home.onlineVehicleId,
    );
    return (id: id, cancelled: id == null);
  }

  void _showSuspended(DriverHomeProvider home) => _showMessage(
    'account_suspended_body'.tr(args: ['${home.suspensionMinutesLeft}']),
  );

  /// Back from the background: send a fresh location right away (so the
  /// server finds this driver for nearby requests) and reopen the socket,
  /// which the OS may have dropped. Requests that came in meanwhile arrive
  /// as push notifications.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    _refreshStats();
    // Back in the app after finishing KYC elsewhere: refresh the status.
    final profile = _profile;
    if (profile != null && profile.kycLoaded && !profile.isKycComplete) {
      unawaited(profile.load());
    }
    final home = _home;
    if (home == null || !home.isOnline || !home.canGoOnline) return;
    unawaited(home.refreshOnlineLocation());
    final socket = _socketProvider;
    if (socket != null && !socket.isConnected) unawaited(socket.connect());
  }

  @override
  void dispose() {
    _statsTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _profile?.removeListener(_syncEligibility);
    _home?.removeListener(_onHomeChanged);
    _socketProvider?.acceptedTick.removeListener(_onAccepted);
    _socketProvider?.nextActivated.removeListener(_onNextActivated);
    // Leaving this screen must not stop location: the driver is still
    // online, so DriverHomeProvider keeps tracking.
    _isLive = false;
    super.dispose();
  }

  /// The provider started tracking when the driver went online; this only
  /// records that the screen's live session (socket) is open.
  void _startLocationHeartbeat() => _isLive = true;

  void _stopLocationHeartbeat() {
    _isLive = false;
    _home?.stopTracking();
  }

  void _showMessage(String message) {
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
  Widget build(BuildContext context) {
    // Back from a trip (or any screen): the numbers may have changed.
    final covered = ModalRoute.of(context)?.isCurrent == false;
    if (_wasCovered && !covered) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _refreshStats();
        // Back from the earnings screen: the queued order starts now.
        if (mounted && context.read<TripProvider>().finishingTrip) {
          unawaited(openNextTrip(context));
        }
      });
    }
    _wasCovered = covered;
    final home = context.watch<DriverHomeProvider>();
    final profile = context.watch<ProfileProvider>();
    final availability = DriverAvailability.of(
      context,
      online: home.canGoOnline && home.isOnline,
    );
    // Judged only on loaded jobs: a reload or a failed one can hide the job
    // for a moment.
    final trips = context.read<TripProvider>();
    if (!trips.isLoadingOrders && trips.ordersErrorMessage == null) {
      if (_wasOnJob &&
          availability != DriverAvailability.onJob &&
          home.stopAfterJob) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _finishStopAfterJob();
        });
      }
      _wasOnJob = availability == DriverAvailability.onJob;
    }
    return Scaffold(
      backgroundColor: themed(0xFFF8F8F8),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(25, 14, 25, 28),
          children: [
            HomeHeader(
              name: profile.firstName,
              imageUrl: profile.profileImageUrl,
              imageHeaders: profile.imageHeaders,
            ),
            const SizedBox(height: 16),
            if (profile.kycLoaded && !profile.isKycComplete) ...[
              _KycAlertCard(
                pending: profile.pendingKycDocuments,
                onPressed: _completeKyc,
              ),
              const SizedBox(height: 16),
            ],
            if (home.isSuspended) ...[
              _SuspendedCard(minutesLeft: home.suspensionMinutesLeft),
              const SizedBox(height: 16),
            ],
            _OnlineCard(
              availability: availability,
              stopping:
                  availability == DriverAvailability.onJob && home.stopAfterJob,
              enabled: home.canGoOnline,
              isLoading: home.isUpdatingLocation,
              vehicle: availability == DriverAvailability.offline
                  ? null
                  : _onlineVehicleLabel(home.onlineVehicleId),
              vehicleImage: _onlineVehicleImage(home.onlineVehicleId),
              // Not during a job: that one is tied to its vehicle.
              onChangeVehicle:
                  availability == DriverAvailability.online &&
                      (context.watch<VehicleProvider?>()?.vehicles.length ??
                              0) >
                          1
                  ? _changeVehicle
                  : null,
              // DA-06: on a job the toggle stays on until the job is done.
              onChanged: !home.canGoOnline
                  ? null
                  : availability == DriverAvailability.onJob
                  ? (_) => _toggleStopAfterJob()
                  // Suspended after cancelling a trip: stays offline.
                  : home.isSuspended
                  ? (_) => _showSuspended(home)
                  : _switchOnline,
              onDisabledTap: home.canGoOnline ? null : _onLockedOnlineTap,
            ),
            const SizedBox(height: 18),
            // DA-20: the next scheduled job sits right under the switch.
            const NextScheduledJobCard(),
            const NextTripCard(),
            const _EarningsCard(),
            const SizedBox(height: 18),
            // DA-14: only Eicher 14ft / Truck 17–19ft partners see Capacity
            // Share; for every other vehicle it is absent, not locked.
            if (context.watch<VehicleProvider?>()?.hasLargeTruck ?? false) ...[
              const _CapacityCard(),
              const SizedBox(height: 18),
            ],
            _ActiveJobCard(
              paused: availability == DriverAvailability.onJob,
              offline: availability == DriverAvailability.offline,
            ),
            const SizedBox(height: 18),
            const _WalletCard(),
            const ShiftingJobsSection(),
            const SizedBox(height: 20),
            const _ReferCard(),
          ],
        ),
      ),
    );
  }
}

/// The new-request popup over whatever screen is open. [onRoute] receives
/// the popup's route so the caller can close it (e.g. another driver took
/// the job); [onAcceptanceChanged] is true while Accept is in progress.
Future<void> showDriverRequestPopup(
  BuildContext context,
  Map<String, dynamic> offerData, {
  VoidCallback? onNavigatingToTrip,
  ValueChanged<Route<void>>? onRoute,
  ValueChanged<bool>? onAcceptanceChanged,
  BidRepository bidRepository = const ApiBidRepository(),
  ValueNotifier<BannerAnswer?>? answer,
  ValueNotifier<RequestClosedKind?>? closedBy,
}) async {
  final offer = TripOfferData(offerData);
  final navigator = Navigator.of(context, rootNavigator: true);
  // Asked now, before accepting: a request accepted while a trip is in
  // progress is the next trip and never takes over the screen.
  final onTrip = DriverAvailability.hasLiveJob(context, listen: false);
  // DA-19: a scheduled job has its own flow, on a full screen with the
  // pickup slot. Instant jobs and bids keep the popup.
  if (offer.isScheduled && !offer.isBidRequest) {
    final screen = MaterialPageRoute<void>(
      builder: (_) => NewRequestScreen(
        offerData: offerData,
        answer: answer,
        onAcceptanceChanged: onAcceptanceChanged,
        onNavigatingToTrip: onNavigatingToTrip,
        bidRepository: bidRepository,
      ),
    );
    onRoute?.call(screen);
    await navigator.push(screen);
    return;
  }
  // A card at the top, over the current screen.
  final route = DialogRoute<OfferAction>(
    context: navigator.context,
    barrierDismissible: false,
    barrierColor: Colors.black38,
    useSafeArea: false,
    builder: (_) => LoadOfferPopup(
      offer: offer,
      answer: answer,
      closedBy: closedBy,
      onAccept: () async {
        onAcceptanceChanged?.call(true);
        final tripProvider = context.read<TripProvider>();
        final success = await tripProvider.acceptLoad(
          loadId: offer.loadId,
          vehicleId: offer.vehicleIdFor(
            context.read<DriverHomeProvider>().onlineVehicleId,
          ),
          scheduled: offer.isScheduled,
        );
        if (success && context.mounted) {
          context.read<DriverSocketProvider>().clearOffer();
        } else if (context.mounted) {
          // The selection may have changed on the server: read it again.
          unawaited(context.read<DriverHomeProvider>().refreshOnlineLocation());
        }
        if (!success) onAcceptanceChanged?.call(false);
        return success;
      },
      onBid: (amount) => bidRepository.sendBid(
        TripBid(loadId: offer.loadId, amount: amount, loaderCount: 0),
      ),
      onDecline: () => context.read<DriverSocketProvider>().reject(),
    ),
  );
  onRoute?.call(route);
  final action = await navigator.push(route);
  if (!context.mounted || action == null || action == OfferAction.declined) {
    return;
  }
  if (action == OfferAction.bidSent) {
    // The driver stays where they are; the bid shows in My Bids.
    context.read<DriverSocketProvider>().clearOffer();
    final trips = context.read<TripProvider?>();
    if (trips != null) unawaited(trips.reloadBids());
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: AppLocalizedText('bid_sent_message'.tr()),
      ),
    );
    return;
  }
  final tripId = context.read<TripProvider>().tripId;
  if (!context.mounted || tripId == null || tripId.isEmpty) return;
  if (context.read<TripProvider>().acceptedScheduled ?? offer.isScheduled) {
    // DA-20: no trip screen now; the job waits on Home's "next scheduled
    // job" card until 30 minutes before its pickup.
    unawaited(context.read<TripProvider>().loadOrders());
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: AppLocalizedText('scheduled_accepted_message'.tr()),
      ),
    );
    onNavigatingToTrip?.call();
    return;
  }
  if (onTrip || context.read<TripProvider>().acceptedQueued) {
    // The next trip: reserved behind the current one, which carries on.
    final trips = context.read<TripProvider>();
    await trips.reserveNextTrip(tripId, offerData);
    unawaited(trips.loadOrders());
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: AppLocalizedText('next_trip_reserved_message'.tr()),
      ),
    );
    onNavigatingToTrip?.call();
    return;
  }
  // Home and My Orders show the new job straight away.
  unawaited(context.read<TripProvider>().loadOrders());
  onNavigatingToTrip?.call();
  await Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) =>
          PickupDirectionScreen(tripId: tripId, offerData: offerData),
    ),
  );
}

/// [offer] with [seconds] left to answer.
Map<String, dynamic> offerWithTimeLeft(
  Map<String, dynamic> offer,
  int seconds,
) => {
  ...offer,
  'offer': {
    if (offer['offer'] is Map) ...Map<String, dynamic>.from(offer['offer']),
    'remainingSeconds': seconds < 0 ? 0 : seconds,
  },
};

/// Shown while the driver is suspended for cancelling an accepted trip.
class _SuspendedCard extends StatelessWidget {
  const _SuspendedCard({required this.minutesLeft});

  final int minutesLeft;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('home-suspended-alert'),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: themed(0xFFFDECEA),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: themed(0xFFF5B7B1)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.block_rounded, color: themed(0xFFC62828), size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppLocalizedText(
                'account_suspended_title'.tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w700,
                  color: themed(0xFFB71C1C),
                ),
              ),
              const SizedBox(height: 3),
              AppLocalizedText(
                'account_suspended_body'.tr(args: ['$minutesLeft']),
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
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

/// Shown on the home screen until KYC is complete.
class _KycAlertCard extends StatelessWidget {
  const _KycAlertCard({required this.pending, required this.onPressed});

  /// Translation keys of the documents not verified yet.
  final List<String> pending;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('home-kyc-alert'),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: themed(0xFFFFF4E5),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: themed(0xFFF2C46D)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: Colors.orange.withValues(alpha: 0.15),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.warning_amber_rounded,
            color: Colors.orange.shade800,
            size: 22,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppLocalizedText(
                'home_kyc_alert_title'.tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w700,
                  color: colorregulartext,
                ),
              ),
              const SizedBox(height: 4),
              AppLocalizedText(
                'home_kyc_alert_body'.tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  height: 1.4,
                  color: colorRegularSubText,
                ),
              ),
              if (pending.isNotEmpty) ...[
                const SizedBox(height: 6),
                AppLocalizedText(
                  'home_kyc_alert_pending'.tr(
                    args: [pending.map((key) => key.tr()).join(', ')],
                  ),
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    fontWeight: FontWeight.w600,
                    color: Colors.orange.shade800,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              FilledButton(
                key: const ValueKey('home-kyc-alert-action'),
                onPressed: onPressed,
                style: movezoCompactButtonStyle,
                child: AppLocalizedText('kyc_complete_action'.tr()),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// "Hello, Rajat / How are you?" with the bell and the profile picture.
@visibleForTesting
class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.name,
    required this.imageUrl,
    required this.imageHeaders,
  });
  final String name;
  final String imageUrl;
  final Map<String, String> imageHeaders;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text.rich(
                TextSpan(
                  text: 'hello'.tr(),
                  style: TextStyle(
                    fontSize: Fonts.sizeTitle,
                    color: colorregulartext,
                    fontWeight: FontWeight.w700,
                  ),
                  children: [
                    TextSpan(
                      // However the name was stored, it starts with a capital.
                      text: capitalizeName(name),
                      style: TextStyle(color: themed(0xFF1648FF)),
                    ),
                  ],
                ),
              ),
              //const SizedBox(height: 2),
              AppLocalizedText(
                'how_are_you'.tr(),
                style: TextStyle(
                  color: colorRegularSubText,
                  fontSize: Fonts.sizeRegular,
                ),
              ),
            ],
          ),
        ),
        InkWell(
          key: const ValueKey('home-notifications'),
          onTap: () => AppNavigator.push(context, Routes.notifications),
          // The bell artwork is dark; tint it light on dark backgrounds.
          child: Image.asset(
            CommonImages.notification,
            height: 25,
            width: 25,
            color: AppPalette.isDark ? colorregulartext : null,
          ),
        ),
        // const SizedBox(width: 13),
        // Container(
        //   width: 34,
        //   height: 34,
        //   decoration: BoxDecoration(
        //     shape: BoxShape.circle,
        //     color: themed(0xFFE5EBFF),
        //     border: Border.all(color: themed(0xFF1648FF), width: 1.2),
        //   ),
        //   child: ClipOval(
        //     child: imageUrl.isEmpty
        //         ? AppIcon(
        //             CommonImages.User,
        //             color: themed(0xFF3156D9),
        //             size: 21,
        //           )
        //         : Image.network(
        //             imageUrl,
        //             headers: imageHeaders,
        //             fit: BoxFit.cover,
        //             errorBuilder: (_, _, _) => AppIcon(
        //               CommonImages.User,
        //               color: themed(0xFF3156D9),
        //               size: 21,
        //             ),
        //           ),
        //   ),
        // ),
      ],
    ),
  );
}

class _OnlineCard extends StatelessWidget {
  const _OnlineCard({
    required this.availability,
    required this.stopping,
    required this.enabled,
    required this.isLoading,
    required this.onChanged,
    required this.onDisabledTap,
    this.vehicle,
    this.vehicleImage,
    this.onChangeVehicle,
  });
  final DriverAvailability availability;
  final VoidCallback? onChangeVehicle;

  /// The vehicle the driver is online with.
  final String? vehicle;
  final String? vehicleImage;

  /// On a job with no new requests after it: the switch shows off.
  final bool stopping;
  final bool enabled;
  final bool isLoading;
  final ValueChanged<bool>? onChanged;
  final VoidCallback? onDisabledTap;

  /// DA-06: Offline grey, Online green, On a Job amber.
  /// (status word, accent, card background, subtitle)
  (String, Color, Color, String) get _style => switch (availability) {
    DriverAvailability.offline => (
      'offline',
      themed(0xFF6B6B70),
      themed(0xFFF1F1F3),
      enabled ? 'go_online_to_receive_jobs' : 'complete_driver_setup',
    ),
    DriverAvailability.online => (
      'online',
      colorStatusGreen,
      themed(0xFFE7F6EC),
      'ready_receive_jobs',
    ),
    DriverAvailability.onJob => (
      'on_a_job',
      colorStatusAmber,
      themed(0xFFFFF3DD),
      'on_job_sub',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final (status, accent, background, subtitle) = _style;
    return Material(
      key: ValueKey('online-card-${availability.name}'),
      color: background,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: onDisabledTap,
        borderRadius: BorderRadius.circular(11),
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: vehicle == null ? 0 : 8,
          ),
          child: Row(
            children: [
              const _CircleIcon(icon: CommonImages.User, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        text: '${'you_are'.tr()} ',
                        style: TextStyle(
                          fontSize: Fonts.sizeBold,
                          color: colorregulartext,
                          fontWeight: FontWeight.w600,
                          fontFamily: Fonts.satoshiBold,
                        ),
                        children: [
                          TextSpan(
                            text: status.tr(),
                            style: TextStyle(
                              color: accent,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppLocalizedText(
                      (stopping ? 'stop_after_job_on' : subtitle).tr(),
                      style: TextStyle(
                        color: themed(0xFF4F4F53),
                        fontSize: Fonts.sizeRegular,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (vehicle != null) ...[
                      const SizedBox(height: 4),
                      InkWell(
                        onTap: onChangeVehicle,
                        child: Row(
                          key: const ValueKey('online-card-vehicle'),
                          children: [
                            if (vehicleImage case final image?)
                              Image.asset(
                                image,
                                key: const ValueKey(
                                  'online-card-vehicle-image',
                                ),
                                width: 36,
                                height: 28,
                                fit: BoxFit.contain,
                              )
                            else
                              AppIcon(
                                CommonImages.tabler_truck,
                                size: 14,
                                color: accent,
                              ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: AppLocalizedText(
                                vehicle!,
                                translate: false,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: colorregulartext,
                                  fontSize: Fonts.sizeRegular,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (onChangeVehicle != null) ...[
                              const SizedBox(width: 8),
                              AppLocalizedText(
                                'online_vehicle_change'.tr(),
                                style: TextStyle(
                                  color: colorsecondary,
                                  fontSize: Fonts.sizeRegular,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              isLoading
                  ? SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colorsecondary,
                      ),
                    )
                  : _CompactSwitch(
                      value:
                          availability != DriverAvailability.offline &&
                          !stopping,
                      onChanged: onChanged,
                      activeColor: accent,
                    ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EarningsCard extends StatelessWidget {
  const _EarningsCard();

  /// "6.5 h"; whole hours without the decimal.
  static String _hours(num minutes) {
    final hours = (minutes / 6).round() / 10;
    return '${hours == hours.roundToDouble() ? hours.toInt() : hours} h';
  }

  @override
  Widget build(BuildContext context) {
    final today = context.watch<DailyPerformanceProvider>().performance;
    // "-100%" on a day with nothing earned yet says nothing useful.
    final change = today == null || today.earnings == 0
        ? null
        : today.changePercent;
    return _DashboardCard(
      height: 110,
      padding: const EdgeInsets.all(13),
      // Intrinsic so the divider spans the card as the text grows.
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _MetricLabel(
                    icon: CommonImages.Subtract,
                    text: 'today_earnings'.tr(),
                  ),
                  //const SizedBox(height: 7),
                  AppLocalizedText(
                    // Whole rupees: ₹131.33 shows as ₹131.
                    today == null
                        ? '—'
                        : '₹${formatRupees(today.earnings.round())}',
                    style: TextStyle(
                      fontSize: Fonts.sizeTitle,
                      fontWeight: FontWeight.w700,
                      color: themed(0XFF1A1C1C),
                    ),
                  ),
                  if (change != null) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Transform.flip(
                          flipY: change < 0,
                          child: Image.asset(
                            CommonImages.arrow_Right_Up,
                            height: 14,
                            color: change < 0 ? error : themed(0xFF25A65A),
                          ),
                        ),
                        Flexible(
                          child: AppLocalizedText(
                            'vs_yesterday'.tr(
                              args: [
                                '${change > 0 ? '+' : ''}'
                                    '${change.toStringAsFixed(change % 1 == 0 ? 0 : 1)}%',
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: Fonts.sizeRegular,
                              color: themed(0xFF353535),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            VerticalDivider(width: 22, color: themed(0xFFECECEC)),
            Expanded(
              flex: 5,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _SideMetric(
                    icon: CommonImages.Home,
                    label: 'completed_trips'.tr(),
                    value: today == null ? '—' : '${today.completedTrips}',
                  ),
                  const SizedBox(height: 12),
                  _SideMetric(
                    icon: CommonImages.Clock_Circle,
                    label: 'online_hours'.tr(),
                    value: today == null ? '—' : _hours(today.onlineMinutes),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A preset of free cargo space, in feet.
typedef _Space = (int length, int width, int height);

/// Capacity Share (Saver): the driver's free weight and space for pooled
/// shipments. Collapses when switched off. Saved on the phone.
class _CapacityCard extends StatefulWidget {
  const _CapacityCard();

  /// DA-04: free volume in centimetres (L × W × H).
  static const spacePresets = <_Space>[
    (120, 90, 90),
    (180, 120, 120),
    (240, 150, 150),
    (300, 180, 180),
    (420, 210, 210),
  ];

  static String spaceLabel(_Space space) =>
      '${space.$1} × ${space.$2} × ${space.$3} cm';

  /// A size saved in feet before DA-04, in centimetres (nearest 10 cm).
  static int feetToCm(num feet) => ((feet * 30.48) / 10).round() * 10;

  @override
  State<_CapacityCard> createState() => _CapacityCardState();
}

class _CapacityCardState extends State<_CapacityCard> {
  bool _enabled = true;
  final _weight = TextEditingController(text: '500');
  _Space _space = _CapacityCard.spacePresets.first;

  @override
  void initState() {
    super.initState();
    AppPreferences.getCapacityShare().then((saved) {
      if (!mounted || saved == null) return;
      final spaceCm = saved['spaceCm'];
      final spaceFt = saved['space'];
      setState(() {
        _enabled = saved['enabled'] != false;
        final weight = saved['freeWeightKg'];
        if (weight is num && weight > 0) _weight.text = '${weight.round()}';
        if (spaceCm is List && spaceCm.length == 3) {
          final dims = spaceCm.map((d) => (d as num).round()).toList();
          _space = (dims[0], dims[1], dims[2]);
        } else if (spaceFt is List && spaceFt.length == 3) {
          // Saved in feet by an older version.
          final dims = spaceFt
              .map((d) => _CapacityCard.feetToCm(d as num))
              .toList();
          _space = (dims[0], dims[1], dims[2]);
        }
      });
    });
  }

  @override
  void dispose() {
    _weight.dispose();
    super.dispose();
  }

  void _save() => AppPreferences.setCapacityShare({
    'enabled': _enabled,
    'freeWeightKg': int.tryParse(_weight.text) ?? 0,
    'spaceCm': [_space.$1, _space.$2, _space.$3],
  });

  /// Free space (and free weight) in a sheet of option cards with Save.
  Future<void> _pickSpace() async {
    final picked = await showModalBottomSheet<(_Space, int)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: colorSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _CapacitySpaceSheet(
        maxKg: context.read<VehicleProvider?>()?.largestCapacityKg,
        space: _space,
        weightKg: int.tryParse(_weight.text) ?? 0,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _space = picked.$1;
      _weight.text = '${picked.$2}';
    });
    _save();
  }

  @override
  Widget build(BuildContext context) => _DashboardCard(
    padding: EdgeInsets.fromLTRB(12, 12, 12, _enabled ? 15 : 12),
    child: AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: Column(
        children: [
          Row(
            children: [
              const _CircleIcon(icon: CommonImages.Box, size: 28),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: AppLocalizedText(
                            'capacity_share'.tr(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: Fonts.sizeBold,
                              color: colorregulartext,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                        _MiniTag(text: 'lower_cost'.tr()),
                      ],
                    ),
                    const SizedBox(height: 2),
                    AppLocalizedText(
                      'capacity_share_driver_sub'.tr(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: Fonts.sizeCaption,
                        color: themed(0xFF777777),
                      ),
                    ),
                  ],
                ),
              ),
              _CompactSwitch(
                large: true,
                value: _enabled,
                onChanged: (value) {
                  setState(() => _enabled = value);
                  _save();
                },
              ),
            ],
          ),
          // Collapsed when switched off.
          if (_enabled) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: themed(0xFFF9F9FA),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      AppLocalizedText(
                        'add_few_details'.tr(),
                        style: TextStyle(
                          fontSize: Fonts.sizeRegular,
                          color: colorregulartext,
                        ),
                      ),
                      const SizedBox(width: 2),
                      // DP-03: how pooled shipments work.
                      InkResponse(
                        key: const ValueKey('capacity-pooling-info'),
                        radius: 16,
                        onTap: () => showPoolingInfoSheet(context),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            Icons.info_outline,
                            size: 14,
                            color: colorsecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const _CapacityRouteRow(),
                  const SizedBox(height: 8),
                  _CapacityBox(
                    label: 'capacity_free_weight'.tr(),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('capacity-free-weight'),
                            controller: _weight,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            // A tap anywhere else closes the keyboard.
                            onTapOutside: (_) =>
                                FocusManager.instance.primaryFocus?.unfocus(),
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(5),
                            ],
                            onChanged: (_) => _save(),
                            style: TextStyle(
                              fontSize: Fonts.sizeBold,
                              fontWeight: FontWeight.w600,
                              color: colorregulartext,
                            ),
                            decoration: const InputDecoration(
                              isCollapsed: true,
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ),
                        AppLocalizedText(
                          'capacity_unit_kg'.tr(),
                          style: TextStyle(
                            fontSize: Fonts.sizeBold,
                            fontWeight: FontWeight.w600,
                            color: colorRegularSubText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  _CapacityBox(
                    key: const ValueKey('capacity-free-space'),
                    label: 'capacity_free_space'.tr(),
                    onTap: _pickSpace,
                    child: Row(
                      children: [
                        Expanded(
                          child: AppLocalizedText(
                            _CapacityCard.spaceLabel(_space),
                            translate: false,
                            style: TextStyle(
                              fontSize: Fonts.sizeBold,
                              fontWeight: FontWeight.w600,
                              color: colorregulartext,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: colorDarkGrey,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// DA-04: the route pooled shipments are matched to (the current trip)
/// and the 0% commission on them.
class _CapacityRouteRow extends StatelessWidget {
  const _CapacityRouteRow();

  @override
  Widget build(BuildContext context) {
    final trip = context.watch<TripProvider>().activeTrip;
    final offer = trip == null ? null : TripOfferData(trip);
    final from = offer?.pickupPlace ?? '';
    final to = offer?.dropPlace ?? '';
    final route = from.isNotEmpty && to.isNotEmpty
        ? '$from → $to'
        : 'capacity_route_nearby'.tr();
    return Row(
      key: const ValueKey('capacity-route'),
      children: [
        Icon(Icons.alt_route_rounded, size: 16, color: colorsecondary),
        const SizedBox(width: 6),
        Expanded(
          child: AppLocalizedText(
            'capacity_route'.tr(args: [route]),
            translate: false,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: Fonts.sizeRegular,
              fontWeight: FontWeight.w600,
              color: colorregulartext,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          key: const ValueKey('capacity-commission'),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: themed(0xFFE7F6EC),
            borderRadius: BorderRadius.circular(20),
          ),
          child: AppLocalizedText(
            'capacity_commission'.tr(args: ['0%']),
            translate: false,
            style: TextStyle(
              fontSize: Fonts.sizeRegular,
              fontWeight: FontWeight.w700,
              color: colorStatusGreen,
            ),
          ),
        ),
      ],
    );
  }
}

/// A labelled value box inside the Capacity Share card.
/// Capacity Share: pick the free space left in the vehicle (one bordered
/// card per size, the selected one highlighted) and the free weight, then
/// Save. Returns (space, weight in kg).
class _CapacitySpaceSheet extends StatefulWidget {
  const _CapacitySpaceSheet({
    required this.space,
    required this.weightKg,
    this.maxKg,
  });
  final _Space space;
  final int weightKg;

  /// The biggest the driver's vehicles carry; null when unknown.
  final num? maxKg;

  @override
  State<_CapacitySpaceSheet> createState() => _CapacitySpaceSheetState();
}

class _CapacitySpaceSheetState extends State<_CapacitySpaceSheet> {
  late _Space _selected = widget.space;
  late final _weight = TextEditingController(
    text: widget.weightKg > 0 ? '${widget.weightKg}' : '',
  );

  @override
  void dispose() {
    _weight.dispose();
    super.dispose();
  }

  int get _weightKg => int.tryParse(_weight.text.trim()) ?? 0;

  bool get _tooHeavy => widget.maxKg != null && _weightKg > widget.maxKg!;

  @override
  Widget build(BuildContext context) => GestureDetector(
    // A tap on any empty part of the sheet closes the keyboard.
    behavior: HitTestBehavior.translucent,
    onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
    child: Padding(
      // Stays above the keyboard while the weight is typed.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppLocalizedText(
                'capacity_space_title'.tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeTitle,
                  fontWeight: FontWeight.w700,
                  color: colorregulartext,
                ),
              ),
              const SizedBox(height: 4),
              AppLocalizedText(
                'capacity_space_hint'.tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  color: colorRegularSubText,
                ),
              ),
              const SizedBox(height: 16),
              for (final space in _CapacityCard.spacePresets) ...[
                _SpaceOption(
                  space: space,
                  selected: space == _selected,
                  onTap: () {
                    FocusManager.instance.primaryFocus?.unfocus();
                    setState(() => _selected = space);
                  },
                ),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: AppLocalizedText(
                      'capacity_free_weight'.tr(),
                      style: TextStyle(
                        fontSize: Fonts.sizeBold,
                        fontWeight: FontWeight.w600,
                        color: colorregulartext,
                      ),
                    ),
                  ),
                  Container(
                    width: 120,
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: themed(0xFFF9F9FA),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: themed(0xFFE7E7E7)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('capacity-sheet-weight'),
                            controller: _weight,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            // A tap anywhere else closes the keyboard.
                            onTapOutside: (_) =>
                                FocusManager.instance.primaryFocus?.unfocus(),
                            textAlign: TextAlign.center,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(5),
                            ],
                            onChanged: (_) => setState(() {}),
                            style: TextStyle(
                              fontSize: Fonts.sizeBold,
                              fontWeight: FontWeight.w600,
                              color: colorregulartext,
                            ),
                            decoration: const InputDecoration(
                              isCollapsed: true,
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ),
                        AppLocalizedText(
                          'capacity_unit_kg'.tr(),
                          style: TextStyle(
                            fontSize: Fonts.sizeBold,
                            fontWeight: FontWeight.w600,
                            color: colorRegularSubText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_tooHeavy) ...[
                const SizedBox(height: 6),
                AppLocalizedText(
                  'capacity_weight_max'.tr(args: ['${widget.maxKg!.round()}']),
                  style: TextStyle(fontSize: Fonts.sizeRegular, color: error),
                ),
              ],
              const SizedBox(height: 20),
              MovezoPrimaryButton(
                key: const ValueKey('capacity-sheet-save'),
                label: 'capacity_save'.tr(),
                // A free weight is needed to share capacity.
                onPressed: _weightKg <= 0 || _tooHeavy
                    ? null
                    : () => Navigator.pop(context, (_selected, _weightKg)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// One free-space size: box icon, size, radio; blue border when selected.
class _SpaceOption extends StatelessWidget {
  const _SpaceOption({
    required this.space,
    required this.selected,
    required this.onTap,
  });
  final _Space space;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? colorsecondary.withValues(alpha: 0.06) : colorSurface,
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      key: ValueKey('capacity-space-${space.$1}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? colorsecondary : themed(0xFFE7E7E7),
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: themed(0xFFF0F3FF),
                borderRadius: BorderRadius.circular(9),
              ),
              child: AppIcon(CommonImages.Box, size: 19, color: colorsecondary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AppLocalizedText(
                _CapacityCard.spaceLabel(space),
                translate: false,
                style: TextStyle(
                  fontSize: Fonts.sizeBold,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? colorsecondary : colorregulartext,
                ),
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: selected ? colorsecondary : colorDarkGrey,
              size: 22,
            ),
          ],
        ),
      ),
    ),
  );
}

class _CapacityBox extends StatelessWidget {
  const _CapacityBox({
    super.key,
    required this.label,
    required this.child,
    this.onTap,
  });
  final String label;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: colorSurface,
    borderRadius: BorderRadius.circular(7),
    child: InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(11, 8, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppLocalizedText(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: Fonts.sizeCaption,
                color: themed(0xFF4F4F53),
              ),
            ),
            const SizedBox(height: 4),
            child,
          ],
        ),
      ),
    ),
  );
}

/// DP-03: pooled shipments show in the Job Board with a "Pooling" chip and
/// pay extra on the same route.
Future<void> showPoolingInfoSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: colorSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        Widget point(IconData icon, String key) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: colorsecondary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 17, color: colorsecondary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: AppLocalizedText(
                    key.tr(),
                    style: TextStyle(
                      fontSize: Fonts.sizeBold,
                      height: 1.4,
                      color: colorregulartext,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLocalizedText(
                  'pooling_info_title'.tr(),
                  style: TextStyle(
                    fontSize: Fonts.sizeTitle,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
                const SizedBox(height: 14),
                point(Icons.work_outline_rounded, 'pooling_info_job_board'),
                // How the chip looks on a Job Board request.
                Padding(
                  padding: const EdgeInsets.fromLTRB(42, 0, 0, 14),
                  child: Container(
                    key: const ValueKey('pooling-chip'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colorsecondary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: colorsecondary.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.merge_type_rounded,
                          size: 13,
                          color: colorsecondary,
                        ),
                        const SizedBox(width: 4),
                        AppLocalizedText(
                          'pooling_chip'.tr(),
                          style: TextStyle(
                            fontSize: Fonts.sizeBold,
                            fontWeight: FontWeight.w700,
                            color: colorsecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                point(Icons.alt_route_rounded, 'pooling_info_route'),
                point(Icons.inventory_2_outlined, 'pooling_info_fit'),
                const SizedBox(height: 4),
                MovezoPrimaryButton(
                  label: 'pooling_info_ok'.tr(),
                  onPressed: () => Navigator.pop(sheetContext),
                ),
              ],
            ),
          ),
        );
      },
    );

class _ActiveJobCard extends StatelessWidget {
  const _ActiveJobCard({this.paused = false, this.offline = false});

  /// Offline: nothing is being scanned for.
  final bool offline;

  /// DA-06: on a job, instant jobs are paused: the card is greyed out. It
  /// still opens the Job Board, where scheduled jobs can be taken.
  final bool paused;

  @override
  Widget build(BuildContext context) => InkWell(
    key: const ValueKey('home-active-job-search'),
    // The list of nearby jobs to accept.
    onTap: () => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ActiveJobSearchScreen()),
    ),
    borderRadius: BorderRadius.circular(10),
    child: paused
        ? Opacity(
            key: const ValueKey('home-active-job-search-paused'),
            opacity: 0.5,
            child: ColorFiltered(
              colorFilter: const ColorFilter.mode(
                Colors.grey,
                BlendMode.saturation,
              ),
              child: _activeJobCard(),
            ),
          )
        : _activeJobCard(),
  );

  Widget _activeJobCard() => _DashboardCard(
    height: 62,
    padding: const EdgeInsets.fromLTRB(12, 8, 7, 8),
    child: Row(
      children: [
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppLocalizedText(
                'active_job_search'.tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w700,
                  fontFamily: Fonts.satoshiBold,
                  color: colorregulartext,
                ),
              ),
              const SizedBox(height: 1),
              AppLocalizedText(
                (paused
                        ? 'on_job_instant_paused'
                        : offline
                        ? 'scanning_offline'
                        : 'scanning_nearby')
                    .tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeBold,
                  color: themed(0xFF3F68FF),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        Container(
          width: 90,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0x00FFFFFF), themed(0xFFE6EEFF)],
            ),
          ),
          child: Image.asset(
            CommonImages.active_job_search,
            // The card used to clip it at 46; keep that as it grows.
            height: 46,
            width: 130,
          ),
        ),
      ],
    ),
  );
}

class _WalletCard extends StatefulWidget {
  const _WalletCard();

  @override
  State<_WalletCard> createState() => _WalletCardState();
}

class _WalletCardState extends State<_WalletCard> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<WalletProvider>().loadSummary();
    });
  }

  void _open(Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final balance = context.watch<WalletProvider>().summary?.netBalance;
    return InkWell(
      onTap: () => _open(const MyWalletScreen()),
      borderRadius: BorderRadius.circular(10),
      child: _DashboardCard(
        height: 62,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            const _CircleIcon(icon: CommonImages.wallet_balance, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppLocalizedText(
                    'wallet_balance'.tr(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: Fonts.sizeBold,
                      color: themed(0xFF5F5E5E),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  AppLocalizedText(
                    balance == null ? '—' : signedRupees(balance),
                    translate: false,
                    style: TextStyle(
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w700,
                      // A negative balance (dues owed) is red.
                      color: balance != null && balance < 0
                          ? error
                          : themed(0xFF1A1C1C),
                    ),
                  ),
                ],
              ),
            ),
            // Withdraw is hidden for now.
            // SizedBox(
            //   height: 32,
            //   child: ElevatedButton(
            //     key: const ValueKey('home-withdraw'),
            //     onPressed: () => _open(const WithdrawMoneyScreen()),
            //     style: ElevatedButton.styleFrom(
            //       elevation: 0,
            //       backgroundColor: colorsecondary,
            //       foregroundColor: colorWhite,
            //       padding: const EdgeInsets.symmetric(horizontal: 16),
            //       shape: RoundedRectangleBorder(
            //         borderRadius: BorderRadius.circular(5),
            //       ),
            //     ),
            //     child: Row(
            //       children: [
            //         AppLocalizedText(
            //           'withdraw'.tr(),
            //           style: const TextStyle(
            //             fontSize: Fonts.sizeBold,
            //             fontWeight: FontWeight.w700,
            //           ),
            //         ),
            //         const SizedBox(width: 4),
            //         AppIcon(
            //           CommonImages.Arrow_right,
            //           size: 15,
            //           color: colorWhite,
            //         ),
            //       ],
            //     ),
            //   ),
            // ),
          ],
        ),
      ),
    );
  }
}

class DriverBidsSheet extends StatelessWidget {
  const DriverBidsSheet({
    super.key,
    required this.tabs,
    required this.selectedTab,
    required this.onTabChanged,
    required this.bids,
  });

  final List<String> tabs;
  final int selectedTab;
  final ValueChanged<int> onTabChanged;
  final List<DriverBid> bids;

  @override
  Widget build(BuildContext context) => _DashboardCard(
    padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
    child: Column(
      children: [
        SizedBox(
          height: 34,
          child: Row(
            children: List.generate(tabs.length, (index) {
              final selected = selectedTab == index;
              return Expanded(
                child: GestureDetector(
                  onTap: () => onTabChanged(index),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    alignment: Alignment.center,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: selected ? colorsecondary : Colors.transparent,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: AppLocalizedText(
                      tabs[index],
                      style: TextStyle(
                        color: selected ? colorWhite : themed(0xFF222222),
                        fontSize: Fonts.sizeBold,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 19),
        ...List.generate(
          bids.length,
          (index) => Column(
            children: [
              DriverBidRow(bid: bids[index]),
              if (index != bids.length - 1)
                Divider(height: 19, color: themed(0xFFE8E8E8)),
            ],
          ),
        ),
        const SizedBox(height: 17),
        Container(
          width: double.infinity,
          height: 48,
          decoration: BoxDecoration(
            gradient: primaryGradient,
            borderRadius: BorderRadius.circular(8),
          ),
          child: TextButton(
            onPressed: () =>
                _showAllBids(context, tabs, selectedTab, onTabChanged, bids),
            child: AppLocalizedText(
              'view_all'.tr(),
              style: const TextStyle(
                color: Colors.white,
                fontSize: Fonts.sizeBold,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    ),
  );

  void _showAllBids(
    BuildContext context,
    List<String> labels,
    int selected,
    ValueChanged<int> onChanged,
    List<DriverBid> items,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => DraggableScrollableSheet(
        initialChildSize: .72,
        minChildSize: .45,
        maxChildSize: .92,
        expand: false,
        builder: (_, controller) => Container(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
          decoration: BoxDecoration(
            color: themed(0xFFF9F9F9),
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            children: [
              Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: themed(0xFFD2D2D2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: AppLocalizedText(
                      labels[selected],
                      style: const TextStyle(
                        fontSize: Fonts.sizeTitle,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Expanded(
                child: ListView.separated(
                  controller: controller,
                  padding: const EdgeInsets.only(top: 8),
                  itemCount: items.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 10),
                  itemBuilder: (_, index) => _DashboardCard(
                    padding: const EdgeInsets.all(12),
                    child: DriverBidRow(bid: items[index]),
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

class DriverBidRow extends StatelessWidget {
  const DriverBidRow({super.key, required this.bid});
  final DriverBid bid;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 75,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: themed(0xFFF0E9DF),
            borderRadius: BorderRadius.circular(5),
          ),
          child: const AppIcon(
            CommonImages.User,
            size: 27,
            // color: Color(0xFF9B6339),
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: AppLocalizedText(
                      bid.name,
                      style: TextStyle(
                        fontSize: Fonts.sizeBold,
                        fontWeight: FontWeight.w700,
                        color: colorregulartext,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Image.asset(
                    CommonImages.Verified_Check,
                    height: 15,
                    width: 15,
                    color: themed(0xFF1648FF),
                  ),
                  const SizedBox(width: 4),
                  _MiniTag(text: bid.badge.tr()),
                ],
              ),
              const SizedBox(height: 3),
              Row(
                children: [
                  Image.asset(
                    CommonImages.Star,
                    height: 12,
                    width: 12,
                    color: themed(0xFFFFB800),
                  ),
                  const SizedBox(width: 2),
                  AppLocalizedText(
                    bid.rating.tr(),
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular,
                      color: themed(0xFF555555),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              AppLocalizedText(
                'vehicle_bid_detail'.tr(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  color: themed(0xFF5D5D5D),
                ),
              ),
              const SizedBox(height: 3),
              Wrap(
                spacing: 4,
                children: [
                  _MiniTag(text: 'humble'.tr()),
                  _MiniTag(text: 'corporate_projects_480'.tr(), gray: true),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 78,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AppLocalizedText(
                '₹ ${bid.amount}',
                style: TextStyle(
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w700,
                  color: colorregulartext,
                ),
              ),
              const SizedBox(height: 2),
              AppLocalizedText(
                'move_duration_1_10_hr'.tr(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  color: themed(0xFF5D5D5D),
                ),
              ),
              const SizedBox(height: 2),
              AppLocalizedText(
                bid.note.tr(),
                maxLines: 1,
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  color: themed(0xFF1648FF),
                ),
              ),

              const SizedBox(height: 5),
              SizedBox(
                width: 66,
                height: 22,
                child: ElevatedButton(
                  onPressed: () {},
                  style: ElevatedButton.styleFrom(
                    padding: EdgeInsets.zero,
                    elevation: 0,
                    backgroundColor: colorsecondary,
                    foregroundColor: colorWhite,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  child: AppLocalizedText(
                    're_bid'.tr(),
                    style: const TextStyle(
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w600,
                    ),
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

class _ReferCard extends StatelessWidget {
  const _ReferCard();

  @override
  Widget build(BuildContext context) => Container(
    height: 88,
    padding: const EdgeInsets.symmetric(horizontal: 14),
    decoration: BoxDecoration(
      color: themedInk(0xFF090909),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppLocalizedText(
                'refer_earn'.tr(),
                style: TextStyle(
                  color: themed(0xFF3F6BFF),
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              AppLocalizedText(
                'refer_subtitle'.tr(),
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: Fonts.sizeRegular,
                ),
              ),
            ],
          ),
        ),
        Icon(Icons.card_giftcard_rounded, color: themed(0xFF3156FF), size: 56),
      ],
    ),
  );
}

class _DashboardCard extends StatelessWidget {
  const _DashboardCard({
    required this.child,
    this.height,
    this.padding = const EdgeInsets.all(12),
  });
  final Widget child;

  /// Minimum height; the card grows with large system font sizes.
  final double? height;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    constraints: height == null ? null : BoxConstraints(minHeight: height!),
    padding: padding,
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(12),
      boxShadow: const [
        BoxShadow(
          color: Color(0x10000000),
          blurRadius: 18,
          offset: Offset(0, 5),
        ),
      ],
    ),
    child: child,
  );
}

class _CircleIcon extends StatelessWidget {
  const _CircleIcon({required this.icon, required this.size});
  final String icon;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: 30,
    height: 30,
    padding: EdgeInsets.all(5),
    decoration: BoxDecoration(
      color: themed(0xFFF0F3FF),
      shape: BoxShape.circle,
    ),
    child: Image.asset(icon, width: size * .55, color: themed(0xFF1648FF)),
  );
}

class _CompactSwitch extends StatelessWidget {
  const _CompactSwitch({
    required this.value,
    required this.onChanged,
    this.large = false,
    this.activeColor,
  });
  final bool value;
  final ValueChanged<bool>? onChanged;

  /// Track colour when on; the app's secondary colour by default.
  final Color? activeColor;

  /// The "You are Online / Offline" toggle keeps the compact size; other
  /// toggles (e.g. Capacity Share) are drawn larger.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final toggle = Switch(
      value: value,
      onChanged: onChanged,
      activeTrackColor: activeColor ?? colorsecondary,
      activeThumbColor: Colors.white,
      inactiveTrackColor: themed(0xFFD9D9D9),
      materialTapTargetSize: large ? MaterialTapTargetSize.shrinkWrap : null,
    );
    if (!large) {
      return SizedBox(width: 34, height: 20.92, child: toggle);
    }
    // The whole switch scaled to a bigger box, same proportions.
    return SizedBox(
      width: 46,
      height: 28,
      child: FittedBox(fit: BoxFit.contain, child: toggle),
    );
  }
}

class _MetricLabel extends StatelessWidget {
  const _MetricLabel({required this.icon, required this.text});
  final String icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Image.asset(icon, height: 22, width: 22),
      const SizedBox(width: 7),
      Flexible(
        child: AppLocalizedText(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: colorregulartext,
            fontSize: Fonts.sizeRegular,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    ],
  );
}

class _SideMetric extends StatelessWidget {
  const _SideMetric({
    required this.icon,
    required this.label,
    required this.value,
  });
  final String icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 28,
        height: 28,
        padding: EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: themed(0xFFF0F3FF),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Image.asset(icon, color: colorsecondary, width: 16, height: 16),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppLocalizedText(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colorregulartext,
                fontSize: Fonts.sizeRegular,
                fontWeight: FontWeight.w500,
                height: 1,
              ),
            ),
            const SizedBox(height: 3),
            AppLocalizedText(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: Fonts.sizeBold,
                height: 1,
                fontWeight: FontWeight.w700,
                color: colorregulartext,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.text, this.gray = false});
  final String text;
  final bool gray;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
    decoration: BoxDecoration(
      color: gray ? themed(0xFFF2F2F2) : themed(0xFFE9EEFF),
      borderRadius: BorderRadius.circular(2),
    ),
    child: AppLocalizedText(
      text,
      style: TextStyle(
        color: gray ? themed(0xFF555555) : themed(0xFF262AC2),
        fontSize: Fonts.sizeCaption,
      ),
    ),
  );
}

class DriverBid {
  const DriverBid(this.name, this.rating, this.amount, this.badge, this.note);
  final String name;
  final String rating;
  final String amount;
  final String badge;
  final String note;
}
