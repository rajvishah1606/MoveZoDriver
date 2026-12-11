import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/constants/design_metrics.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../kyc/widgets/kyc_form_components.dart';
import '../models/saved_address.dart';

/// Bottom sheet that collects a new address; pops a [SavedAddress] (with an
/// empty id: the repository assigns it) or null when dismissed.
Future<SavedAddress?> showAddressFormSheet(BuildContext context) =>
    showModalBottomSheet<SavedAddress>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: colorSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => const _AddressForm(),
    );

class _AddressForm extends StatefulWidget {
  const _AddressForm();

  @override
  State<_AddressForm> createState() => _AddressFormState();
}

class _AddressFormState extends State<_AddressForm> {
  static const _quickLabels = [
    'addr_home',
    'addr_office',
    'addr_warehouse',
    'addr_other',
  ];

  final _label = TextEditingController();
  final _line1 = TextEditingController();
  final _line2 = TextEditingController();
  final _city = TextEditingController();
  final _state = TextEditingController();
  final _pincode = TextEditingController();
  bool _isDefault = false;
  bool _showErrors = false;

  @override
  void dispose() {
    for (final c in [_label, _line1, _line2, _city, _state, _pincode]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(TextEditingController c, [String? invalidKey]) =>
      _showErrors && c.text.trim().isEmpty
      ? (invalidKey ?? 'field_required').tr()
      : null;

  String? get _pincodeError => !_showErrors
      ? null
      : _pincode.text.length == 6
      ? null
      : 'invalid_pincode'.tr();

  void _submit() {
    setState(() => _showErrors = true);
    final valid =
        _label.text.trim().isNotEmpty &&
        _line1.text.trim().isNotEmpty &&
        _city.text.trim().isNotEmpty &&
        _state.text.trim().isNotEmpty &&
        _pincode.text.length == 6;
    if (!valid) return;
    Navigator.pop(
      context,
      SavedAddress(
        id: '',
        label: _label.text.trim(),
        line1: _line1.text.trim(),
        line2: _line2.text.trim(),
        city: _city.text.trim(),
        state: _state.text.trim(),
        pincode: _pincode.text.trim(),
        isDefault: _isDefault,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    // Lifts the sheet above the keyboard.
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppLocalizedText(
            'add_address'.tr(),
            style: TextStyle(
              fontFamily: Fonts.satoshiBold,
              fontSize: Fonts.sizeBold + 2,
              fontWeight: FontWeight.w700,
              color: colorregulartext,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final key in _quickLabels)
                ChoiceChip(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      DesignMetrics.buttonRadius,
                    ),
                  ),
                  label: AppLocalizedText(key.tr()),
                  selected: _label.text == key.tr(),
                  onSelected: (_) => setState(() => _label.text = key.tr()),
                ),
            ],
          ),
          const SizedBox(height: 12),
          KycTextField(
            label: 'addr_label_field',
            controller: _label,
            textCapitalization: TextCapitalization.words,
            errorText: _required(_label),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          KycTextField(
            label: 'address_line_1',
            controller: _line1,
            textCapitalization: TextCapitalization.sentences,
            errorText: _required(_line1),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          KycTextField(
            label: 'address_line_2',
            controller: _line2,
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 12),
          // Side by side on wide sheets; stacked on narrow phones so the
          // labels aren't clipped.
          LayoutBuilder(
            builder: (context, constraints) {
              final city = KycTextField(
                label: 'lbl_city',
                controller: _city,
                textCapitalization: TextCapitalization.words,
                errorText: _required(_city, 'invalid_city'),
                onChanged: (_) => setState(() {}),
              );
              final state = KycTextField(
                label: 'lbl_state',
                controller: _state,
                textCapitalization: TextCapitalization.words,
                errorText: _required(_state, 'invalid_state'),
                onChanged: (_) => setState(() {}),
              );
              return constraints.maxWidth < 340
                  ? Column(children: [city, const SizedBox(height: 12), state])
                  : Row(
                      children: [
                        Expanded(child: city),
                        const SizedBox(width: 10),
                        Expanded(child: state),
                      ],
                    );
            },
          ),
          const SizedBox(height: 12),
          KycTextField(
            label: 'lbl_pincode',
            controller: _pincode,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            errorText: _pincodeError,
            onChanged: (_) => setState(() {}),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _isDefault,
            onChanged: (v) => setState(() => _isDefault = v ?? false),
            title: AppLocalizedText(
              'set_as_default_address'.tr(),
              style: TextStyle(
                fontFamily: Fonts.satoshiRegular,
                fontSize: Fonts.sizeRegular,
                color: colorregulartext,
              ),
            ),
          ),
          const SizedBox(height: 6),
          MovezoPrimaryButton(label: 'add_address'.tr(), onPressed: _submit),
        ],
      ),
    ),
  );
}
