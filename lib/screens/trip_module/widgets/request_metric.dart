part of 'trip_components.dart';

class _RequestMetric extends StatelessWidget {
  const _RequestMetric({
    required this.label,
    required this.value,
    required this.alignEnd,
  });

  final String label;
  final String value;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: alignEnd
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start,
    children: [
      AppLocalizedText(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: Fonts.satoshiRegular,
          fontSize: Fonts.sizeCaption,
          color: colorRegularSubText,
          fontWeight: FontWeight.w500,
        ),
      ),
      AppLocalizedText(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: Fonts.satoshiBold,
          fontSize: Fonts.sizeBold,
          color: colorsecondary,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}
