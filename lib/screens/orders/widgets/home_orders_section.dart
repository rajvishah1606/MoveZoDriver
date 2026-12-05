import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:flutter/material.dart';
import 'package:movezodriver/core/constants/design_metrics.dart';
import 'package:movezodriver/core/theme/app_palette.dart';
import 'package:provider/provider.dart';
import '../../trip_module/provider/trip_provider.dart';
import '../../trip_module/models/trip_offer_data.dart';
import '../../trip_module/models/scheduled_start.dart';
import '../../driver/provider/driver_socket_provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../models/driver_order.dart';
import '../models/order_tabs.dart';
import '../screens/order_activity_card.dart';
import '../screens/order_navigation.dart';
import '../screens/driver_orders_screen.dart';
import '../../active_search/screens/active_job_search_screen.dart';
import 'bid_card.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:movezodriver/core/widgets/movezo_primary_button.dart';

class HomeOrdersSection extends StatefulWidget {
  const HomeOrdersSection({super.key, this.onSeeAll});

  final VoidCallback? onSeeAll;

  @override
  State<HomeOrdersSection> createState() => _HomeOrdersSectionState();
}

class _HomeOrdersSectionState extends State<HomeOrdersSection> {
  /// The driver's open bids and jobs; All stays on My Orders.
  static const _tabs = [
    OrderTab.bids,
    OrderTab.upcoming,
    OrderTab.active,
    OrderTab.finished,
  ];

  /// Null until the driver picks a tab: then the live job's tab opens
  /// first, else upcoming jobs, bids or finished jobs, whichever has any.
  OrderTab? _picked;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TripProvider>();
    final socket = context.watch<DriverSocketProvider?>();
    Map<String, dynamic> withSocket(Map<String, dynamic> data) {
      final id = (data['tripId'] ?? data['id'])?.toString() ?? '';
      return socket?.dataForTrip(id, data) ?? data;
    }

    final groups = OrderGroups.from(provider, withStatus: withSocket);
    // New accounts and accounts without orders must not see sample content.
    if (_tabs.every((tab) => groups.entries(tab).isEmpty)) {
      return const SizedBox.shrink();
    }
    final tab =
        _picked ??
        const [
          OrderTab.active,
          OrderTab.upcoming,
          OrderTab.bids,
          OrderTab.finished,
        ].firstWhere((tab) => groups.entries(tab).isNotEmpty);
    final selected = _tabs.indexOf(tab);
    final visible = groups.entries(tab);
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Container(
        // Figma Activity Box: the tabs start 20px from the top, and the cards
        // and the View All button are 10px in from the box edge (so a card's
        // content is 20px in).
        padding: const EdgeInsets.fromLTRB(10, 20, 10, 10),
        decoration: BoxDecoration(
          color: colorSurface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            // Figma tabs: 28px pills with 10px between them.
            Row(
              children: [
                for (var index = 0; index < _tabs.length; index++) ...[
                  if (index > 0) const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      key: ValueKey('home-orders-tab-${_tabs[index].name}'),
                      onTap: () => setState(() => _picked = _tabs[index]),
                      borderRadius: BorderRadius.circular(
                        DesignMetrics.buttonRadius,
                      ),
                      child: Container(
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: index == selected ? orderBlue : null,
                          borderRadius: BorderRadius.circular(
                            DesignMetrics.buttonRadius,
                          ),
                        ),
                        child: AppLocalizedText(
                          _tabs[index].labelKey.tr(),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: Fonts.sizeRegular - 1.5,
                            fontWeight: FontWeight.w600,
                            color: index == selected
                                ? Colors.white
                                : themed(0xFF222222),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            // Figma: 37px from the tabs to the first card (whose own 10px
            // padding follows).
            const SizedBox(height: 37),
            if (visible.isEmpty)
              Padding(
                padding: EdgeInsets.all(20),
                child: AppLocalizedText(
                  'orders_empty_${tab.name}'.tr(),
                  style: TextStyle(
                    color: themed(0xFF777777),
                    fontSize: Fonts.sizeRegular,
                  ),
                ),
              ),
            // Figma shows three cards, a 1.2px line with ~11px above and
            // below between them (on top of the cards' own 10px padding).
            for (final (index, entry) in visible.take(3).indexed) ...[
              if (index > 0)
                Divider(height: 24, thickness: 1.2, color: themed(0xFFF0F0F0)),
              if (entry.bid case final bid?)
                BidCard(bid: bid, addressLines: 1)
              else
                orderCard(
                  context,
                  entry.order!,
                  finished: groups.finished.contains(entry.order),
                  upcoming: tab == OrderTab.upcoming,
                ),
            ],
            // Figma: 29px under the last card (past its 10px padding), then
            // a full-width 45px View All button.
            SizedBox(height: visible.isEmpty ? 10 : 29),
            MovezoPrimaryButton(
              key: const ValueKey('home-orders-see-all'),
              label: 'view_all'.tr(),
              icon: null,
              // All of the bids are on the Job Board's My Bids tab; jobs
              // are on My Orders.
              onPressed: tab == OrderTab.bids
                  ? () => Navigator.push<void>(
                      context,
                      ActiveJobSearchScreen.myBidsRoute(),
                    )
                  : widget.onSeeAll ??
                        () => Navigator.push<void>(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => const DriverOrdersScreen(),
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A job row; finished jobs show their earnings (or that they were
/// cancelled).
Widget orderCard(
  BuildContext context,
  DriverOrder order, {
  required bool finished,
  bool upcoming = false,
}) => OrderActivityCard(
  offer: TripOfferData(order.data),
  // The booking reference ("ORD-458921"), as My Orders shows it.
  orderId: order.bookingReference == '—' ? order.id : order.bookingReference,
  status: order.statusLabel,
  step: order.statusKey == 'completed'
      ? 4
      : order.rawStatus == 'reached'
      ? 3
      : order.rawStatus == 'in_transit'
      ? 2
      : 1,
  // A cancelled job shows an amount only if something was earned (e.g. a
  // cancellation fee).
  earnings: !finished
      ? null
      : order.statusKey == 'cancelled' &&
            const {'₹0', '—'}.contains(order.amount)
      ? ''
      : order.amount,
  cancelled: finished && order.statusKey == 'cancelled',
  onTap: () => resumeOrderTrip(context, order),
  countdownTo: upcoming ? _countdownTarget(order) : null,
  onCountdownEnd: () => context.read<TripProvider>().loadOrders(),
);

/// The pickup time of an upcoming job still waiting to start.
DateTime? _countdownTarget(DriverOrder order) =>
    ScheduledStart.isWaiting(order.data)
    ? TripOfferData(order.data).scheduledAt
    : null;
