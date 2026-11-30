part of 'trip_components.dart';

class _ContactRow extends StatelessWidget {
  const _ContactRow({
    required this.icon,
    required this.label,
    required this.name,
    required this.phone,
  });

  final IconData icon;
  final String label;
  final String name;
  final String phone;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: iconSurface,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: colorsecondary, size: 17),
      ),
      const SizedBox(width: 9),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppLocalizedText(
              label,
              style: TextStyle(
                fontFamily: Fonts.satoshiRegular,
                color: colorRegularSubText,
                fontSize: Fonts.sizeRegular,
              ),
            ),
            AppLocalizedText(
              name,
              translate: false,
              style: TextStyle(
                fontFamily: Fonts.satoshiMedium,
                color: colorregulartext,
                fontSize: Fonts.sizeBold,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (phone.isNotEmpty)
              AppLocalizedText(
                phone,
                style: TextStyle(
                  fontFamily: Fonts.satoshiRegular,
                  color: colorRegularSubText,
                  fontSize: Fonts.sizeRegular,
                ),
              ),
          ],
        ),
      ),
    ],
  );
}
