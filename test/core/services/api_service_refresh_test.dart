import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movezodriver/core/services/api_service.dart';
import 'package:movezodriver/core/services/auth_token_refresher.dart';
import 'package:movezodriver/core/services/shared_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      AppPreferences.accessTokenKey: 'old-access',
      AppPreferences.refreshTokenKey: 'refresh-1',
    });
  });

  test('a 401 refreshes once and resends with the new token', () async {
    final seen = <String>[];
    final client = MockClient((request) async {
      seen.add('${request.url.path} ${request.headers['Authorization']}');
      if (request.url.path.endsWith('/auth/refresh')) {
        return http.Response(
          '{"status":true,"data":{"accessToken":"new-access",'
          '"refreshToken":"refresh-2"}}',
          201,
        );
      }
      return request.headers['Authorization'] == 'Bearer new-access'
          ? http.Response('{"ok":true}', 200)
          : http.Response('{"error":{"message":"Unauthorized"}}', 401);
    });

    final body = await ApiService(
      client: client,
    ).get('https://example.test/api/v3/users/me', requiresAuth: true);

    expect(body, {'ok': true});
    expect(seen, [
      '/api/v3/users/me Bearer old-access',
      '/api/v3/auth/refresh Bearer refresh-1',
      '/api/v3/users/me Bearer new-access',
    ]);
    expect(await AppPreferences.getAccessToken(), 'new-access');
    expect(await AppPreferences.getRefreshToken(), 'refresh-2');
  });

  test('unauthenticated calls never try to refresh', () async {
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      return http.Response('{"error":{"message":"Unauthorized"}}', 401);
    });

    await expectLater(
      ApiService(client: client).patch('https://example.test/api/v3/users/me', {
        'name': 'A',
      }, requiresAuth: false),
      throwsA(isA<ApiException>()),
    );
    expect(calls, 1);
  });

  test('concurrent refreshes share one request', () async {
    var refreshCalls = 0;
    final client = MockClient((request) async {
      refreshCalls++;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      return http.Response('{"accessToken":"a2"}', 200);
    });

    final results = await Future.wait([
      AuthTokenRefresher.refresh(client: client),
      AuthTokenRefresher.refresh(client: client),
    ]);

    expect(results, [true, true]);
    expect(refreshCalls, 1);
    // No new refresh token in the reply keeps the old one.
    expect(await AppPreferences.getRefreshToken(), 'refresh-1');
  });

  test('reads tokens from common envelopes only', () {
    expect(AuthTokenRefresher.tokensFrom({'token': 't'})?.accessToken, 't');
    expect(
      AuthTokenRefresher.tokensFrom({
        'result': {'accessToken': 'a', 'refreshToken': 'r'},
      })?.refreshToken,
      'r',
    );
    expect(AuthTokenRefresher.tokensFrom({'data': {}}), isNull);
    expect(AuthTokenRefresher.tokensFrom('nope'), isNull);
  });
}
