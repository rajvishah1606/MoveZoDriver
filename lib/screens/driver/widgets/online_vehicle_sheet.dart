import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/constants/common_images.dart';
import '../../../core/widgets/app_icon.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../vehicle/provider/vehicle_provider.dart';
import '../../vehicle/vehicle_expiry.dart';
import '../../vehicle/vehicle_image.dart';

/// Whether [vehicle] can take new jobs: verified, with nothing expired.
bool canDriveVehicle(Map<String, dynamic> vehicle) =>
    !VehicleProvider.isAwaitingVerification(vehicle) &&
    const {
      VehicleExpiryState.active,
      VehicleExpiryState.expiring,
    }.contains(VehicleExpiry.of(vehicle).state);

/// Asks which of the driver's vehicles they are going online with. Pops its
/// id, or null when dismissed.
Future<String?> showOnlineVehicleSheet(
  BuildContext context, {
  required VehicleProvider garage,
  String? selectedId,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: colorSurface,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
  ),
  builder: (context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppLocalizedText(
            'online_vehicle_title'.tr(),
            style: TextStyle(
              fontSize: Fonts.sizeBold + 2,
              fontWeight: FontWeight.w700,
              color: colorregulartext,
            ),
          ),
          const SizedBox(height: 10),
          for (final vehicle in garage.vehicles)
            _VehicleOption(
              vehicle: vehicle,
              className: garage.vehicleClassName(
                vehicle['vehicleClass']?.toString() ?? '',
              ),
              selected: vehicle['id']?.toString() == selectedId,
            ),
        ],
      ),
    ),
  ),
);

class _VehicleOption extends StatelessWidget {
  const _VehicleOption({
    required this.vehicle,
    required this.className,
    required this.selected,
  });
  final Map<String, dynamic> vehicle;
  final String className;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final usable = canDriveVehicle(vehicle);
    final number = vehicle['registrationNumber']?.toString() ?? '';
    final image = vehicleImageFor(
      '$className ${vehicle['vehicleClass'] ?? ''}',
      subType: vehicle['vehicleSubType']?.toString() ?? '',
    );
    final icon = AppIcon(
      CommonImages.tabler_truck,
      color: usable ? colorsecondary : colorRegularSubText,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        key: ValueKey('online-vehicle-${vehicle['id']}'),
        enabled: usable,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: selected && usable ? colorsecondary : themed(0xFFE7E7E7),
          ),
        ),
        leading: SizedBox(
          width: 52,
          height: 40,
          child: image == null
              ? Center(child: icon)
              : Opacity(
                  opacity: usable ? 1 : .4,
                  child: Image.asset(
                    image,
                    key: ValueKey('online-vehicle-image-${vehicle['id']}'),
                    fit: BoxFit.contain,
                  ),
                ),
        ),
        title: AppLocalizedText(
          // A bicycle has no registration number.
          number.isEmpty ? className : number,
          translate: false,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: usable ? colorregulartext : colorRegularSubText,
          ),
        ),
        subtitle: AppLocalizedText(
          usable ? className : '$className · ${'online_vehicle_blocked'.tr()}',
          translate: false,
        ),
        trailing: selected && usable
            ? Icon(Icons.check_circle_rounded, color: colorsecondary)
            : null,
        onTap: () => Navigator.pop(context, vehicle['id']?.toString()),
      ),
    );
  }
}
