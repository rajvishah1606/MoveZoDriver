part of 'trip_components.dart';

class TripGateAccessCard extends StatelessWidget {
  const TripGateAccessCard({super.key, required this.offer});

  final TripOfferData offer;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      AppLocalizedText(
        'Gate Access',
        style: TextStyle(
          fontFamily: Fonts.satoshiBold,
          color: colorregulartext,
          fontSize: Fonts.sizeRegular,
        ),
      ),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: colorSurface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colorAppBarButtonBorder),
        ),
        child: _ContactRow(
          icon: Icons.meeting_room_outlined,
          label: 'Site contact',
          name: offer.gateContactName,
          phone: offer.gateContactPhone,
        ),
      ),
    ],
  );
}
