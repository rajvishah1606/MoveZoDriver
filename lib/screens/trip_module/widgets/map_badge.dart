part of 'trip_components.dart';

class _MapBadge extends StatelessWidget {
  const _MapBadge({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(8),
      boxShadow: const [BoxShadow(color: Color(0x18000000), blurRadius: 8)],
    ),
    child: Column(
      children: [
        AppLocalizedText(
          label,
          style: TextStyle(
            fontSize: Fonts.sizeRegular,
            color: colorRegularSubText,
          ),
        ),
        AppLocalizedText(
          value,
          style: TextStyle(
            color: colorsecondary,
            fontSize: Fonts.sizeBold,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}
