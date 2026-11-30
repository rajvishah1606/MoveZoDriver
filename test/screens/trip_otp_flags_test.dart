import 'package:flutter_test/flutter_test.dart';
import 'package:movezodriver/screens/trip_module/models/trip_offer_data.dart';

void main() {
  test('OTP steps are required unless the trip says false', () {
    expect(TripOfferData(const {}).pickupOtpRequired, isTrue);
    expect(TripOfferData(const {}).deliveryOtpRequired, isTrue);
    expect(
      TripOfferData(const {'pickupOtpRequired': false}).pickupOtpRequired,
      isFalse,
    );
    expect(
      TripOfferData(const {
        'trip': {'deliveryOtpRequired': 'false'},
      }).deliveryOtpRequired,
      isFalse,
    );
    expect(
      TripOfferData(const {'deliveryOtpRequired': true}).deliveryOtpRequired,
      isTrue,
    );
  });
}
