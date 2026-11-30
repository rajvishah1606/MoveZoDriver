part of 'trip_components.dart';

class _TripOtpFieldsState extends State<TripOtpFields> {
  late final List<TextEditingController> _controllers;
  late final List<FocusNode> _focusNodes;

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(widget.length, (_) => TextEditingController());
    _focusNodes = List.generate(widget.length, (_) => FocusNode());
  }

  void _changed(int index, String value) {
    if (value.isNotEmpty && index < widget.length - 1) {
      _focusNodes[index + 1].requestFocus();
    } else if (value.isEmpty && index > 0) {
      _focusNodes[index - 1].requestFocus();
    }
    widget.onChanged(_controllers.map((item) => item.text).join());
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    for (final node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  /// Red on a wrong OTP, green on a match, else [normal].
  OutlineInputBorder _border(Color normal) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(9),
    borderSide: widget.hasError
        ? BorderSide(color: themed(0xFFD32F2F), width: 1.6)
        : widget.success
        ? BorderSide(color: colorStatusGreen, width: 1.6)
        : BorderSide(color: normal, width: 1),
  );

  /// Clears every box and focuses the first (after a wrong OTP).
  void clear() {
    for (final controller in _controllers) {
      controller.clear();
    }
    if (widget.enabled) _focusNodes.first.requestFocus();
    widget.onChanged('');
  }

  @override
  void didUpdateWidget(covariant TripOtpFields oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.hasError && !oldWidget.hasError) clear();
  }

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: List.generate(
      widget.length,
      (index) => SizedBox(
        width: 40.8,
        height: 48,
        child: Padding(
          padding: EdgeInsets.zero,
          // Backspace on an empty box moves back and clears the previous
          // digit (no text change fires then).
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: (_, event) {
              if (event is KeyDownEvent &&
                  event.logicalKey == LogicalKeyboardKey.backspace &&
                  index > 0 &&
                  _controllers[index].text.isEmpty) {
                _controllers[index - 1].clear();
                _focusNodes[index - 1].requestFocus();
                widget.onChanged(_controllers.map((item) => item.text).join());
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: TextField(
              controller: _controllers[index],
              focusNode: _focusNodes[index],
              enabled: widget.enabled,
              autofocus: index == 0,
              textAlign: TextAlign.center,
              textAlignVertical: TextAlignVertical.center,
              maxLines: 1,
              cursorColor: colorsecondary,
              cursorHeight: 18,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(1),
              ],
              style: AppTextStyles.regular.copyWith(
                fontSize: 18,
                height: 1,
                color: colorregulartext,
              ),
              decoration: InputDecoration(
                isDense: true,
                constraints: const BoxConstraints.tightFor(
                  width: 40.8,
                  height: 48,
                ),
                counterText: '',
                filled: true,
                fillColor: colorSurface,
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 14,
                  horizontal: 4,
                ),
                enabledBorder: _border(themed(0xFF9EA1A8)),
                disabledBorder: _border(themed(0xFF9EA1A8)),
                focusedBorder: _border(colorsecondary),
              ),
              onChanged: (value) => _changed(index, value),
            ),
          ),
        ),
      ),
    ),
  );
}
