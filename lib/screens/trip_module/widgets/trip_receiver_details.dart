part of 'trip_components.dart';

class TripReceiverDetails extends StatefulWidget {
  const TripReceiverDetails({
    super.key,
    required this.offer,
    this.showUseMyNumber = false,
    this.onReceiverChanged,
  });
  final TripOfferData offer;

  /// Editable layout (Live Tracking): outlined "Receiver name" and
  /// "10-digit mobile number" fields with inline validation, the crew
  /// instructions, and an unchecked-by-default "Use Customer Mobile Number"
  /// checkbox under the card. Ticking it fills both fields with the
  /// customer's details; unticking clears them.
  final bool showUseMyNumber;

  /// Called with the entered name and phone whenever they change.
  final void Function(String name, String phone)? onReceiverChanged;

  @override
  State<TripReceiverDetails> createState() => _TripReceiverDetailsState();
}

class _TripReceiverDetailsState extends State<TripReceiverDetails> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _useCustomer = false;

  /// Errors only show once a field has been edited, so the empty form
  /// doesn't open in red.
  bool _nameTouched = false;
  bool _phoneTouched = false;

  TripOfferData get offer => widget.offer;

  String get _customerPhone => _phoneDigits(_clean(offer.customerPhone));

  String? get _nameError => _nameTouched && _name.text.trim().isEmpty
      ? "Enter the receiver's name"
      : null;
  String? get _phoneError =>
      _phoneTouched && !PhoneNumberUtils.isValidIndianMobile(_phone.text)
      ? 'Enter a valid 10-digit number'
      : null;

  static Color get _errorColor => themed(0xFFE5484D);

  static String _clean(String value) => value.trim() == '—' ? '' : value.trim();

  static String _phoneDigits(String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    return digits.length > 10 ? digits.substring(digits.length - 10) : digits;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _changed() => widget.onReceiverChanged?.call(_name.text, _phone.text);

  /// Ticked: fill the fields with the customer's name and number.
  /// Unticked: clear them so the hints show again.
  void _toggle() {
    setState(() {
      _useCustomer = !_useCustomer;
      _name.text = _useCustomer ? _clean(offer.customerName) : '';
      _phone.text = _useCustomer ? _customerPhone : '';
      _nameTouched = _useCustomer;
      _phoneTouched = _useCustomer;
    });
    _changed();
  }

  TextStyle get _titleStyle => TextStyle(
    fontFamily: Fonts.satoshiBold,
    fontSize: Fonts.sizeBold,
    fontWeight: FontWeight.w700,
    color: colorregulartext,
  );

  TextStyle get _valueStyle => TextStyle(
    fontFamily: Fonts.satoshiRegular,
    fontSize: Fonts.sizeRegular + 1,
    color: colorregulartext,
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      AppLocalizedText('Receiver Details', style: _titleStyle),
      const SizedBox(height: 10),
      if (widget.showUseMyNumber) ..._editable(context) else _readOnly(),
    ],
  );

  // ---------------------------------------------------------------------------
  // Editable layout (Live Tracking)

  List<Widget> _editable(BuildContext context) => [
    Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _inputField(
            context,
            icon: CommonImages.FullNamePersonImage,
            label: 'Receiver name',
            hint: 'Enter Name',
            controller: _name,
            error: _nameError,
            keyboard: TextInputType.name,
            onChanged: () => _nameTouched = true,
          ),
          const SizedBox(height: 12),
          _inputField(
            context,
            icon: CommonImages.Phone,
            label: '10-digit mobile number',
            hint: 'Enter MobileNumber',
            controller: _phone,
            error: _phoneError,
            keyboard: TextInputType.phone,
            formatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(10),
            ],
            onChanged: () => _phoneTouched = true,
          ),
          const SizedBox(height: 12),
          _instructions(),
        ],
      ),
    ),
    if (_customerPhone.isNotEmpty) ...[
      const SizedBox(height: 12),
      _useCustomerRow(context),
    ],
  ];

  Widget _inputField(
    BuildContext context, {
    required String icon,
    required String label,
    required String hint,
    required TextEditingController controller,
    required String? error,
    required VoidCallback onChanged,
    TextInputType? keyboard,
    List<TextInputFormatter>? formatters,
  }) {
    final hasError = error != null;
    final accent = hasError ? _errorColor : colorRegularSubText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: hasError ? _errorColor.withAlpha(14) : colorbackground,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: hasError ? _errorColor : colorborder.withAlpha(110),
            ),
          ),
          child: Row(
            children: [
              Image.asset(icon, color: colorregulartext, width: 22, height: 22),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppLocalizedText(
                      label,
                      style: TextStyle(
                        fontFamily: Fonts.satoshiRegular,
                        fontSize: Fonts.sizeRegular - 2,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 2),
                    TextField(
                      controller: controller,
                      keyboardType: keyboard,
                      inputFormatters: formatters,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) {
                        setState(onChanged);
                        _changed();
                      },
                      style: _valueStyle,
                      decoration: InputDecoration(
                        isCollapsed: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 2),
                        // The app theme sets enabled/focused borders, which
                        // override `border`, so clear every state explicitly.
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        focusedErrorBorder: InputBorder.none,
                        filled: false,
                        hintText: localizeUiText(hint, context),
                        hintStyle: _valueStyle.copyWith(
                          color: colorRegularSubText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.error_outline, size: 16, color: _errorColor),
              const SizedBox(width: 6),
              Expanded(
                child: AppLocalizedText(
                  error,
                  style: TextStyle(
                    fontFamily: Fonts.satoshiRegular,
                    fontSize: Fonts.sizeRegular,
                    color: _errorColor,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _instructions() {
    final text = _clean(offer.instructions);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      decoration: BoxDecoration(
        color: colorbackground,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Image.asset(
            CommonImages.crew,
            color: colorregulartext,
            width: 22,
            height: 22,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: AppLocalizedText(
              text.isEmpty ? 'Any instructions for the crew' : text,
              translate: text.isEmpty,
              style: _valueStyle.copyWith(
                color: text.isEmpty ? colorRegularSubText : colorregulartext,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _useCustomerRow(BuildContext context) => InkWell(
    onTap: _toggle,
    borderRadius: BorderRadius.circular(5),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: Checkbox(
              value: _useCustomer,
              onChanged: (_) => _toggle(),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
              activeColor: colorPrimary,
              checkColor: Colors.white,
              side: BorderSide(color: colorRegularSubText, width: 1.5),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '${localizeUiText('Use Customer Mobile Number', context)} : '
              '$_customerPhone',
              style: _valueStyle,
            ),
          ),
        ],
      ),
    ),
  );

  // ---------------------------------------------------------------------------
  // Read-only layout (other screens)

  Widget _readOnly() => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      children: [
        _box(
          _row(
            CommonImages.FullNamePersonImage,
            'Full Name',
            offer.receiverName,
          ),
        ),
        const SizedBox(height: 8),
        _box(_row(CommonImages.Phone, 'Phone', offer.receiverPhone)),
        const SizedBox(height: 8),
        _box(
          _row(
            CommonImages.crew,
            'Instructions for the crew',
            offer.instructions,
          ),
        ),
      ],
    ),
  );

  Widget _box(Widget child) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: colorbackground,
      borderRadius: BorderRadius.circular(8),
    ),
    child: child,
  );

  Widget _row(String icon, String label, String value) => Row(
    children: [
      Image.asset(icon, color: colorregulartext, width: 20, height: 20),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppLocalizedText(
              label,
              style: TextStyle(
                fontFamily: Fonts.satoshiRegular,
                fontSize: Fonts.sizeRegular,
                color: colorregulartext,
              ),
            ),
            AppLocalizedText(
              value.isEmpty ? '—' : value,
              translate: false,
              style: TextStyle(
                fontFamily: Fonts.satoshiRegular,
                fontSize: Fonts.sizeRegular,
                color: colorregulartext,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
