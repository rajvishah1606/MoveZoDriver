import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/routes/app_navigator.dart';
import '../../../core/routes/app_pages.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../kyc/provider/kyc_provider.dart';
import '../../kyc/widgets/kyc_form_components.dart';
import '../provider/vehicle_provider.dart';
import '../vehicle_expiry.dart';
import '../vehicle_validators.dart';
import '../../../core/utils/image_url_utils.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';
import '../vehicle_class_matcher.dart';

class VehicleManageScreen extends StatefulWidget {
  const VehicleManageScreen({super.key, this.vehicle, this.onboarding = false});
  final Map<String, dynamic>? vehicle;

  /// Sign-up's vehicle step: the onboarding page layout, and on success it
  /// continues to business details instead of going back.
  final bool onboarding;

  @override
  State<VehicleManageScreen> createState() => _VehicleManageScreenState();
}

class _VehicleManageScreenState extends State<VehicleManageScreen> {
  final _controllers = List.generate(12, (_) => TextEditingController());

  /// The licence type for the selected vehicle type (its `licenseTypes`).
  final _licenseType = TextEditingController();
  XFile? _registrationCard;
  XFile? _permit;
  XFile? _puc;
  bool _editing = false;
  bool _showValidation = false;

  /// Labels of fields the RC lookup filled; they stay locked until the
  /// registration number changes.
  final _fromRc = <String>{};
  String? _rcLock(String labelKey) =>
      _fromRc.contains(labelKey) ? 'vehicle_from_rc' : null;

  /// The capacity came from the selected vehicle type; it stays locked
  /// while that type is selected.
  bool _capacityFromType = false;

  /// Fills the capacity the selected vehicle type has set (admin). A type
  /// without one leaves the field for the driver to type.
  /// A new vehicle type: its capacity, and a licence type it accepts.
  void _onVehicleClassChanged() {
    _applyTypeCapacity();
    final types = context.read<VehicleProvider>().vehicleClassLicenseTypes(
      _vehicleClass.text.trim(),
    );
    final current = _licenseType.text.trim();
    if (types.length == 1) {
      // Only one: chosen for the driver.
      _licenseType.text = types.single;
    } else if (current.isNotEmpty && !types.contains(current)) {
      _licenseType.clear();
    }
  }

  void _applyTypeCapacity() {
    final capacity = context.read<VehicleProvider>().vehicleClassCapacity(
      _vehicleClass.text.trim(),
    );
    if (capacity != null) {
      _capacity.text = '$capacity';
      _capacityFromType = true;
    } else if (_capacityFromType) {
      // The previous type's capacity doesn't apply to this one.
      _capacity.clear();
      _capacityFromType = false;
    }
  }

  /// A bicycle has no number plate, RC, fuel, insurance, permit or PUC:
  /// only its class (and capacity) are asked for. "Motor Cycle" is not one.
  bool get _isBicycle {
    final code = _vehicleClass.text.trim();
    if (code.isEmpty) return false;
    final name = context.read<VehicleProvider>().vehicleClassName(code);
    final words = '$name $code'
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((word) => word.isNotEmpty)
        .toSet();
    return !words.contains('motor') &&
        words.any((word) => word == 'bicycle' || word == 'cycle');
  }

  bool get _isNew => widget.vehicle == null;
  String? get _vehicleId => widget.vehicle?['id']?.toString();

  TextEditingController get _vehicleClass => _controllers[0];
  TextEditingController get _registration => _controllers[1];
  TextEditingController get _capacity => _controllers[2];
  TextEditingController get _fuel => _controllers[3];
  TextEditingController get _body => _controllers[4];
  TextEditingController get _rcNumber => _controllers[5];
  TextEditingController get _insuranceNumber => _controllers[6];
  TextEditingController get _insuranceExpiry => _controllers[7];
  TextEditingController get _permitNumber => _controllers[8];
  TextEditingController get _permitExpiry => _controllers[9];
  TextEditingController get _pucExpiry => _controllers[10];
  TextEditingController get _pucNumber => _controllers[11];

  @override
  void initState() {
    super.initState();
    _editing = _isNew;
    final vehicle = widget.vehicle;
    if (vehicle != null) {
      _vehicleClass.text = _text(vehicle['vehicleClass']);
      _licenseType.text = _text(
        vehicle['licenseType'] ?? vehicle['licenceType'],
      );
      _registration.text = _text(vehicle['registrationNumber']);
      _capacity.text = _text(vehicle['capacityKg']);
      _fuel.text = _text(vehicle['fuelType']);
      _body.text = _text(vehicle['bodyType']);
      _rcNumber.text = _text(vehicle['registrationCardNumber']);
      _insuranceNumber.text = _text(vehicle['insurancePolicyNumber']);
      _insuranceExpiry.text = _displayDate(vehicle['insuranceExpiryDate']);
      _permitNumber.text = _text(vehicle['permitNumber']);
      _permitExpiry.text = _displayDate(vehicle['permitExpiryDate']);
      _pucExpiry.text = _displayDate(vehicle['pucExpiryDate']);
      _pucNumber.text = _text(
        vehicle['pucNumber'] ?? vehicle['pollutionCertificateNumber'],
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final provider = context.read<VehicleProvider>();
      // The licence classes on the driver's KYC, to say when the picked
      // licence type isn't one of them.
      final kyc = context.read<KycProvider?>();
      if (kyc != null && !kyc.hasExistingKyc) kyc.refreshKycStatus();
      // An RC result from another vehicle's form does not apply here.
      provider.clearRcVerification();
      await Future.wait([provider.loadVehicleClasses(), provider.loadTypes()]);
      // A type already selected (editing) uses its capacity.
      if (mounted) setState(_onVehicleClassChanged);
      if (!_isNew && mounted) await provider.loadDocuments(_vehicleId!);
    });
  }

  String _text(dynamic value) => value?.toString() ?? '';

  /// A note when the picked licence type isn't on the driver's verified
  /// licence (KYC), since the server would refuse the vehicle; null when
  /// it is, or the KYC isn't known.
  String? _licenceTypeNotOnKyc() {
    final type = _licenseType.text.trim();
    final kyc = context.watch<KycProvider?>();
    if (type.isEmpty || kyc == null || !kyc.hasExistingKyc) return null;
    if (!kyc.savedLicenceTypes.contains(type.toUpperCase())) {
      return 'licence_type_not_on_kyc'.tr(args: [type]);
    }
    if (!kyc.isLicenceDone) return 'licence_type_kyc_unverified'.tr();
    return null;
  }

  String _displayDate(dynamic value) {
    final raw = _text(value);
    if (raw.isEmpty) return '';
    try {
      return DateFormat('dd/MM/yyyy').format(DateTime.parse(raw).toLocal());
    } catch (_) {
      return raw;
    }
  }

  String _apiDate(String value) {
    try {
      return DateFormat(
        'yyyy-MM-dd',
      ).format(DateFormat('dd/MM/yyyy').parseStrict(value));
    } catch (_) {
      return value;
    }
  }

  String? _tr(String? key, String labelKey) => key?.tr(args: [labelKey.tr()]);

  /// Every field's error, in screen order; null entries are valid.
  Map<String, String?> get _errors => _isBicycle
      ? {
          'vehicle_class': null,
          'capacity_kg': VehicleValidators.capacityKg(_capacity.text),
        }
      : _motorVehicleErrors;

  /// New heavy vehicles must show their permit.
  bool get _needsPermit =>
      _isNew &&
      context.read<VehicleProvider>().isLargeTruckClass(
        _vehicleClass.text.trim(),
        capacityKg: num.tryParse(_capacity.text.trim()),
      );

  Map<String, String?> get _motorVehicleErrors => {
    'vehicle_class': _vehicleClass.text.trim().isEmpty
        ? 'required_field_message'
        : null,
    // Required when the vehicle type lists licence types.
    'licence_type':
        _licenseType.text.trim().isEmpty &&
            context
                .read<VehicleProvider>()
                .vehicleClassLicenseTypes(_vehicleClass.text.trim())
                .isNotEmpty
        ? 'required_field_message'
        : _licenceNotCovered
        ? 'licence_type_not_covered'
        : null,
    'registration_number': VehicleValidators.registrationNumber(
      _registration.text,
    ),
    'capacity_kg': VehicleValidators.capacityKg(_capacity.text),
    'fuel_type': _fuel.text.trim().isEmpty ? 'required_field_message' : null,
    'registration_card_no': VehicleValidators.registrationCardNumber(
      _rcNumber.text,
    ),
    'insurance_policy_no': VehicleValidators.insurancePolicyNumber(
      _insuranceNumber.text,
    ),
    'insurance_expiry': VehicleValidators.expiryDate(
      _insuranceExpiry.text,
      maxYears: VehicleValidators.insuranceMaxYears,
      allowExpired: !_isNew,
    ),
    // Body type, when the server lists them.
    'body_type':
        _body.text.trim().isEmpty &&
            context.read<VehicleProvider>().bodyTypes.isNotEmpty &&
            _isNew
        ? 'required_field_message'
        : null,
    // A new vehicle needs its RC photo and a PUC certificate.
    'registration_card_image': _isNew && _registrationCard == null
        ? 'required_field_message'
        : null,
    // A permit is needed for heavy vehicles (14 ft and above); otherwise
    // whatever is entered is still checked, and a permit document needs its
    // expiry date.
    'permit_no': _permitNumber.text.trim().isEmpty && !_needsPermit
        ? null
        : VehicleValidators.permitNumber(_permitNumber.text),
    'permit_image': _needsPermit && _permit == null
        ? 'required_field_message'
        : null,
    'permit_expiry':
        !_needsPermit &&
            _permitExpiry.text.trim().isEmpty &&
            _permitNumber.text.trim().isEmpty &&
            !_hasDocument(_permit, 'permitFile')
        ? null
        : VehicleValidators.expiryDate(
            _permitExpiry.text,
            maxYears: VehicleValidators.permitMaxYears,
            allowExpired: !_isNew,
          ),
    'puc_certificate_no': _pucNumber.text.trim().isEmpty
        ? null
        : VehicleValidators.pucCertificateNumber(_pucNumber.text),
    'puc_image': _isNew && _puc == null ? 'required_field_message' : null,
    'puc_expiry':
        !_isNew &&
            _pucExpiry.text.trim().isEmpty &&
            _pucNumber.text.trim().isEmpty &&
            !_hasDocument(_puc, 'pucFile')
        ? null
        : VehicleValidators.expiryDate(
            _pucExpiry.text,
            maxYears: VehicleValidators.pucMaxYears,
            allowExpired: !_isNew,
          ),
  };

  /// Inline error for [labelKey], shown after the first Submit attempt.
  String? _errorFor(String labelKey) =>
      _showValidation ? _tr(_errors[labelKey], labelKey) : null;

  /// A new vehicle's licence type must be one on the driver's licence (KYC).
  bool get _licenceNotCovered {
    final type = _licenseType.text.trim().toUpperCase();
    final saved = context.read<KycProvider?>()?.savedLicenceTypes;
    return _isNew &&
        type.isNotEmpty &&
        saved != null &&
        saved.isNotEmpty &&
        !saved.contains(type);
  }

  /// A document counts when picked now or already saved on the vehicle.
  bool _hasDocument(XFile? picked, String key) =>
      picked != null || _existingDocumentValue(key) != null;

  void _onFieldChanged(String _) => setState(() {});

  /// Letters, digits and the separators issuers print: `/`, `-`, `.`, space.
  List<TextInputFormatter> _documentNumberFormatters(int maxLength) => [
    FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9/.\- ]')),
    LengthLimitingTextInputFormatter(maxLength),
    UpperCaseTextFormatter(),
  ];

  Widget _expiryReminder(TextEditingController controller, String labelKey) {
    if (_isNew || !VehicleValidators.isExpired(controller.text)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
      child: Row(
        children: [
          const AppIcon(
            CommonImages.notification,
            size: 16,
            color: Colors.orange,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: AppLocalizedText(
              'vehicle_renewal_reminder'.tr(args: [labelKey.tr()]),
              style: const TextStyle(
                fontSize: Fonts.sizeRegular,
                color: Colors.orange,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// First error in screen order, as the message to show.
  String? _validationError() {
    for (final entry in _errors.entries) {
      if (entry.value != null) return _tr(entry.value, entry.key);
    }
    return null;
  }

  Map<String, String> get _fields => _isBicycle
      ? {
          'vehicleClass': _vehicleClass.text.trim(),
          'capacityKg': VehicleValidators.normalizeCapacity(_capacity.text),
        }
      : _motorVehicleFields;

  Map<String, String> get _motorVehicleFields => {
    'vehicleClass': _vehicleClass.text.trim(),
    if (_licenseType.text.trim().isNotEmpty)
      'licenseType': _licenseType.text.trim(),
    'registrationNumber': VehicleValidators.normalizeRegistration(
      _registration.text,
    ),
    'capacityKg': VehicleValidators.normalizeCapacity(_capacity.text),
    'fuelType': _fuel.text.trim(),
    if (_body.text.trim().isNotEmpty) 'bodyType': _body.text.trim(),
    'registrationCardNumber': VehicleValidators.normalizeDocumentNumber(
      _rcNumber.text,
    ),
    'insurancePolicyNumber': VehicleValidators.normalizeDocumentNumber(
      _insuranceNumber.text,
    ),
    'insuranceExpiryDate': _apiDate(_insuranceExpiry.text.trim()),
    if (_permitNumber.text.trim().isNotEmpty)
      'permitNumber': VehicleValidators.normalizeDocumentNumber(
        _permitNumber.text,
      ),
    if (_permitExpiry.text.trim().isNotEmpty)
      'permitExpiryDate': _apiDate(_permitExpiry.text.trim()),
    if (_pucNumber.text.trim().isNotEmpty)
      'pucNumber': VehicleValidators.normalizeDocumentNumber(_pucNumber.text),
    if (_pucExpiry.text.trim().isNotEmpty)
      'pucExpiryDate': _apiDate(_pucExpiry.text.trim()),
  };

  /// Compares labels like "Goods Carrier" and "goods_carrier".
  static String _matchKey(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// The dropdown item that [value] names, if any.
  static String? _matchItem(String? value, Iterable<String> items) {
    if (value == null) return null;
    final key = _matchKey(value);
    for (final item in items) {
      if (_matchKey(item) == key) return item;
    }
    return null;
  }

  /// RC class wording ("M-Cycle/Scooter", "LGV") mapped to words the app's
  /// vehicle classes use.
  Future<void> _verifyRc() async {
    FocusScope.of(context).unfocus();
    final formatError = VehicleValidators.registrationNumber(
      _registration.text,
    );
    if (formatError != null) {
      setState(() => _showValidation = true);
      _message(_tr(formatError, 'registration_number')!, false);
      return;
    }
    final provider = context.read<VehicleProvider>();
    setState(_fromRc.clear);
    final rc = await provider.verifyRc(
      VehicleValidators.normalizeRegistration(_registration.text),
    );
    if (!mounted) return;
    if (rc == null) {
      _message((provider.rcError ?? 'rc_verify_failed').tr(), false);
      return;
    }
    _applyRc(rc, provider);
  }

  /// Fills what the RC supplies: dropdowns only with values they offer.
  /// Expiry dates are always filled, but locked only when they pass the same
  /// checks as typed ones; an expired date stays editable for the renewal.
  void _applyRc(RcVerification rc, VehicleProvider provider) {
    void fillDate(
      TextEditingController controller,
      String labelKey,
      DateTime? date,
      int years,
    ) {
      if (date == null) return;
      final text = DateFormat('dd/MM/yyyy').format(date);
      controller.text = text;
      if (VehicleValidators.expiryDate(text, maxYears: years) == null) {
        _fromRc.add(labelKey);
      }
    }

    setState(() {
      // RC classes read like the type names ("Pickup Truck"), not the codes.
      final className = VehicleClassMatcher.match(
        rc.vehicleClass,
        provider.vehicleClasses.map(provider.vehicleClassName).toList(),
        // Petrol → the petrol type, not the EV one.
        fuel: rc.fuelType,
      );
      final vehicleClass = className == null
          ? null
          : provider.vehicleClasses.firstWhere(
              (code) => provider.vehicleClassName(code) == className,
            );
      if (vehicleClass != null) {
        _vehicleClass.text = vehicleClass;
        _fromRc.add('vehicle_class');
        _onVehicleClassChanged();
      }
      final fuel = _matchItem(
        rc.fuelType,
        provider.fuelTypes.map(provider.typeName),
      );
      if (fuel != null) {
        _fuel.text = fuel;
        _fromRc.add('fuel_type');
        provider.loadSelectedType(fuel, fuel: true);
      }
      final body = _matchItem(
        rc.bodyType,
        provider.bodyTypes.map(provider.typeName),
      );
      if (body != null) {
        _body.text = body;
        _fromRc.add('body_type');
        provider.loadSelectedType(body, fuel: false);
      }
      // Card and policy numbers only from a verified RC, and only when they
      // pass the same checks as typed ones.
      void fillNumber(
        TextEditingController controller,
        String labelKey,
        String? value,
        String? Function(String) validate,
      ) {
        if (!rc.verified || value == null) return;
        final text = VehicleValidators.normalizeDocumentNumber(value);
        if (validate(text) == null) {
          controller.text = text;
          _fromRc.add(labelKey);
        }
      }

      fillNumber(
        _rcNumber,
        'registration_card_no',
        rc.registrationCardNumber,
        VehicleValidators.registrationCardNumber,
      );
      fillNumber(
        _insuranceNumber,
        'insurance_policy_no',
        rc.insurancePolicyNumber,
        VehicleValidators.insurancePolicyNumber,
      );
      fillNumber(
        _pucNumber,
        'puc_certificate_no',
        rc.pollutionCertificateNumber,
        VehicleValidators.pucCertificateNumber,
      );
      fillDate(
        _insuranceExpiry,
        'insurance_expiry',
        rc.insuranceValidUntil,
        VehicleValidators.insuranceMaxYears,
      );
      fillDate(
        _pucExpiry,
        'puc_expiry',
        rc.pollutionValidUntil,
        VehicleValidators.pucMaxYears,
      );
    });
  }

  void _onRegistrationChanged(String value) {
    final provider = context.read<VehicleProvider>();
    final rc = provider.rcVerification;
    if (rc != null &&
        VehicleValidators.normalizeRegistration(rc.registrationNumber) !=
            VehicleValidators.normalizeRegistration(value)) {
      provider.clearRcVerification();
      // The values stay, but are no longer backed by an RC: unlock them.
      _fromRc.clear();
    }
    _onFieldChanged(value);
  }

  Map<String, String> get _files => _isBicycle
      ? const {}
      : {
          if (_registrationCard != null)
            'registrationCardFile': _registrationCard!.path,
          if (_permit != null) 'permitFile': _permit!.path,
          if (_puc != null) 'pucFile': _puc!.path,
        };

  Future<void> _submit() async {
    setState(() => _showValidation = true);
    final validationError = _validationError();
    if (validationError != null) {
      _message(validationError, false);
      return;
    }
    final provider = context.read<VehicleProvider>();
    var success = _isNew
        ? await provider.addVehicle(fields: _fields, files: _files)
        : await provider.updateVehicle(
            vehicleId: _vehicleId!,
            fields: _fields,
            files: const {},
          );
    if (success && !_isNew) {
      final replacements = <Future<bool>>[
        if (_registrationCard != null)
          provider.replaceDocument(
            vehicleId: _vehicleId!,
            documentType: 'registration_card',
            expiryDate: _apiDate(_insuranceExpiry.text),
            filePath: _registrationCard!.path,
          ),
        if (_permit != null)
          provider.replaceDocument(
            vehicleId: _vehicleId!,
            documentType: 'permit',
            expiryDate: _apiDate(_permitExpiry.text),
            filePath: _permit!.path,
          ),
        if (_puc != null)
          provider.replaceDocument(
            vehicleId: _vehicleId!,
            documentType: 'puc',
            expiryDate: _apiDate(_pucExpiry.text),
            filePath: _puc!.path,
          ),
      ];
      if (replacements.isNotEmpty) {
        success = (await Future.wait(replacements)).every((value) => value);
      }
    }
    if (!mounted) return;
    if (!success) {
      _message(provider.errorMessage ?? 'network_error'.tr(), false);
      return;
    }
    _message(_isNew ? 'vehicle_added'.tr() : 'vehicle_updated'.tr(), true);
    if (widget.onboarding) {
      AppNavigator.pushReplacement(context, Routes.onboardingBusinessDetails);
      return;
    }
    Navigator.pop(context, true);
  }

  void _message(String message, bool success) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: AppLocalizedText(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: success
              ? Colors.green.shade700
              : Colors.red.shade700,
        ),
      );
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    _licenseType.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<VehicleProvider>();
    if (widget.onboarding) {
      return KycFormPage(
        title: 'vehicle_details',
        subtitle: 'vehicle_details_subtitle',
        isLoading: provider.isSubmitting,
        onSkip: () =>
            AppNavigator.pushAndRemoveUntil(context, Routes.driverHome),
        onNext: _submit,
        children: _formFields(provider),
      );
    }
    return Scaffold(
      backgroundColor: colorbackground,
      appBar: CommonAppBar(
        title: _isNew ? 'add_vehicle' : 'vehicle_details',
        subtitle: 'manage_vehicle_details',
        actionIcon: _isNew
            ? null
            : (_editing ? Icons.visibility_outlined : Icons.edit_outlined),
        onActionTap: _isNew ? null : () => setState(() => _editing = !_editing),
      ),
      body: _formLayout(provider),
    );
  }

  /// Add (outside sign-up): every field in one card.
  Widget _formLayout(VehicleProvider provider) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(25, 20, 25, 32),
    child: Column(
      children: [
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: colorSurface,
            borderRadius: BorderRadius.circular(10),
          ),
          child: AbsorbPointer(
            absorbing: !_editing,
            child: Column(children: [..._formFields(provider)]),
          ),
        ),
        if (_editing) ...[const SizedBox(height: 22), _submitButton(provider)],
      ],
    ),
  );

  Widget _submitButton(VehicleProvider provider) => MovezoPrimaryButton(
    label: (provider.isSubmitting ? 'please_wait' : 'submit').tr(),
    onPressed: provider.isSubmitting ? null : _submit,
  );

  /// An existing vehicle's expiry rule: what happens and what to do.
  List<Widget> _expiryNotice() => [
    if (widget.vehicle case final vehicle?)
      if (_ExpiryNotice.forVehicle(vehicle) case final notice?) ...[
        notice,
        const SizedBox(height: 14),
      ],
  ];

  /// The form's fields, shared by the Add Vehicle and onboarding layouts.
  List<Widget> _formFields(VehicleProvider provider) => [
    ..._expiryNotice(),
    KycDropdownField(
      label: 'vehicle_class',
      controller: _vehicleClass,
      lockedNote: _rcLock('vehicle_class'),
      items: provider.vehicleClasses,
      itemLabel: provider.vehicleClassName,
      isLoading: provider.isLoadingVehicleClasses,
      errorText: _errorFor('vehicle_class'),
      // The type's capacity is filled in below.
      onChanged: (_) => setState(_onVehicleClassChanged),
    ),
    // Licence Type, always below Vehicle Class.
    const SizedBox(height: 10),
    ..._licenceFields(provider),
    if (provider.vehicleClasses.isEmpty &&
        !provider.isLoadingVehicleClasses &&
        provider.errorMessage != null)
      TextButton(
        onPressed: provider.loadVehicleClasses,
        child: AppLocalizedText('${provider.errorMessage} — Retry'),
      ),
    // A bicycle has no plate or RC to verify.
    if (!_isBicycle) ...[
      const SizedBox(height: 10),
      ..._registrationFields(provider),
    ],
    const SizedBox(height: 10),
    _capacityField(),
    // Fuel, body and every document apply to motor vehicles only.
    if (!_isBicycle) ...[
      const SizedBox(height: 10),
      KycDropdownField(
        label: 'fuel_type',
        controller: _fuel,
        lockedNote: _rcLock('fuel_type'),
        items: provider.fuelTypes.map(provider.typeName).toList(),
        isLoading: provider.isLoadingTypes,
        errorText: _errorFor('fuel_type'),
        onChanged: (value) {
          _onFieldChanged(value);
          provider.loadSelectedType(value, fuel: true);
        },
      ),
      const SizedBox(height: 10),
      // Optional.
      KycDropdownField(
        label: 'body_type',
        controller: _body,
        lockedNote: _rcLock('body_type'),
        items: provider.bodyTypes.map(provider.typeName).toList(),
        isLoading: provider.isLoadingTypes,
        errorText: _errorFor('body_type'),
        onChanged: (value) {
          _onFieldChanged(value);
          provider.loadSelectedType(value, fuel: false);
        },
      ),
      if (provider.typesError != null)
        TextButton(
          onPressed: provider.loadTypes,
          child: AppLocalizedText('${provider.typesError} — Retry'),
        ),
      const SizedBox(height: 10),
      ..._documentFields(),
    ],
  ];

  /// The selected type's `licenseTypes`. Until a type is picked, or for a
  /// type without any (Cycle, Tempo), it can't be opened and says why.
  List<Widget> _licenceFields(VehicleProvider provider) => [
    KycDropdownField(
      label: 'licence_type',
      controller: _licenseType,
      // Licence codes as issued, e.g. "LMV-TR".
      showRawValues: true,
      items: provider.vehicleClassLicenseTypes(_vehicleClass.text.trim()),
      errorText: _errorFor('licence_type'),
      onChanged: _onFieldChanged,
    ),
    // The server only accepts a licence type that is on the driver's
    // verified licence (KYC drivingLicenceTypes).
    if (_licenceTypeNotOnKyc() case final note?) ...[
      const SizedBox(height: 5),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: AppLocalizedText(
          note,
          key: const ValueKey('licence-type-kyc-note'),
          style: TextStyle(
            fontSize: Fonts.sizeRegular,
            color: Colors.orange.shade800,
          ),
        ),
      ),
    ],
    if (provider
        .vehicleClassLicenseTypes(_vehicleClass.text.trim())
        .isEmpty) ...[
      const SizedBox(height: 5),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: AppLocalizedText(
          (_vehicleClass.text.trim().isEmpty
                  ? 'licence_type_pick_vehicle'
                  : 'licence_type_not_needed')
              .tr(),
          key: const ValueKey('licence-type-note'),
          style: TextStyle(
            fontSize: Fonts.sizeRegular,
            color: colorRegularSubText,
          ),
        ),
      ),
    ],
  ];

  /// Registration number, then Verify RC or its result.
  List<Widget> _registrationFields(VehicleProvider provider) => [
    KycTextField(
      label: 'registration_number',
      controller: _registration,
      errorText: _errorFor('registration_number'),
      onChanged: _onRegistrationChanged,
      textCapitalization: TextCapitalization.characters,
      inputFormatters: [
        // Allows the plate's printed spacing, "MH 12 AB 1234".
        FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 \-]')),
        LengthLimitingTextInputFormatter(14),
        UpperCaseTextFormatter(),
      ],
    ),
    const SizedBox(height: 8),
    if (provider.rcVerification case final rc?)
      _RcResultCard(rc: rc)
    else
      Align(
        alignment: Alignment.centerRight,
        child: OutlinedButton.icon(
          onPressed: provider.isVerifyingRc ? null : _verifyRc,
          icon: provider.isVerifyingRc
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const AppIcon(CommonImages.verified, size: 16),
          label: AppLocalizedText('verify_rc'.tr()),
        ),
      ),
  ];

  Widget _capacityField() => KycTextField(
    label: 'capacity_kg',
    controller: _capacity,
    // Set by the selected vehicle type.
    lockedNote: _capacityFromType ? 'vehicle_from_type' : null,
    keyboardType: TextInputType.number,
    errorText: _errorFor('capacity_kg'),
    onChanged: _onFieldChanged,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(5),
    ],
  );

  /// RC photo and number, insurance, then the optional permit and PUC.
  List<Widget> _documentFields() => [
    KycUploadField(
      label: 'registration_card_image',
      errorText: _errorFor('registration_card_image'),
      imageUrl: _existingDocumentUrl('registrationCardFile'),
      fileName:
          _registrationCard?.name ??
          _existingDocumentName('registrationCardFile'),
      onSelected: (file) => setState(() => _registrationCard = file),
    ),
    const SizedBox(height: 10),
    KycTextField(
      label: 'registration_card_no',
      controller: _rcNumber,
      lockedNote: _rcLock('registration_card_no'),
      errorText: _errorFor('registration_card_no'),
      onChanged: _onFieldChanged,
      textCapitalization: TextCapitalization.characters,
      inputFormatters: _documentNumberFormatters(20),
    ),
    const SizedBox(height: 10),
    KycTextField(
      label: 'insurance_policy_no',
      controller: _insuranceNumber,
      lockedNote: _rcLock('insurance_policy_no'),
      errorText: _errorFor('insurance_policy_no'),
      onChanged: _onFieldChanged,
      textCapitalization: TextCapitalization.characters,
      inputFormatters: _documentNumberFormatters(30),
    ),
    const SizedBox(height: 10),
    KycTextField(
      label: 'insurance_expiry',
      controller: _insuranceExpiry,
      lockedNote: _rcLock('insurance_expiry'),
      icon: Icons.calendar_today_outlined,
      futureDateOnly: true,
      errorText: _errorFor('insurance_expiry'),
      onChanged: _onFieldChanged,
    ),
    _expiryReminder(_insuranceExpiry, 'insurance_expiry'),
    const SizedBox(height: 18),
    KycSectionTitle(
      title: 'vehicle_optional_documents'.tr(),
      description: 'vehicle_optional_documents_desc'.tr(),
    ),
    const SizedBox(height: 10),
    KycTextField(
      label: 'permit_no',
      controller: _permitNumber,
      errorText: _errorFor('permit_no'),
      onChanged: _onFieldChanged,
      textCapitalization: TextCapitalization.characters,
      inputFormatters: _documentNumberFormatters(25),
    ),
    const SizedBox(height: 10),
    KycUploadField(
      label: 'permit_image',
      errorText: _errorFor('permit_image'),
      imageUrl: _existingDocumentUrl('permitFile'),
      fileName: _permit?.name ?? _existingDocumentName('permitFile'),
      onSelected: (file) => setState(() => _permit = file),
    ),
    const SizedBox(height: 10),
    KycTextField(
      label: 'permit_expiry',
      controller: _permitExpiry,
      icon: Icons.calendar_today_outlined,
      futureDateOnly: true,
      errorText: _errorFor('permit_expiry'),
      onChanged: _onFieldChanged,
    ),
    _expiryReminder(_permitExpiry, 'permit_expiry'),
    const SizedBox(height: 10),
    KycTextField(
      label: 'puc_certificate_no',
      controller: _pucNumber,
      lockedNote: _rcLock('puc_certificate_no'),
      errorText: _errorFor('puc_certificate_no'),
      onChanged: _onFieldChanged,
      textCapitalization: TextCapitalization.characters,
      inputFormatters: _documentNumberFormatters(25),
    ),
    const SizedBox(height: 10),
    KycUploadField(
      label: 'puc_image',
      errorText: _errorFor('puc_image'),
      imageUrl: _existingDocumentUrl('pucFile'),
      fileName: _puc?.name ?? _existingDocumentName('pucFile'),
      onSelected: (file) => setState(() => _puc = file),
    ),
    const SizedBox(height: 10),
    KycTextField(
      label: 'puc_expiry',
      controller: _pucExpiry,
      lockedNote: _rcLock('puc_expiry'),
      icon: Icons.calendar_today_outlined,
      futureDateOnly: true,
      errorText: _errorFor('puc_expiry'),
      onChanged: _onFieldChanged,
    ),
    _expiryReminder(_pucExpiry, 'puc_expiry'),
  ];

  String _existingDocumentName(String key) {
    final value = _existingDocumentValue(key);
    if (value is Map) {
      final text = _text(
        value['fileName'] ??
            value['originalName'] ??
            value['name'] ??
            value['key'] ??
            value['fileKey'] ??
            value['url'] ??
            value['fileUrl'],
      );
      return text.isEmpty ? 'select_image'.tr() : text.split('/').last;
    }
    final text = _text(value);
    return text.isEmpty ? 'select_image'.tr() : text.split('/').last;
  }

  String _existingDocumentUrl(String key) {
    return ImageUrlUtils.resolve(_existingDocumentValue(key));
  }

  dynamic _existingDocumentValue(String key) {
    final aliases = switch (key) {
      'registrationCardFile' => const [
        'registrationCardFile',
        'registrationCard',
        'registrationCardImage',
        'registrationCardImageKey',
        'registrationCardFileKey',
        'rcFile',
      ],
      'permitFile' => const [
        'permitFile',
        'permit',
        'permitImage',
        'permitImageKey',
        'permitFileKey',
      ],
      'pucFile' => const [
        'pucFile',
        'puc',
        'pucImage',
        'pucImageKey',
        'pucFileKey',
      ],
      _ => [key],
    };
    final sources = <Map<String, dynamic>>[
      context.read<VehicleProvider>().documents,
      if (widget.vehicle != null) widget.vehicle!,
    ];
    for (final source in sources) {
      for (final alias in aliases) {
        final value = source[alias];
        if (value != null && value.toString().trim().isNotEmpty) return value;
      }
    }
    return null;
  }
}

/// Surepass RC lookup result under the registration number.
class _RcResultCard extends StatelessWidget {
  const _RcResultCard({required this.rc});
  final RcVerification rc;

  @override
  Widget build(BuildContext context) {
    final color = rc.verified ? colorGreen : Colors.orange.shade700;
    String date(DateTime value) => DateFormat('dd/MM/yyyy').format(value);
    final rows = <(String, String)>[
      if (rc.rcStatus != null) ('rc_status', rc.rcStatus!),
      if (rc.makerModel != null) ('rc_maker_model', rc.makerModel!),
      if (rc.ownerName != null) ('rc_owner_name', rc.ownerName!),
      if (rc.fitnessValidUntil != null)
        ('rc_fitness_valid_until', date(rc.fitnessValidUntil!)),
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                rc.verified
                    ? Icons.verified_rounded
                    : Icons.warning_amber_rounded,
                color: color,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppLocalizedText(
                  (rc.verified ? 'rc_verified' : 'rc_not_active').tr(),
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular + 1,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          for (final (label, value) in rows) ...[
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: AppLocalizedText(
                    label.tr(),
                    style: const TextStyle(fontSize: Fonts.sizeRegular),
                  ),
                ),
                Flexible(
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      fontSize: Fonts.sizeRegular,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          AppLocalizedText(
            'rc_verify_note'.tr(),
            style: TextStyle(
              fontSize: Fonts.sizeRegular,
              color: colorRegularSubText,
            ),
          ),
        ],
      ),
    );
  }
}

/// The expiry rule for a vehicle being edited: expired (inactive for new
/// jobs until the renewed document is approved), expiring soon, or under
/// review.
class _ExpiryNotice extends StatelessWidget {
  const _ExpiryNotice(this.expiry);
  final VehicleExpiry expiry;

  static _ExpiryNotice? forVehicle(Map<String, dynamic> vehicle) {
    final expiry = VehicleExpiry.of(vehicle);
    return switch (expiry.state) {
      VehicleExpiryState.expired ||
      VehicleExpiryState.expiring ||
      VehicleExpiryState.underReview => _ExpiryNotice(expiry),
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final name = expiry.document?.labelKey.tr() ?? '';
    final date = expiry.expiresOn == null
        ? ''
        : DateFormat('dd MMM yyyy').format(expiry.expiresOn!);
    final body = switch (expiry.state) {
      VehicleExpiryState.expired => 'vehicle_expired_notice'.tr(
        args: [name, date],
      ),
      VehicleExpiryState.expiring => 'vehicle_expiring_notice'.tr(
        args: [name, date],
      ),
      _ => 'vehicle_review_notice'.tr(),
    };
    final color = expiry.color;
    return Container(
      key: ValueKey('vehicle-expiry-notice-${expiry.state.name}'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VehicleExpiryChip(expiry),
          const SizedBox(height: 6),
          AppLocalizedText(
            body,
            translate: false,
            style: TextStyle(
              fontSize: Fonts.sizeRegular,
              height: 1.4,
              color: colorregulartext,
            ),
          ),
        ],
      ),
    );
  }
}
