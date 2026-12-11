import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:movezodriver/core/constants/color_constant.dart';
import 'package:movezodriver/core/constants/common_app_bar.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:movezodriver/core/constants/design_metrics.dart';
import 'package:movezodriver/core/services/api_service.dart';
import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:movezodriver/core/widgets/responsive_body.dart';

import '../../active_search/screens/active_job_search_screen.dart';
import '../../driver/screens/driver_shell_screen.dart';
import 'package:movezodriver/core/services/notification_router.dart';
import '../data/notification_repository.dart';
import '../models/app_notification.dart';
import '../widgets/notification_card.dart';

/// The driver's notifications under the All, Shipment, Wallet, Promotion and
/// Update tabs. Opened from the bell on Home.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, this.repository});

  /// Defaults to the server's inbox.
  final NotificationRepository? repository;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late final NotificationRepository _repository =
      widget.repository ?? ApiNotificationRepository();

  /// The next page loads when this close to the end of the list.
  static const _loadAhead = 300.0;

  final _scroll = ScrollController();

  /// Null until the first load ends.
  List<AppNotification>? _items;

  /// Why the last full load failed: a translation key or the server's words.
  String? _error;
  bool _hasMore = false;
  bool _loadingMore = false;
  bool _loadMoreFailed = false;

  /// The last page asked for.
  int _page = 1;

  /// The server's unread count, across all pages.
  int _unread = 0;
  bool _markingAll = false;

  /// Grows on every full reload, so a late next page is thrown away.
  int _generation = 0;

  /// The selected tab; null is All.
  NotificationType? _tab;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_loadMoreIfNeeded);
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    if (_error != null) setState(() => _error = null);
    try {
      final page = await _repository.notifications();
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = page.items;
        _unread =
            page.unread ?? page.items.where((item) => !item.isRead).length;
        _hasMore = page.hasMore;
        _page = 1;
        _loadingMore = false;
        _loadMoreFailed = false;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = error is ApiException && error.message.isNotEmpty
            ? error.message
            : 'network_error';
        _items = null;
        _hasMore = false;
        _loadingMore = false;
      });
    }
  }

  /// Loads the next page when the end is near, including when a tab's few
  /// rows don't fill the screen. A failed page waits for "Try Again".
  Future<void> _loadMoreIfNeeded({bool retry = false}) async {
    final items = _items;
    if (!mounted || items == null || !_hasMore || _loadingMore) return;
    if (_loadMoreFailed && !retry) return;
    // With nothing listed there is no scrollable end: just load.
    final listed = items.any((item) => _tab == null || item.type == _tab);
    if (listed &&
        (!_scroll.hasClients || _scroll.position.extentAfter > _loadAhead)) {
      return;
    }
    final generation = _generation;
    setState(() {
      _loadingMore = true;
      _loadMoreFailed = false;
    });
    try {
      var number = _page + 1;
      final seen = {for (final item in items) item.id};
      var fresh = <AppNotification>[];
      var more = true;
      while (fresh.isEmpty && more) {
        final page = await _repository.notifications(page: number);
        if (!mounted || generation != _generation) return;
        fresh = [
          for (final item in page.items)
            if (seen.add(item.id)) item,
        ];
        more = page.hasMore;
        // A page with nothing new (rows moved down): look further on.
        if (fresh.isEmpty && more) number++;
      }
      setState(() {
        _items = [..._items!, ...fresh];
        _page = number;
        _hasMore = more;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loadingMore = false;
        _loadMoreFailed = true;
      });
    }
  }

  /// Tapping a notification marks it as read; a bid one also opens My Bids.
  void _open(AppNotification notification) {
    _read(notification);
    if (notification.isBid) {
      Navigator.push<void>(context, ActiveJobSearchScreen.myBidsRoute());
      return;
    }
    // Vehicle, KYC and chat notifications open their own screen over this one.
    final target = NotificationRouter.targetFor(notification.data);
    if (target == NotificationTarget.vehicles ||
        target == NotificationTarget.kyc ||
        target == NotificationTarget.chat) {
      NotificationRouter.open(notification.data);
      return;
    }
    // Any other: the screen it is about (Jobs, Wallet or Home).
    final tab = switch (NotificationRouter.targetFor(notification.data)) {
      NotificationTarget.home => 0,
      NotificationTarget.jobs => 1,
      NotificationTarget.wallet => 2,
      _ => null,
    };
    if (tab == null) return;
    Navigator.pop(context);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => DriverShellScreen.showTab(tab),
    );
  }

  Future<void> _read(AppNotification notification) async {
    if (notification.isRead || notification.id.isEmpty) return;
    _setRead(notification.id, true);
    try {
      await _repository.markRead(notification.id);
    } catch (error) {
      if (mounted) _setRead(notification.id, false);
    }
  }

  Future<void> _readAll() async {
    if (_markingAll) return;
    setState(() => _markingAll = true);
    try {
      await _repository.markAllRead();
      if (mounted) await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: AppLocalizedText('network_error'.tr())),
        );
      }
    }
    if (mounted) setState(() => _markingAll = false);
  }

  void _setRead(String id, bool read) => setState(() {
    final items = _items;
    if (items == null) return;
    _unread = (_unread + (read ? -1 : 1)).clamp(0, 1 << 31);
    _items = [
      for (final item in items) item.id == id ? item.withRead(read) : item,
    ];
  });

  /// Selects a tab and slides the row to bring it to the middle.
  void _select(NotificationType? type, BuildContext tab) {
    setState(() => _tab = type);
    Scrollable.ensureVisible(
      tab,
      alignment: 0.5,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final visible = [
      ...?items?.where((item) => _tab == null || item.type == _tab),
    ];
    // After each change (a page arrived, another tab): fill the screen.
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMoreIfNeeded());
    final loading =
        (items == null && _error == null) ||
        (visible.isEmpty && _hasMore && !_loadMoreFailed);
    return Scaffold(
      backgroundColor: colorSurface,
      appBar: const CommonAppBar(title: 'notifications'),
      body: ResponsiveBody(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(25, 12, 25, 14),
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    // Spread edge to edge when the labels leave room.
                    constraints: BoxConstraints(minWidth: constraints.maxWidth),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _tabButton(null),
                        for (final type in NotificationType.values)
                          _tabButton(type),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (_unread > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 25),
                child: Row(
                  children: [
                    Expanded(
                      child: AppLocalizedText(
                        'notifications_unread_count'.tr(args: ['$_unread']),
                        key: const ValueKey('notifications-unread-count'),
                        translate: false,
                        style: TextStyle(
                          fontSize: Fonts.sizeRegular,
                          color: colorRegularSubText,
                        ),
                      ),
                    ),
                    TextButton(
                      key: const ValueKey('notifications-read-all'),
                      onPressed: _markingAll ? null : _readAll,
                      child: AppLocalizedText(
                        'notifications_mark_all_read'.tr(),
                        translate: false,
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                child: loading
                    ? Center(
                        child: CircularProgressIndicator(color: colorsecondary),
                      )
                    : visible.isEmpty
                    ? _message()
                    : ListView.separated(
                        // Each tab starts at its top.
                        key: ValueKey(_tab),
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(15, 0, 15, 24),
                        // The last row: the next page's loader or retry.
                        itemCount: visible.length + (_hasMore ? 1 : 0),
                        separatorBuilder: (_, _) => Divider(
                          height: 13,
                          thickness: 1.2,
                          indent: 10,
                          endIndent: 10,
                          color: themed(0xFFF0F0F0),
                        ),
                        itemBuilder: (_, index) => index == visible.length
                            ? _nextPage()
                            : NotificationCard(
                                notification: visible[index],
                                onTap: () => _open(visible[index]),
                              ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A 28px pill, as on My Orders.
  Widget _tabButton(NotificationType? type) {
    final active = _tab == type;
    final radius = BorderRadius.circular(DesignMetrics.buttonRadius);
    return Builder(
      builder: (tab) => InkWell(
        key: ValueKey('notifications-tab-${type?.name ?? 'all'}'),
        onTap: () => _select(type, tab),
        borderRadius: radius,
        child: Container(
          height: 28,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12),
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
            (type?.tabKey ?? 'notifications_tab_all').tr(),
            translate: false,
            style: TextStyle(
              color: active ? colorWhite : themed(0xFF333333),
              fontSize: Fonts.sizeRegular,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  Widget _nextPage() => Center(
    child: _loadMoreFailed
        ? TextButton(
            onPressed: () => _loadMoreIfNeeded(retry: true),
            child: AppLocalizedText('try_again'.tr(), translate: false),
          )
        : _loadingMore
        ? Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(
                color: colorsecondary,
                strokeWidth: 2.5,
              ),
            ),
          )
        : const SizedBox(height: 1),
  );

  /// Nothing to list, or a load failed. Scrollable, so it can be pulled to
  /// refresh.
  Widget _message() {
    final problem = _error ?? (_loadMoreFailed ? 'network_error' : null);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(25, 80, 25, 24),
      children: [
        Icon(
          problem == null
              ? Icons.notifications_none
              : Icons.error_outline_rounded,
          size: 42,
          color: problem == null ? colorRegularSubText : error,
        ),
        const SizedBox(height: 12),
        AppLocalizedText(
          (problem ?? 'notifications_empty').tr(),
          translate: false,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: Fonts.sizeRegular,
            color: problem == null ? colorRegularSubText : error,
          ),
        ),
        if (problem != null) ...[
          const SizedBox(height: 12),
          Center(
            child: TextButton(
              onPressed: _error != null
                  ? _load
                  : () => _loadMoreIfNeeded(retry: true),
              child: AppLocalizedText('try_again'.tr(), translate: false),
            ),
          ),
        ],
      ],
    );
  }
}
