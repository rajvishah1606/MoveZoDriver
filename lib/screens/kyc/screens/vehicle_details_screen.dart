import 'package:flutter/material.dart';

import '../../vehicle/screens/add_vehicle_screen.dart';

/// Sign-up's vehicle step: the step-by-step Add Vehicle flow.
class VehicleDetailsScreen extends StatelessWidget {
  const VehicleDetailsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const AddVehicleScreen(onboarding: true);
}
