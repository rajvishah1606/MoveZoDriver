import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movezodriver/core/services/api_service.dart';
import 'package:movezodriver/core/services/shared_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _signIn(String id) => AppPreferences.saveSession(
  accessToken: 'a-$id',
  refreshToken: 'r-$id',
  user: {'id': id},
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('an expired session keeps the trip step for the same partner', () async {
    await _signIn('driver-1');
    await AppPreferences.setTripProgress('trip-9', 'pickup_verified');

    await AppPreferences.clearSession(keepTripState: true);
    expect(await AppPreferences.getAccessToken(), isNull);
    expect(await AppPreferences.getTripProgress('trip-9'), 'pickup_verified');

    await _signIn('driver-1');
    expect(await AppPreferences.getTripProgress('trip-9'), 'pickup_verified');
  });

  test('another partner signing in drops the kept trip step', () async {
    await _signIn('driver-1');
    await AppPreferences.setTripProgress('trip-9', 'pickup_verified');
    await AppPreferences.clearSession(keepTripState: true);

    await _signIn('driver-2');
    expect(await AppPreferences.getTripProgress('trip-9'), isNull);
  });

  test('logging out clears the trip step', () async {
    await _signIn('driver-1');
    await AppPreferences.setTripProgress('trip-9', 'pickup_verified');

    await AppPreferences.clearSession();
    expect(await AppPreferences.getTripProgress('trip-9'), isNull);
  });

  test(
    'a stalled request ends with a readable timeout error',
    () async {
      final never = Completer<http.Response>();
      final service = ApiService(client: MockClient((_) => never.future));
      final error = await service
          .get('https://example.test/api/v3/trips/active')
          .then<Object?>((_) => null, onError: (Object e) => e)
          .timeout(ApiService.requestTimeout + const Duration(seconds: 5));
      expect(error, isA<ApiException>());
      expect((error as ApiException).statusCode, 408);
    },
    timeout: const Timeout(Duration(seconds: 60)),
  );
}
