import 'package:flutter_test/flutter_test.dart';
import 'package:movezodriver/core/services/api_service.dart';
import 'package:movezodriver/screens/active_search/models/active_search_job.dart';
import 'package:movezodriver/screens/active_search/provider/active_search_provider.dart';

class _FakeApi extends ApiService {
  _FakeApi(this.row, {this.offerError});

  final Map<String, dynamic> row;
  final ApiException? offerError;
  int offerCalls = 0;

  @override
  Future<dynamic> get(String url, {bool requiresAuth = false}) async => {
    'status': true,
    'data': [row],
  };

  @override
  Future<dynamic> getOptional(String url) async {
    offerCalls++;
    if (offerError case final error?) throw error;
    return {
      'data': {
        'route': {'tripDistanceKm': 4.22},
      },
    };
  }
}

/// A delivery row as the live feed sends it.
Map<String, dynamic> _row([Map<String, dynamic> extra = const {}]) => {
  'id': '505',
  'jobType': 'delivery',
  'searchItemId': 'delivery:505',
  'price': 87,
  'fare': {'amount': 87, 'currency': 'INR', 'unit': 'major'},
  ...extra,
};

Future<ActiveSearchProvider> _loaded(_FakeApi api) async {
  final provider = ActiveSearchProvider(
    apiService: api,
    locate: () async => null,
  );
  await provider.load();
  await pumpEventQueue();
  return provider;
}

void main() {
  test('the price is read from a fare object, a number or paise', () {
    expect(ActiveSearchJob.fromJson(_row()).fare, 87);
    expect(ActiveSearchJob.fromJson({'fare': 140}).fare, 140);
    expect(
      ActiveSearchJob.fromJson({
        'fare': {'amount': 8700, 'unit': 'minor'},
      }).fare,
      87,
    );
  });

  test('the trip distance comes from the offer, asked once', () async {
    final api = _FakeApi(_row());
    final provider = await _loaded(api);
    expect(provider.jobs.single.fare, 87);
    expect(provider.jobs.single.tripDistanceKm, 4.22);

    await provider.load(quiet: true);
    await pumpEventQueue();
    expect(provider.jobs.single.tripDistanceKm, 4.22);
    expect(api.offerCalls, 1);
    provider.dispose();
  });

  test('a job not offered to this driver keeps its price', () async {
    final api = _FakeApi(
      _row(),
      offerError: ApiException(statusCode: 404, message: 'Not found'),
    );
    final provider = await _loaded(api);
    await provider.load(quiet: true);
    await pumpEventQueue();
    expect(provider.jobs.single.fare, 87);
    expect(provider.jobs.single.tripDistanceKm, isNull);
    expect(api.offerCalls, 1);
    provider.dispose();
  });

  test('a shifting request is not asked about', () async {
    final api = _FakeApi(_row({'jobType': 'office_shifting'}));
    final provider = await _loaded(api);
    expect(api.offerCalls, 0);
    provider.dispose();
  });
}
