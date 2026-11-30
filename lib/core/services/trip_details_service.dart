import '../constants/api_endpoints.dart';
import 'api_service.dart';

/// GET /trips/{id}: one trip with its fare breakdown, vehicle, receiver and
/// timestamps. Null when the response has no data; never ends the session.
Future<Map<String, dynamic>?> fetchTripDetails(String tripId) async {
  final response = await ApiService().getOptional(
    ApiEndpoints.tripDetails(tripId),
  );
  final data = response is Map ? response['data'] : null;
  return data is Map ? Map<String, dynamic>.from(data) : null;
}
