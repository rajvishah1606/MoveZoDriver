import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movezodriver/core/widgets/movezo_primary_button.dart';
import 'package:movezodriver/core/constants/api_endpoints.dart';
import 'package:movezodriver/core/routes/app_navigator.dart';
import 'package:movezodriver/core/routes/app_pages.dart';
import 'package:movezodriver/core/services/api_service.dart';
import 'package:movezodriver/screens/driver/provider/daily_performance_provider.dart';
import 'package:movezodriver/screens/driver/provider/driver_home_provider.dart';
import 'package:movezodriver/screens/driver/provider/driver_socket_provider.dart';
import 'package:movezodriver/screens/driver/screens/driver_home_screen.dart';
import 'package:movezodriver/screens/driver/widgets/driver_request_overlay.dart';
import 'package:movezodriver/screens/driver/widgets/load_offer_popup.dart';
import 'package:movezodriver/screens/profile/provider/profile_provider.dart';
import 'package:movezodriver/screens/trip_module/provider/trip_provider.dart';
import 'package:movezodriver/screens/trip_module/screens/delivery_earnings_screen.dart';
import 'package:movezodriver/screens/trip_module/screens/pickup_direction_screen.dart';
import 'package:movezodriver/screens/trip_module/screens/post_delivery_payment_screen.dart';
import 'package:movezodriver/screens/trip_module/widgets/upcoming_order_panel.dart';
import 'package:movezodriver/screens/wallet/provider/wallet_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Read at once: the bundle's real file I/O stalls in fake test time.
class _FileLoader extends AssetLoader {
  const _FileLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async =>
      jsonDecode(File('$path/${locale.languageCode}.json').readAsStringSync())
          as Map<String, dynamic>;
}

/// A server with trip 100 in progress and load 9, accepted as trip 200.
class _FakeServer extends ApiService {
  bool willQueue = true;
  bool delivered = false;
  String? queuedStatus;
  final posts = <String>[];

  static const current = <String, dynamic>{
    'tripId': '100',
    'status': 'in_transit',
    'type': 'instant',
    'route': {
      'pickup': {'address': 'A', 'latitude': 21.1, 'longitude': 72.8},
      'drop': {'address': 'B', 'latitude': 21.2, 'longitude': 72.9},
    },
  };

  static const next = <String, dynamic>{
    'loadId': '9',
    'type': 'instant',
    'fare': {'totalAmount': 450},
    'route': {
      'tripDistanceKm': 5.2,
      'pickup': {
        'address': 'Vesu Main Road, Near VR Mall, Surat',
        'distanceFromDriverKm': 1.2,
      },
      'drop': {'address': 'Ring Road, Textile Market, Surat'},
    },
    'offer': {'remainingSeconds': 30},
  };

  @override
  Future<dynamic> get(String url, {bool requiresAuth = false}) async {
    if (url == ApiEndpoints.loadOffer('9')) {
      return {
        'data': {...next, if (willQueue) 'willQueue': true},
      };
    }
    if (url == ApiEndpoints.tripDetails('200')) {
      return {
        'data': {...next, 'tripId': '200', 'status': queuedStatus},
      };
    }
    if (url == ApiEndpoints.activeTrip) {
      if (!delivered) return {'data': current};
      throw ApiException(statusCode: 404, message: 'No active trip');
    }
    return {'data': <dynamic>[]};
  }

  @override
  Future<dynamic> post(
    String url,
    Map<String, dynamic> body, {
    String? token,
    bool requiresAuth = false,
  }) async {
    posts.add(url.replaceFirst(ApiEndpoints.baseUrl, ''));
    if (url == ApiEndpoints.acceptLoad('9')) {
      queuedStatus = 'queued';
      return {
        'data': {'tripId': '200', 'type': 'instant', 'queued': true},
      };
    }
    if (url == ApiEndpoints.cancelTrip('200')) queuedStatus = 'cancelled';
    if (url == ApiEndpoints.completeTrip('100')) delivered = true;
    return {'data': <String, dynamic>{}};
  }
}

void main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  await EasyLocalization.ensureInitialized();

  /// How far north of the current drop the phone says it is.
  var metresFromDrop = 5000.0;
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('flutter.baseflow.com/geolocator'),
        (call) async => call.method == 'getCurrentPosition'
            ? {
                'latitude': 21.2 + metresFromDrop / 111320,
                'longitude': 72.9,
                'accuracy': 10.0,
                'timestamp': DateTime.now().millisecondsSinceEpoch,
              }
            : null,
      );

  late _FakeServer server;
  late TripProvider trips;
  late DriverSocketProvider socket;

  Future<void> pumpApp(WidgetTester tester, {Widget? home}) async {
    SharedPreferences.setMockInitialValues({'access_token': 'token'});
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    server = _FakeServer();
    trips = TripProvider(apiService: server);
    socket = DriverSocketProvider(apiService: server);
    await tester.pumpWidget(
      EasyLocalization(
        supportedLocales: const [Locale('en')],
        path: 'assets/translations',
        assetLoader: const _FileLoader(),
        startLocale: const Locale('en'),
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: trips),
            ChangeNotifierProvider.value(value: socket),
            ChangeNotifierProvider(
              create: (_) => ProfileProvider(apiService: server),
            ),
            ChangeNotifierProvider(
              create: (_) => DailyPerformanceProvider(apiService: server),
            ),
            ChangeNotifierProvider(create: (_) => WalletProvider()),
            ChangeNotifierProvider(
              create: (_) => DriverHomeProvider(apiService: server),
            ),
          ],
          child: Builder(
            builder: (context) => DriverRequestOverlay(
              startRing: (_) async {},
              stopRing: () async {},
              child: MaterialApp(
                navigatorKey: AppNavigator.navigatorKey,
                locale: context.locale,
                supportedLocales: context.supportedLocales,
                localizationsDelegates: context.localizationDelegates,
                routes: {
                  Routes.driverHome: (_) => const Scaffold(body: Text('HOME')),
                  Routes.driverWallet: (_) =>
                      const Scaffold(body: Text('WALLET')),
                },
                home:
                    home ??
                    Builder(
                      builder: (context) => Scaffold(
                        body: TextButton(
                          onPressed: () => showUpcomingOrder(context),
                          child: const Text('MENU'),
                        ),
                      ),
                    ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    await trips.loadOrders();
    await tester.pump();
  }

  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> acceptNext(WidgetTester tester) async {
    socket.handlePushOffer({'loadId': '9'});
    await frames(tester);
    await tester.tap(find.text('Accept Job'));
    await frames(tester);
  }

  testWidgets('mid-trip, a request the server queues pops up and is queued', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(trips.activeTrip?['tripId'], '100');
    await acceptNext(tester);

    expect(server.posts, contains('/loads/9/accept'));
    expect(trips.nextTrip?['tripId'], '200');
    expect(trips.nextTripQueued, isTrue);
    expect(trips.activeTrip?['tripId'], '100');
    expect(find.text('MENU'), findsOneWidget);
    expect(find.byType(PickupDirectionScreen), findsNothing);
  });

  for (final (metres, shown) in [(1500.0, false), (700.0, true)]) {
    testWidgets('without the server flag, $metres m from the drop: $shown', (
      tester,
    ) async {
      await pumpApp(tester);
      server.willQueue = false;
      metresFromDrop = metres;
      addTearDown(() => metresFromDrop = 5000);
      socket.handlePushOffer({'loadId': '9'});
      await frames(tester);
      expect(
        find.byType(LoadOfferPopup),
        shown ? findsOneWidget : findsNothing,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 11));
    });
  }

  testWidgets('the panel shows the queued order and cancels only that one', (
    tester,
  ) async {
    await pumpApp(tester);
    await acceptNext(tester);
    await tester.tap(find.text('MENU'));
    await frames(tester);

    expect(find.text('Upcoming Order'), findsOneWidget);
    expect(find.text('Total 6.4 km'), findsOneWidget);
    expect(find.text('₹450'), findsOneWidget);
    expect(find.text('Pickup (1.2 km)'), findsOneWidget);
    expect(find.text('Drop-off (5.2 km)'), findsOneWidget);
    expect(find.text('Free cancellation • No penalty'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Cancel order'));
    await frames(tester);
    await tester.tap(find.text('Cancel queued trip'));
    await frames(tester);

    expect(server.posts, contains('/trips/200/cancel'));
    expect(server.posts, isNot(contains('/trips/100/cancel')));
    expect(trips.nextTrip, isNull);
    expect(trips.activeTrip?['tripId'], '100');
    expect(find.byType(UpcomingOrderPanel), findsNothing);
  });

  testWidgets('with nothing queued the panel says so and back closes it', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('MENU'));
    await frames(tester);
    expect(find.text('No upcoming order'), findsOneWidget);
    expect(find.text('Cancel order'), findsNothing);
    await tester.binding.handlePopRoute();
    await frames(tester);
    expect(find.byType(UpcomingOrderPanel), findsNothing);
  });

  testWidgets('cash received: the queued order opens, not the wallet', (
    tester,
  ) async {
    var wallet = 0;
    await pumpApp(
      tester,
      home: PostDeliveryPaymentScreen(
        tripId: '100',
        offerData: _FakeServer.current,
        locked: true,
        loadTripDetails: (_) async => null,
        markReceived: (_) async {},
        onReceived: () => wallet++,
      ),
    );
    await acceptNext(tester);
    await trips.completeTrip('100');
    expect(trips.finishingTrip, isTrue);

    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('payment-footer')),
        matching: find.byType(MovezoPrimaryButton),
      ),
    );
    await frames(tester);
    await tester.tap(find.text('pay_ask_yes'.tr()));
    await tester.pump(PostDeliveryPaymentScreen.redirectDelay);
    await frames(tester);

    expect(wallet, 0);
    expect(find.byType(PickupDirectionScreen), findsOneWidget);
    expect(trips.nextTrip, isNull);
    expect(trips.finishingTrip, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('prepaid: leaving the earnings screen opens the queued order', (
    tester,
  ) async {
    await pumpApp(
      tester,
      home: const DeliveryEarningsScreen(
        tripId: '100',
        offerData: _FakeServer.current,
      ),
    );
    await acceptNext(tester);
    await trips.completeTrip('100');
    await tester.tap(find.byKey(const ValueKey('delivery-earnings-home')));
    await frames(tester);
    expect(find.byType(PickupDirectionScreen), findsOneWidget);
    expect(find.text('WALLET'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('with nothing queued the earnings screen opens the wallet', (
    tester,
  ) async {
    await pumpApp(
      tester,
      home: const DeliveryEarningsScreen(
        tripId: '100',
        offerData: _FakeServer.current,
      ),
    );
    await tester.tap(find.byKey(const ValueKey('delivery-earnings-home')));
    await frames(tester);
    expect(find.text('WALLET'), findsOneWidget);
  });

  testWidgets('the server starting it early never covers the open screen', (
    tester,
  ) async {
    await pumpApp(tester, home: const Scaffold(body: DriverHomeScreen()));
    final navigator = AppNavigator.navigatorKey.currentState!;
    // Home reopens the live trip; the delivery then closes it, as in the app.
    await frames(tester);
    navigator.pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => const DeliveryEarningsScreen(
          tripId: '100',
          offerData: _FakeServer.current,
        ),
      ),
      (route) => route.isFirst,
    );
    await frames(tester);
    await acceptNext(tester);
    await trips.completeTrip('100');
    server.queuedStatus = 'assigned';
    socket.nextActivated.value = '200';
    await frames(tester);
    expect(find.byType(DeliveryEarningsScreen), findsOneWidget);
    expect(find.byType(PickupDirectionScreen), findsNothing);

    // Even the phone's back button leads to the queued order.
    navigator.pop();
    await frames(tester);
    expect(find.byType(PickupDirectionScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}
