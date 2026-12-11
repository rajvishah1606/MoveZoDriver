import 'dart:io';

import 'package:flutter/services.dart';

import '../../screens/trip_module/models/trip_offer_data.dart';

/// The iOS lock-screen / Dynamic Island card for the trip in progress:
/// "Heading to pickup · Arriving in 5 mins" with a progress bar. Started
/// when a trip becomes active, kept in step with its status and the ETA the
/// tracking feed already computes, and ended with the trip. Does nothing off
/// iOS, before iOS 16.2, or when the driver has turned Live Activities off.
class LiveTripActivity {
  LiveTripActivity._();

  static final instance = LiveTripActivity._();

  static const _channel = MethodChannel('movezo/live_activity');

  static const _beforePickup = {
    'accepted',
    'assigned',
    'confirmed',
    'scheduled',
    'arriving_pickup',
    'arriving',
    'en_route',
    'en_route_to_pickup',
    'arrived',
    'at_pickup',
  };

  String? _tripId;
  String _pickup = '';
  String _drop = '';
  bool _toPickup = true;
  int? _eta;

  /// The largest ETA seen on this leg: the bar fills as the ETA shrinks.
  int _start = 0;
  String _sent = '';

  /// Follows the live trip; null (or a finished one) removes the card.
  Future<void> sync(String? tripId, Map<String, dynamic>? trip) async {
    if (!Platform.isIOS) return;
    if (tripId == null || trip == null) return _end();
    final status = '${trip['status'] ?? trip['tripStatus'] ?? ''}'
        .trim()
        .toLowerCase();
    final toPickup = _beforePickup.contains(status);
    final offer = TripOfferData(trip);
    if (tripId != _tripId || toPickup != _toPickup) {
      _eta = null;
      _start = 0;
      _sent = '';
    }
    _tripId = tripId;
    _toPickup = toPickup;
    _pickup = offer.pickupPlace;
    _drop = offer.dropPlace;
    await _push();
  }

  /// The minutes to the next stop, from the tracking feed.
  Future<void> setEta(int? minutes) async {
    if (!Platform.isIOS || _tripId == null || minutes == null) return;
    _eta = minutes;
    if (minutes > _start) _start = minutes;
    await _push();
  }

  Future<void> _end() async {
    if (_tripId == null) return;
    _tripId = null;
    _eta = null;
    _start = 0;
    _sent = '';
    try {
      await _channel.invokeMethod<bool>('end');
    } catch (_) {}
  }

  Future<void> _push() async {
    final id = _tripId;
    if (id == null) return;
    final eta = _eta;
    final place = _toPickup ? _pickup : _drop;
    final headline = eta == null
        ? (_toPickup ? 'On the way to pickup' : 'On the way to drop')
        : eta <= 1
        ? 'Arriving now'
        : 'Arriving in $eta mins';
    final subtitle = [
      _toPickup ? 'Heading to pickup' : 'Delivering',
      if (place.trim().isNotEmpty && place != '—') place,
    ].join(' • ');
    final progress = eta == null || _start <= 0
        ? 0.0
        : (1 - eta / _start).clamp(0.0, 1.0);
    final key = '$id|$headline|$subtitle|${progress.toStringAsFixed(2)}';
    if (key == _sent) return;
    _sent = key;
    try {
      await _channel.invokeMethod<bool>('upsert', {
        'tripId': id,
        'pickup': _pickup,
        'drop': _drop,
        'headline': headline,
        'subtitle': subtitle,
        'etaMinutes': eta,
        'progress': progress,
      });
    } catch (_) {}
  }
}
