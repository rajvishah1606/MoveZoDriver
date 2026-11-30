part of 'trip_components.dart';

class TripCrewCard extends StatelessWidget {
  const TripCrewCard({super.key, required this.offer});

  final TripOfferData offer;

  @override
  Widget build(BuildContext context) {
    if (offer.crewMembers.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: AppLocalizedText(
                'Crew Details',
                style: TextStyle(
                  fontFamily: Fonts.satoshiBold,
                  color: colorregulartext,
                  fontSize: Fonts.sizeRegular,
                ),
              ),
            ),
            InkWell(
              onTap: () => showCrewDetailsSheet(context, offer),
              child: AppLocalizedText(
                'crew_view_all'.tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeRegular - 1,
                  fontWeight: FontWeight.w700,
                  color: colorsecondary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: colorSurface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colorAppBarButtonBorder),
          ),
          child: Column(
            children: offer.crewMembers.asMap().entries.map((entry) {
              final member = entry.value;
              final name =
                  member['fullName']?.toString() ??
                  member['name']?.toString() ??
                  'Crew member ${entry.key + 1}';
              final phone =
                  member['phone']?.toString() ??
                  member['mobileNumber']?.toString() ??
                  '';
              return Padding(
                padding: EdgeInsets.only(
                  bottom: entry.key == offer.crewMembers.length - 1 ? 0 : 10,
                ),
                child: _ContactRow(
                  icon: Icons.groups_2_outlined,
                  label: 'Crew member ${entry.key + 1}',
                  name: name,
                  phone: phone,
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}
