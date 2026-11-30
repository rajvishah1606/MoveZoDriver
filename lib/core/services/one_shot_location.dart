import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// Location settings for every partner-app read and stream.
///
/// On Android the defaults go through Google's fused provider, which opens
/// the "Turn on Location Accuracy" dialog on each request when the partner
/// has that switched off. The arrival check asks every few seconds, so the
/// dialog never went away (QA 30 Nov). Android's own location manager reads
/// GPS directly and never shows that dialog. Partners drive outdoors, where
/// GPS is the better source anyway.
LocationSettings partnerLocationSettings({
  LocationAccuracy accuracy = LocationAccuracy.high,
  Duration? timeLimit,
  int distanceFilter = 0,
}) {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return AndroidSettings(
      accuracy: accuracy,
      timeLimit: timeLimit,
      distanceFilter: distanceFilter,
      forceLocationManager: true,
    );
  }
  return LocationSettings(
    accuracy: accuracy,
    timeLimit: timeLimit,
    distanceFilter: distanceFilter,
  );
}

/// A single "where am I now" read; see [partnerLocationSettings].
LocationSettings oneShotLocationSettings({required Duration timeLimit}) =>
    partnerLocationSettings(timeLimit: timeLimit);
