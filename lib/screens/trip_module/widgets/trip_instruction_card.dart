part of 'trip_components.dart';

/// "Instructions for the crew". Read-only by default; with [editable] the
/// driver can type their own instructions in the field (starting from
/// [text]) and [onChanged] reports each edit.
class TripInstructionCard extends StatefulWidget {
  const TripInstructionCard({
    super.key,
    required this.text,
    this.editable = false,
    this.onChanged,
    this.maxLines = 2,
  });
  final String text;

  /// Lines of read-only text shown; null shows all of it.
  final int? maxLines;
  final bool editable;
  final ValueChanged<String>? onChanged;

  @override
  State<TripInstructionCard> createState() => _TripInstructionCardState();
}

class _TripInstructionCardState extends State<TripInstructionCard> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.text,
  );

  @override
  void didUpdateWidget(covariant TripInstructionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // New text from the server replaces it, unless the driver is typing.
    if (oldWidget.text != widget.text && _controller.text == oldWidget.text) {
      _controller.text = widget.text;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valueStyle = TextStyle(
      fontFamily: Fonts.satoshiRegular,
      color: colorregulartext,
      fontSize: Fonts.sizeRegular,
      fontWeight: FontWeight.w500,
      height: 1.2,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: AppIcon(
              CommonImages.crew,
              size: 18,
              color: colorregulartext,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLocalizedText(
                  'Instructions for the crew',
                  style: TextStyle(
                    fontFamily: Fonts.satoshiRegular,
                    color: colorRegularSubText,
                    fontSize: Fonts.sizeRegular,
                    height: 1,
                  ),
                ),
                const SizedBox(height: 3),
                if (widget.editable)
                  TextField(
                    key: const ValueKey('crew-instructions-field'),
                    controller: _controller,
                    onChanged: widget.onChanged,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.done,
                    style: valueStyle,
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      filled: false,
                      contentPadding: EdgeInsets.zero,
                      hintText: 'Add instructions for the crew',
                      hintStyle: valueStyle.copyWith(
                        color: colorRegularSubText,
                      ),
                    ),
                  )
                else
                  AppLocalizedText(
                    widget.text,
                    maxLines: widget.maxLines,
                    overflow: widget.maxLines == null
                        ? null
                        : TextOverflow.ellipsis,
                    style: valueStyle,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
