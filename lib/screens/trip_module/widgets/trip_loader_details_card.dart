part of 'trip_components.dart';

class TripLoaderDetailsCard extends StatelessWidget {
  const TripLoaderDetailsCard({super.key, required this.offer});

  final TripOfferData offer;

  @override
  Widget build(BuildContext context) {
    final count = offer.loaderDetails.isEmpty
        ? offer.loaderCount.clamp(1, 4).toInt()
        : offer.loaderDetails.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppLocalizedText(
          'Loader Details',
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
          child: Column(
            children: List.generate(
              count,
              (index) => Padding(
                padding: EdgeInsets.only(bottom: index == count - 1 ? 0 : 10),
                child: _ContactRow(
                  icon: Icons.badge_outlined,
                  label: 'Loader ${index + 1}',
                  name: offer.loaderNameAt(index),
                  phone: offer.loaderPhoneAt(index),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
