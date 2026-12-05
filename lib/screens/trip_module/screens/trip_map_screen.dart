import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../models/trip_offer_data.dart';
import '../widgets/trip_components.dart';

/// A larger view of the ongoing trip's map: the driver's live position, the
/// route and the destination. It reuses [TripMapPanel], which already asks
/// for location permission, follows the GPS, re-routes before pickup and
/// shows a notice when GPS or the network is unavailable. Background
/// tracking stays with the driver home provider; this page only reads the
/// phone's position while it is open, so closing it changes nothing.
class TripMapScreen extends StatelessWidget {
  const TripMapScreen({
    super.key,
    required this.title,
    required this.distance,
    this.eta = '—',
    this.source,
    this.destination,
    this.routePoints = const [],
    this.navigateToPickup = false,
  });

  final String title;
  final String distance;
  final String eta;
  final TripGeoPoint? source;
  final TripGeoPoint? destination;
  final List<TripGeoPoint> routePoints;
  final bool navigateToPickup;

  /// Opens the map on top of the trip screen.
  static Future<void> open(
    BuildContext context, {
    required String title,
    required String distance,
    String eta = '—',
    TripGeoPoint? source,
    TripGeoPoint? destination,
    List<TripGeoPoint> routePoints = const [],
    bool navigateToPickup = false,
  }) => Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => TripMapScreen(
        title: title,
        distance: distance,
        eta: eta,
        source: source,
        destination: destination,
        routePoints: routePoints,
        navigateToPickup: navigateToPickup,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: colorbackground,
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(25, 4, 25, 18),
        children: [
          TripPageHeader(
            title: title,
            subtitle: 'Your live location',
            onBack: () => Navigator.maybePop(context),
          ),
          const SizedBox(height: 8),
          TripMapPanel(
            showDriver: true,
            navigateToPickup: navigateToPickup,
            distance: distance,
            eta: eta,
            source: source,
            destination: destination,
            routePoints: routePoints,
          ),
        ],
      ),
    ),
  );
}
