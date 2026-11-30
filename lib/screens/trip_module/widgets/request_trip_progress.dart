part of 'trip_components.dart';

class RequestTripProgress extends StatelessWidget {
  const RequestTripProgress({super.key, required this.status});
  final String? status;

  int get step {
    switch (status?.trim().toLowerCase()) {
      case 'completed':
      case 'delivered':
        return 3;
      case 'in_transit':
      case 'started':
      case 'on_trip':
      case 'reached':
      case 'arrived_at_drop':
      case 'reached_destination':
      case 'at_stop':
      case 'at_drop':
        return 2;
      case 'assigned':
      case 'arriving':
      case 'arriving_pickup':
      case 'picked_up':
      case 'accepted':
      case 'scheduled':
      case 'arrived':
      case 'at_pickup':
      case 'loading':
        return 1;
      case 'booked':
      case 'created':
      case 'confirmed':
      case 'pending':
        return 0;
      default:
        return -1;
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      TripStatusTrack(step: step, lastStep: 3),
      const SizedBox(height: 8),
      TripStepLabels(
        labels: const ['Booked', 'Assigned', 'In Transit', 'Delivered'],
        step: step,
      ),
    ],
  );
}
