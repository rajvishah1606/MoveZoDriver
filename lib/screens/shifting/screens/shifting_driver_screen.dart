import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:movezodriver/core/theme/app_palette_scope.dart';
import 'package:provider/provider.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/constants/color_constant.dart';
import '../../trip_module/widgets/trip_components.dart';
import '../widgets/shifting_request_content.dart';
import '../widgets/shifting_job_content.dart';
import '../../trip_module/widgets/trip_swipe_button.dart';
import '../../driver/provider/driver_socket_provider.dart';
import '../../vehicle/provider/vehicle_provider.dart';
import '../models/shifting_driver_data.dart';
import 'package:movezodriver/core/widgets/decline_icon_button.dart';

class ShiftingDriverScreen extends StatelessWidget {
  const ShiftingDriverScreen({super.key, required this.initial});
  final ShiftingDriverData initial;

  Future<void> _accept(BuildContext context, ShiftingDriverData item) async {
    final vehicles = context.read<VehicleProvider>();
    await vehicles.loadVehicles();
    if (!context.mounted) return;
    final eligible = vehicles.vehicles
        .where(
          (vehicle) =>
              vehicle['isActive'] != false &&
              vehicle['id'] != null &&
              vehicle['vehicleClass']?.toString() ==
                  item.raw['vehicleClass']?.toString(),
        )
        .toList();
    if (eligible.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: AppLocalizedText(
            vehicles.errorMessage ?? 'No matching active vehicle',
          ),
        ),
      );
      return;
    }
    final id = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final vehicle in eligible)
              ListTile(
                title: AppLocalizedText(
                  vehicle['registrationNumber']?.toString() ??
                      vehicle['id'].toString(),
                  translate: false,
                ),
                subtitle: AppLocalizedText(vehicle['vehicleClass'].toString()),
                onTap: () => Navigator.pop(context, vehicle['id'].toString()),
              ),
          ],
        ),
      ),
    );
    if (!context.mounted || id == null) return;
    await context.read<DriverSocketProvider>().shifting.accept(item, id);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<DriverSocketProvider>().shifting;
    final current = provider.dataFor(initial.key);
    final item = current ?? initial;
    final isOffer = provider.offers.any((offer) => offer.key == item.key);
    final errorMessage = provider.errorFor(item.home);
    Future<void> decline() async {
      if (await provider.decline(item) && context.mounted) {
        Navigator.pop(context);
      }
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppPaletteScope.overlayStyle,
      child: Scaffold(
        backgroundColor: colorbackground,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(25, 4, 25, 20),
            children: [
              if (isOffer)
                ShiftingRequestContent(item: item, isOffer: true)
              else if (current != null)
                ShiftingJobContent(item: item),
              if (current == null)
                const AppLocalizedText('Request unavailable'),
              if (errorMessage != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: AppLocalizedText(
                    errorMessage,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(25, 10, 25, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Decline (square) before Accept.
                if (isOffer)
                  Row(
                    children: [
                      DeclineIconButton(
                        onPressed: provider.isSubmitting ? null : decline,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TripPrimaryButton(
                          label: 'Accept Job',
                          loading: provider.isSubmitting,
                          onPressed: provider.isSubmitting
                              ? null
                              : () => _accept(context, item),
                          showArrow: true,
                          height: 46,
                          borderRadius: 10,
                        ),
                      ),
                    ],
                  )
                else if (current != null && item.nextStatus != null)
                  TripSwipeButton(
                    label: item.nextActionLabel,
                    loading: provider.isSubmitting,
                    onPressed: provider.isSubmitting
                        ? null
                        : () async {
                            await provider.advance(item);
                          },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
