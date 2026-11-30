import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../driver/provider/driver_socket_provider.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../trip_module/widgets/trip_components.dart';
import '../../trip_module/widgets/receiver_trip_card.dart';
import '../models/shifting_driver_data.dart';

/// Presentation is shared with instant trips; actions remain shifting-specific.
class ShiftingJobContent extends StatelessWidget {
  const ShiftingJobContent({super.key, required this.item});
  final ShiftingDriverData item;

  void _message(BuildContext context, String text) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: AppLocalizedText(text)));
  }

  Future<void> _epod(BuildContext context) async {
    if (item.tripId == null) {
      _message(context, 'Linked trip unavailable');
      return;
    }
    final shifting = context.read<DriverSocketProvider>().shifting;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(25),
          child: FutureBuilder<Map<String, dynamic>>(
            future: shifting.loadEpod(item),
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const SizedBox(
                  height: 150,
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError)
                return const AppLocalizedText('Unable to load ePOD');
              final data = snapshot.data ?? {};
              final summary =
                  data['deliverySummary'] ?? data['summary'] ?? data;
              final details = summary is Map ? summary : <String, dynamic>{};
              final photos = details['photos'];
              final urls = photos is List
                  ? photos
                        .whereType<Map>()
                        .map((photo) => photo['url']?.toString() ?? '')
                        .where((url) => url.isNotEmpty)
                        .toList()
                  : <String>[];
              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AppLocalizedText('Delivery Summary'),
                    const SizedBox(height: 12),
                    AppLocalizedText(
                      (details['label'] ?? details['status'] ?? '—').toString(),
                    ),
                    if (urls.isNotEmpty) TripMediaGallery(urls: urls),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final offer = item.details;
    final pickup = item.flowStage == ShiftingFlowStage.pickup;
    final transit = item.flowStage == ShiftingFlowStage.transit;
    final delivery = item.flowStage == ShiftingFlowStage.delivery;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TripPageHeader(
          title: item.screenTitle,
          subtitle: item.flowStage == ShiftingFlowStage.completed
              ? 'Delivered'
              : 'Shipment in Progress',
        ),
        const SizedBox(height: 12),
        if (pickup || transit) ...[
          TripMapPanel(
            key: ValueKey('${item.key}:${item.flowStage.name}:map'),
            navigateToPickup: pickup,
            distance: offer.distance,
            source: offer.pickupPoint,
            destination: offer.dropPoint,
            routePoints: offer.routePoints,
          ),
          const SizedBox(height: 12),
        ],
        // Never pass a shifting booking ID into standalone call/chat APIs.
        if (delivery || item.flowStage == ShiftingFlowStage.completed)
          ReceiverTripCard(
            offer: offer,
            tripId: item.tripId,
            currentStep: item.progressStep,
            statusLabel: item.statusLabel,
          )
        else if (pickup)
          PickupCustomerCard(
            offer: offer,
            tripId: item.tripId,
            statusLabel: item.statusLabel,
          )
        else
          ShipmentProgressCard(
            offer: offer,
            tripId: item.tripId,
            currentStep: item.progressStep,
            statusLabel: item.statusLabel,
          ),
        const SizedBox(height: 14),
        if (pickup) ...[
          TripInstructionCard(text: offer.instructions),
          // Waiting time only once the driver has arrived at the pickup.
          if (const {'arrived', 'at_pickup'}.contains(item.status)) ...[
            const SizedBox(height: 14),
            PickupWaitingCard(
              key: ValueKey('${item.key}:waiting'),
              arrivedAt: offer.pickupArrivedAt,
              tripId: item.tripId,
            ),
          ],
        ],
        if (transit || delivery) TripReceiverDetails(offer: offer),
        if (item.flowStage == ShiftingFlowStage.loading) ...[
          TripInstructionCard(text: offer.instructions),
          if (offer.mediaUrls.isNotEmpty) ...[
            const SizedBox(height: 14),
            TripMediaGallery(urls: offer.mediaUrls),
          ],
        ],
        if (item.flowStage == ShiftingFlowStage.unknown)
          AppLocalizedText(item.statusLabel, translate: false),
        const SizedBox(height: 14),
        TripSupportActions(
          tripId: item.tripId,
          showProof: true,
          onProofTap: () => _epod(context),
        ),
      ],
    );
  }
}
