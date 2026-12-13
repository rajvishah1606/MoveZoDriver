part of 'trip_components.dart';

class _MapBadge extends StatelessWidget {
  const _MapBadge({
    required this.label,
    required this.value,
    this.note,
    this.align = CrossAxisAlignment.center,
  });
  final String label;
  final String value;

  /// A small line under the value.
  final String? note;
  final CrossAxisAlignment align;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(8),
      boxShadow: const [BoxShadow(color: Color(0x18000000), blurRadius: 8)],
    ),
    child: Column(
      crossAxisAlignment: align,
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
        if (note case final note?)
          AppLocalizedText(
            note,
            style: TextStyle(
              fontSize: Fonts.sizeRegular,
              color: colorRegularSubText,
            ),
          ),
      ],
    ),
  );
}
