import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/design_metrics.dart';
import '../../trip_module/provider/trip_provider.dart';
import '../../trip_module/models/scheduled_start.dart';
import '../../trip_module/models/trip_offer_data.dart';
import 'order_activity_card.dart';
import 'past_order_card.dart';
import 'order_details_screen.dart';
import '../models/driver_order.dart';
import '../models/order_tabs.dart';
import '../widgets/bid_card.dart';
import '../../driver/provider/driver_socket_provider.dart';
import 'package:movezodriver/core/constants/common_font.dart';

class DriverOrdersScreen extends StatefulWidget {
  const DriverOrdersScreen({super.key});

  @override
  State<DriverOrdersScreen> createState() => _DriverOrdersScreenState();
}

class _DriverOrdersScreenState extends State<DriverOrdersScreen> {
  String _selectedFilter = 'all';

  /// The next page loads when this close to the end of the list.
  static const _loadAhead = 300.0;

  final _scroll = ScrollController();

  /// The sideways scroll of the tab row.
  final _tabScroll = ScrollController();

  /// Selects a tab and slides the row to bring it to the middle, so the tabs
  /// beside it show. Only the row moves, not the order list.
  void _select(String filter, BuildContext tab) {
    setState(() => _selectedFilter = filter);
    final target = tab.findRenderObject();
    if (target == null || !_tabScroll.hasClients) return;
    _tabScroll.position.ensureVisible(
      target,
      alignment: 0.5,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  /// The history lists behind the selected tab (bids are not paged).
  List<String> get _pagedStatuses => switch (_selectedFilter) {
    'all' => const ['upcoming', 'history'],
    'upcoming' => const ['upcoming'],
    'finished' || 'rejected' => const ['history'],
    _ => const [],
  };

  /// Loads the next page when the end is near, including when a short list
  /// does not fill the screen. A failed page waits for "Try Again".
  Future<void> _loadMoreIfNeeded({bool retry = false}) async {
    if (!mounted ||
        !_scroll.hasClients ||
        !_scroll.position.hasContentDimensions) {
      return;
    }
    final provider = context.read<TripProvider>();
    if (provider.isLoadingOrders ||
        provider.isLoadingMoreOrders ||
        (provider.loadMoreOrdersFailed && !retry) ||
        !provider.hasMoreOrders(_pagedStatuses) ||
        _scroll.position.extentAfter > _loadAhead) {
      return;
    }
    await provider.loadMoreOrders(_pagedStatuses);
    // The new page may add nothing to this tab: check again once laid out.
    if (mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadMoreIfNeeded());
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _tabScroll.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_loadMoreIfNeeded);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<TripProvider>().loadOrders();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TripProvider>();
    final socket = context.watch<DriverSocketProvider>();
    final groups = OrderGroups.from(
      provider,
      withStatus: (data) => _withSocketStatus(data, socket),
    );
    // The past jobs split by status: Finished is the completed ones,
    // Rejected the cancelled ones.
    List<OrderEntry> past(String statusKey) => groups.finished
        .where((order) => order.statusKey == statusKey)
        .map(OrderEntry.order)
        .toList();
    final orders = switch (_selectedFilter) {
      'finished' => past('completed'),
      'rejected' => past('cancelled'),
      _ => groups.entries(OrderTab.values.byName(_selectedFilter)),
    };

    // After each change (a page arrived, another tab): fill the screen.
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMoreIfNeeded());
    final hasMore = provider.hasMoreOrders(_pagedStatuses);

    return Scaffold(
      backgroundColor: colorSurface,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: colorSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        // Figma tab-screen header: 26px below the status bar, a 32px block,
        // then 26px before the content (84px in all).
        toolbarHeight: 84,
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppLocalizedText(
              'my_orders'.tr(),
              style: TextStyle(
                fontSize: Fonts.sizeBold,
                fontWeight: FontWeight.w700,
                color: colorregulartext,
              ),
            ),
            const SizedBox(height: 3),
            AppLocalizedText(
              'Your assigned and completed deliveries',
              style: TextStyle(
                color: themed(0xFF777777),
                fontSize: Fonts.sizeRegular,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: provider.loadOrders,
          child: ListView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(25, 0, 25, 16),
            children: [
              SingleChildScrollView(
                key: const PageStorageKey('orders-tabs'),
                controller: _tabScroll,
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (index, filter) in [
                      // Live jobs show under All (and on Home), not in
                      // a tab of their own.
                      for (final tab in OrderTab.values)
                        if (tab != OrderTab.active)
                          (tab.labelKey.tr(), tab.name),
                      ('Cancelled', 'rejected'),
                    ].indexed) ...[
                      if (index > 0) const SizedBox(width: 10),
                      _filter(filter.$1, filter.$2),
                    ],
                  ],
                ),
              ),
              // Figma: 37px from the tabs to the first card, whose own 10px
              // padding follows.
              const SizedBox(height: 37),
              if ((provider.isLoadingOrders ||
                      (hasMore && !provider.loadMoreOrdersFailed)) &&
                  orders.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 80),
                  child: Center(
                    child: CircularProgressIndicator(color: colorsecondary),
                  ),
                )
              else if (orders.isEmpty && !provider.loadMoreOrdersFailed)
                _emptyState(provider.ordersErrorMessage)
              else ...[
                ...orders.asMap().entries.map(
                  (entry) => Padding(
                    padding: EdgeInsets.only(
                      bottom: entry.key == orders.length - 1 ? 0 : 12,
                    ),
                    child: Column(
                      children: [
                        if (entry.value.bid case final bid?)
                          BidCard(bid: bid, addressLines: 1)
                        else
                          _order(entry.value.order!),
                        const SizedBox(height: 12),
                        Divider(
                          height: 1.2,
                          thickness: 1.2,
                          color: themed(0xFFF0F0F0),
                        ),
                      ],
                    ),
                  ),
                ),
                // The 2nd, 3rd… page on its way.
                if (provider.isLoadingMoreOrders)
                  Padding(
                    key: const ValueKey('orders-page-loader'),
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Center(
                      child: SizedBox.square(
                        dimension: 24,
                        child: CircularProgressIndicator(
                          color: colorsecondary,
                          strokeWidth: 2.5,
                        ),
                      ),
                    ),
                  ),
                if (provider.loadMoreOrdersFailed && hasMore)
                  TextButton(
                    onPressed: () => _loadMoreIfNeeded(retry: true),
                    child: const AppLocalizedText('Try Again'),
                  ),
                if (provider.isLoadingOrders) ...[
                  const SizedBox(height: 18),
                  Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: colorsecondary,
                        strokeWidth: 2,
                      ),
                    ),
                  ),
                ],
                if (provider.ordersErrorMessage != null) ...[
                  const SizedBox(height: 14),
                  _inlineError(provider.ordersErrorMessage!),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Map<String, dynamic> _withSocketStatus(
    Map<String, dynamic> trip,
    DriverSocketProvider socket,
  ) {
    final tripId = DriverOrder.textValue(
      trip['tripId'] ?? trip['id'] ?? DriverOrder.mapValue(trip['trip'])['id'],
      '',
    );
    final socketStatus = socket.statusForTrip(tripId);
    return socketStatus == null ? trip : socket.dataForTrip(tripId, trip);
  }

  /// A Figma tab: a 28px pill.
  Widget _filter(String label, String value) {
    final active = _selectedFilter == value;
    final radius = BorderRadius.circular(DesignMetrics.buttonRadius);
    return Builder(
      builder: (tab) => InkWell(
        onTap: () => _select(value, tab),
        borderRadius: radius,
        child: Container(
          height: 28,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            gradient: active
                ? LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [themed(0xFF1648FF), themed(0xFF262AC1)],
                  )
                : null,
            borderRadius: radius,
          ),
          child: AppLocalizedText(
            label,
            style: TextStyle(
              color: active ? colorWhite : themed(0xFF333333),
              fontSize: Fonts.sizeBold,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  Widget _order(DriverOrder order) => order.isActive
      ? OrderActivityCard(
          addressLines: 1,
          offer: TripOfferData(order.data),
          orderId: order.bookingReference,
          status: order.statusLabel,
          onTap: () => _openDetails(order),
          countdownTo: ScheduledStart.isWaiting(order.data)
              ? TripOfferData(order.data).scheduledAt
              : null,
          onCountdownEnd: () => context.read<TripProvider>().loadOrders(),
          step: order.statusKey == 'completed'
              ? 4
              : context.read<DriverSocketProvider>().stepForTrip(
                      order.tripId,
                    ) ??
                    (order.rawStatus == 'reached'
                        ? 3
                        : order.rawStatus == 'in_transit'
                        ? 2
                        : 1),
        )
      : PastOrderCard(order: order, onTap: () => _openDetails(order));

  void _openDetails(DriverOrder order) => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => OrderDetailsScreen(order: order)),
  );
  Widget _emptyState(String? errorMessage) => Padding(
    padding: const EdgeInsets.only(top: 64),
    child: Column(
      children: [
        Icon(
          errorMessage == null
              ? Icons.inventory_2_outlined
              : Icons.error_outline_rounded,
          color: errorMessage == null ? colorRegularSubText : error,
          size: 42,
        ),
        const SizedBox(height: 12),
        AppLocalizedText(
          errorMessage ??
              (_selectedFilter == OrderTab.bids.name
                  ? 'orders_empty_bids'.tr()
                  : 'No trips found'),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: errorMessage == null ? colorRegularSubText : error,
            fontSize: Fonts.sizeRegular,
          ),
        ),
        if (errorMessage != null) ...[
          const SizedBox(height: 12),
          TextButton(
            onPressed: context.read<TripProvider>().loadOrders,
            child: const AppLocalizedText('Try Again'),
          ),
        ],
      ],
    ),
  );

  Widget _inlineError(String message) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: themed(0xFFFFF1F1),
      borderRadius: BorderRadius.circular(8),
    ),
    child: AppLocalizedText(
      message,
      textAlign: TextAlign.center,
      style: TextStyle(color: error, fontSize: Fonts.sizeRegular),
    ),
  );
}
