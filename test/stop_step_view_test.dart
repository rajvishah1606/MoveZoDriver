import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:movezodriver/core/services/road_route_service.dart';
import 'package:movezodriver/screens/trip_module/models/trip_offer_data.dart';
import 'package:movezodriver/screens/trip_module/provider/trip_provider.dart';
import 'package:movezodriver/screens/trip_module/widgets/stop_step_view.dart';
import 'package:movezodriver/screens/trip_module/widgets/trip_components.dart';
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

const _trip = <String, dynamic>{
  'tripId': '1',
  'status': 'in_transit',
  'customer': {'name': 'Customer One'},
  'route': {
    'pickup': {'address': 'Warehouse, Ahmedabad', 'lat': 23.0, 'lng': 72.5},
    'drop': {
      'address': 'Final Road',
      'lat': 23.3,
      'lng': 72.8,
      'receiverName': 'Amit',
    },
  },
  'stops': [
    {
      'id': '11',
      'action': 'drop',
      'status': 'completed',
      'address': 'First Lane',
      'contactName': 'Done Person',
      'lat': 23.05,
      'lng': 72.55,
      'completedAt': '2026-12-13T08:40:00',
    },
    {
      'id': '12',
      'action': 'pickup',
      'status': 'pending',
      'address': 'Second Lane',
      'contactName': 'Mahesh',
      'contactNumber': '9000000001',
      'stopInstructions': 'Handle gently',
      'lat': 23.1,
      'lng': 72.6,
    },
    {
      'id': '13',
      'action': 'drop',
      'status': 'pending',
      'address': 'Third Lane',
      'contactName': 'Priya',
      'lat': 23.2,
      'lng': 72.7,
    },
  ],
};

Position _position() => Position(
  latitude: 23.07,
  longitude: 72.57,
  timestamp: DateTime(2026, 12, 13),
  accuracy: 8,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

void main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  await EasyLocalization.ensureInitialized();

  test('a stop reads the customer app contact number and finish time', () {
    final stops = TripOfferData(_trip).deliveryStops;
    expect(stops[1].receiverPhone, '9000000001');
    expect(stops[1].instructions, 'Handle gently');
    expect(stops[0].completedAt, DateTime(2026, 12, 13, 8, 40));
  });

  Future<void> pumpStop(
    WidgetTester tester, {
    Map<String, dynamic> trip = _trip,
    required Stream<Position> Function() positions,
  }) async {
    tester.view.physicalSize = const Size(402, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    RoadRouteService.clearCache();
    // Every leg is 2 km and 5 minutes.
    RoadRouteService.fetcher = (LatLng source, LatLng destination) async =>
        RoadRouteResult(
          points: [source, destination],
          distanceMeters: source == destination ? 0 : 2000,
          durationSeconds: source == destination ? 0 : 300,
        );
    TripMapPanel.debugRenderer = (_) => const SizedBox.expand();
    addTearDown(() {
      RoadRouteService.fetcher = null;
      TripMapPanel.debugRenderer = null;
    });

    final stops = TripOfferData(trip).deliveryStops;
    await tester.pumpWidget(
      EasyLocalization(
        supportedLocales: const [Locale('en')],
        path: 'assets/translations',
        fallbackLocale: const Locale('en'),
        assetLoader: const _FileLoader(),
        child: ChangeNotifierProvider(
          create: (_) => TripProvider(),
          child: Builder(
            builder: (context) => MaterialApp(
              locale: context.locale,
              supportedLocales: context.supportedLocales,
              localizationsDelegates: context.localizationDelegates,
              home: StopStepView(
                tripId: '1',
                tripData: trip,
                stops: stops,
                stop: stops[1],
                positions: positions,
              ),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('a stop is shown on the route timeline', (tester) async {
    await pumpStop(tester, positions: () => Stream.value(_position()));

    expect(find.text('Direction to Pick-up'), findsOneWidget);
    expect(find.text('Pickup • Warehouse'), findsOneWidget);
    expect(find.text('Stop 1 • Done Person'), findsOneWidget);
    expect(find.text('Completed at 08:40 AM'), findsOneWidget);
    expect(find.text('Mahesh'), findsOneWidget);
    expect(find.text('Stop 3 • Priya'), findsOneWidget);
    expect(find.text('Drop • Amit'), findsOneWidget);
    expect(find.text('Handle gently'), findsOneWidget);
    expect(find.text('Share Tracking'), findsOneWidget);
    // Stop 3 and the drop are left; this leg and two more, 2 km each.
    expect(find.text('Remaining: 2 Stops • 6.0 km left'), findsOneWidget);
    expect(find.text('5 min left'), findsOneWidget);
    // The main action sits above "Can't Reach Customer".
    expect(
      tester.getTopLeft(find.text('I Have Arrived at Pickup')).dy,
      lessThan(tester.getTopLeft(find.text("Can't Reach Customer")).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('no distance before a GPS fix; skipped is not completed', (
    tester,
  ) async {
    final stops = [
      for (final stop in _trip['stops'] as List) {...stop as Map},
    ];
    stops[0]['status'] = 'skipped';
    stops[1].remove('contactNumber');
    await pumpStop(
      tester,
      trip: {..._trip, 'stops': stops},
      positions: () => const Stream.empty(),
    );

    expect(find.textContaining('KM'), findsNothing);
    expect(find.text('Remaining: 2 Stops'), findsOneWidget);
    expect(find.text('Skipped'), findsOneWidget);
    // Only the pickup is completed.
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Call and chat reach the customer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a stop without a name keeps its number', (tester) async {
    final stops = [
      for (final stop in _trip['stops'] as List) {...stop as Map},
    ];
    stops[1].remove('contactName');
    await pumpStop(
      tester,
      trip: {..._trip, 'stops': stops},
      positions: () => Stream.value(_position()),
    );

    expect(find.text('Stop 2'), findsOneWidget);
    expect(find.text('Stop 0'), findsNothing);
  });
}
