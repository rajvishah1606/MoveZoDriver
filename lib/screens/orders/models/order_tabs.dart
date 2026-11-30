import '../../trip_module/provider/trip_provider.dart';
import 'driver_bid.dart';
import 'driver_order.dart';

/// The order tabs on the home screen and My Orders.
enum OrderTab {
  /// Everything below, newest first.
  all('orders_tab_all'),

  /// The driver's own open bids on customer requests.
  bids('orders_tab_bids'),

  /// Accepted scheduled jobs.
  upcoming('orders_tab_upcoming'),

  /// Today's live job (at most one).
  active('orders_tab_active'),

  /// Delivered or cancelled, with earnings.
  finished('orders_tab_finished');

  const OrderTab(this.labelKey);
  final String labelKey;
}

/// A row in a tab: a job or one of the driver's bids.
class OrderEntry {
  const OrderEntry.order(DriverOrder this.order) : bid = null;
  const OrderEntry.bid(DriverBid this.bid) : order = null;

  final DriverOrder? order;
  final DriverBid? bid;

  /// For newest-first ordering.
  DateTime? get at => bid != null ? bid!.placedAt : orderTime(order!);

  static DateTime? orderTime(DriverOrder order) {
    final data = order.data;
    for (final key in const [
      'updatedAt',
      'completedAt',
      'deliveredAt',
      'cancelledAt',
      'scheduledAt',
      'pickupAt',
      'createdAt',
    ]) {
      final date = DateTime.tryParse(data[key]?.toString() ?? '');
      if (date != null) return date.toLocal();
    }
    return null;
  }
}

/// The orders split into the tab definitions.
class OrderGroups {
  const OrderGroups({
    required this.bids,
    required this.upcoming,
    required this.active,
    required this.finished,
  });

  /// Groups [provider]'s lists; [withStatus] overlays live trip status.
  factory OrderGroups.from(
    TripProvider provider, {
    Map<String, dynamic> Function(Map<String, dynamic> data)? withStatus,
  }) {
    final overlay = withStatus ?? (data) => data;
    // A trip the server reports as finished keeps that status: live socket
    // data left over from the trip (e.g. "in_transit") must not override it.
    DriverOrder order(Map<String, dynamic> data, {bool isActive = false}) =>
        DriverOrder.fromJson(
          isFinalStatus(data) ? data : overlay(data),
          isActive: isActive,
        );
    // Today's live job: the current trip, else the newest active load.
    final liveTrip = provider.activeTrip;
    final active = liveTrip != null
        ? [order(liveTrip, isActive: true)]
        : _newestFirst(
            provider.activeOrders.map((data) => order(data, isActive: true)),
          ).take(1).toList();
    // DA-05: one card per trip. A trip in more than one list shows once
    // (active, then upcoming, then finished), and a bid whose load became a
    // job is not shown again as a bid.
    final seen = <String>{};
    final loads = <String>{};
    List<DriverOrder> unique(Iterable<DriverOrder> orders) => [
      for (final item in orders)
        if (seen.add(tripKey(item))) item,
    ];
    final activeUnique = unique(active);
    final upcoming = unique(_newestFirst(provider.upcomingOrders.map(order)));
    final finished = unique(_newestFirst(provider.finishedOrders.map(order)));
    for (final item in [...activeUnique, ...upcoming, ...finished]) {
      final load = loadKey(item);
      if (load.isNotEmpty) loads.add(load);
    }
    final bidIds = <String>{};
    return OrderGroups(
      bids: provider.myBids
          .where(
            (bid) =>
                bid.isOpen &&
                !loads.contains(bid.loadId) &&
                bidIds.add(bid.id.isEmpty ? bid.loadId : bid.id),
          )
          .toList(),
      upcoming: upcoming,
      active: activeUnique,
      finished: finished,
    );
  }

  /// The server reports the trip as completed or cancelled.
  static bool isFinalStatus(Map<String, dynamic> data) {
    final status = (data['tripStatus'] ?? data['status'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    return const {
      'completed',
      'delivered',
      'cancelled',
      'canceled',
      'rejected',
    }.contains(status);
  }

  /// The trip an order is for: its trip id, else its order / load id.
  static String tripKey(DriverOrder order) =>
      order.tripId.isNotEmpty ? 'trip:${order.tripId}' : 'order:${order.id}';

  /// The load an order came from (to match it to a bid).
  static String loadKey(DriverOrder order) {
    final load = order.data['load'];
    return (order.data['loadId'] ?? (load is Map ? load['id'] : null) ?? '')
        .toString();
  }

  final List<DriverBid> bids;
  final List<DriverOrder> upcoming;
  final List<DriverOrder> active;
  final List<DriverOrder> finished;

  bool get isEmpty =>
      bids.isEmpty && upcoming.isEmpty && active.isEmpty && finished.isEmpty;

  /// Rows for [tab]; All combines every group, newest first.
  List<OrderEntry> entries(OrderTab tab) => switch (tab) {
    OrderTab.bids => bids.map(OrderEntry.bid).toList(),
    OrderTab.upcoming => upcoming.map(OrderEntry.order).toList(),
    OrderTab.active => active.map(OrderEntry.order).toList(),
    OrderTab.finished => finished.map(OrderEntry.order).toList(),
    OrderTab.all => [
      ...bids.map(OrderEntry.bid),
      ...active.map(OrderEntry.order),
      ...upcoming.map(OrderEntry.order),
      ...finished.map(OrderEntry.order),
    ]..sort(_byNewest),
  };

  static int _byNewest(OrderEntry a, OrderEntry b) {
    final at = a.at, bt = b.at;
    if (at == null && bt == null) return 0;
    if (at == null) return 1;
    if (bt == null) return -1;
    return bt.compareTo(at);
  }

  static List<DriverOrder> _newestFirst(Iterable<DriverOrder> orders) =>
      (orders.map(OrderEntry.order).toList()..sort(_byNewest))
          .map((entry) => entry.order!)
          .toList();
}
