part of 'trip_components.dart';

/// The OTP boxes are only drawn: one hidden text field holds the whole
/// code. Backspace therefore always removes exactly the last digit (1 2 3 →
/// 1 2 _ → 1 _ _), the same on Android and iOS soft keyboards and hardware
/// keys (a soft keyboard sends nothing for Backspace on an empty box, so
/// separate boxes can't step back reliably). The active box is the first
/// empty one; paste and SMS autofill fill the boxes in order.
class _TripOtpFieldsState extends State<TripOtpFields> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  String get _code => _controller.text;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_keepCursorAtEnd);
    _focus.addListener(() => setState(() {}));
  }

  /// The cursor always stays after the last digit.
  void _keepCursorAtEnd() {
    final end = _controller.text.length;
    if (_controller.selection.baseOffset != end ||
        _controller.selection.extentOffset != end) {
      _controller.selection = TextSelection.collapsed(offset: end);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Red on a wrong OTP, green on a match, else [normal].
  BorderSide _side(Color normal) => widget.hasError
      ? BorderSide(color: themed(0xFFD32F2F), width: 1.6)
      : widget.success
      ? BorderSide(color: colorStatusGreen, width: 1.6)
      : BorderSide(color: normal, width: 1);

  /// Clears every box and focuses the first (after a wrong OTP).
  void clear() {
    _controller.clear();
    if (widget.enabled) _focus.requestFocus();
    widget.onChanged('');
    setState(() {});
  }

  @override
  void didUpdateWidget(covariant TripOtpFields oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.hasError && !oldWidget.hasError) clear();
  }

  @override
  Widget build(BuildContext context) {
    final code = _code;
    final active = code.length.clamp(0, widget.length - 1);
    return SizedBox(
      height: 48,
      child: Stack(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(widget.length, (index) {
              final focused =
                  widget.enabled &&
                  _focus.hasFocus &&
                  index == active &&
                  !widget.hasError &&
                  !widget.success;
              return Container(
                width: 40.8,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colorSurface,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.fromBorderSide(
                    focused ? _side(colorsecondary) : _side(themed(0xFF9EA1A8)),
                  ),
                ),
                child: Text(
                  index < code.length ? code[index] : '',
                  style: AppTextStyles.regular.copyWith(
                    fontSize: Fonts.sizeTitle,
                    height: 1,
                    color: colorregulartext,
                  ),
                ),
              );
            }),
          ),
          // The real input, invisible, over the boxes: a tap anywhere opens
          // the keyboard.
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                enabled: widget.enabled,
                autofocus: true,
                showCursor: false,
                enableInteractiveSelection: false,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(widget.length),
                ],
                onChanged: (value) {
                  setState(() {});
                  widget.onChanged(value);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
