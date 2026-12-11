import '../../core/constants/common_images.dart';
import '../../core/utils/vehicle_type_label.dart';

/// The picture for a vehicle, from its class code or name: a bike or scooter
/// for two wheelers, a 3 wheeler or a truck. Null when the type is unknown.
/// [subType] (`bike` / `scooter`), when saved, decides between the two.
String? vehicleImageFor(String text, {String subType = ''}) =>
    switch (vehicleTypeKey(text)) {
      'vehicle_type_two_wheeler' =>
        (subType.isNotEmpty
                ? subType == 'scooter'
                : text.toLowerCase().contains('scooter'))
            ? CommonImages.scooter
            : CommonImages.bike,
      'vehicle_type_three_wheeler' => CommonImages.threeWheeler,
      'vehicle_type_truck' => CommonImages.truck,
      _ => null,
    };
