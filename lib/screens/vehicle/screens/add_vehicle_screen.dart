import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/constants/common_images.dart';
import '../../../core/routes/app_navigator.dart';
import '../../../core/routes/app_pages.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../kyc/provider/kyc_provider.dart';
import '../../kyc/widgets/kyc_form_components.dart';
import '../add_vehicle_tree.dart';
import '../provider/vehicle_provider.dart';
import '../vehicle_status.dart';
import '../vehicle_validators.dart';
import '../widgets/vehicle_flow_widgets.dart';
import '../../../core/constants/design_metrics.dart';

/// Add Vehicle, step by step (MOVEZO — Add Vehicle Flow):
/// 1 vehicle number · 2 RC verify (photo fallback) · 3 vehicle type ·
/// 4 sub-type · 5 body type (3W and trucks) · 6 fuel · 7 review and
/// undertaking · 8 confirmation (PENDING).
///
/// With [vehicle] it is Edit Vehicle: the same fields on one page (no
/// steps), filled from the API, saved with PATCH /vehicles/:id.
class AddVehicleScreen extends StatefulWidget {
  const AddVehicleScreen({super.key, this.onboarding = false, this.vehicle});

  /// Sign-up's vehicle step: Done continues to business details.
  final bool onboarding;

  /// The saved vehicle to edit (from the list); null adds a new one.
  final Map<String, dynamic>? vehicle;

  @override
  State<AddVehicleScreen> createState() => _AddVehicleScreenState();
}

enum _Step { number, rc, category, subType, body, fuel, review }

class _AddVehicleScreenState extends State<AddVehicleScreen> {
  final _registration = TextEditingController();
  var _step = _Step.number;
  bool _showError = false;

  // Step 2.
  bool _rcChecking = false;
  bool? _rcVerified;
  XFile? _rcPhoto;

  // Steps 3-6.
  VehicleCategory? _category;
  VehicleSubType? _subType;
  VehicleBody? _body;
  VehicleFuel? _fuel;

  // Step 7.
  bool _undertaking = false;

  // Step 8.
  bool _submitted = false;

  // Edit Vehicle.
  bool get _isEdit => widget.vehicle != null;
  String? get _vehicleId => widget.vehicle?['id']?.toString();

  /// The saved number: an unchanged number needs no new RC check.
  String _savedNumber = '';
  bool _loadingVehicle = false;

  /// The saved vehicle is verified: its type, model, body and fuel are
  /// shown selected and locked.
  bool _verified = false;

  /// The saved vehicle's RC is verified, and what it says (model, class,
  /// fuel) for the RC card.
  bool _savedRcVerified = false;
  Map<String, dynamic> _savedVehicle = const {};

  /// Editing with the saved, verified RC's number unchanged: nothing to
  /// upload or verify again.
  bool get _rcAlreadyVerified =>
      _isEdit && _savedRcVerified && _number == _savedNumber;

  /// Locked on a verified vehicle, once the section has a saved choice (a
  /// type the cards can't match is still picked by the driver).
  bool _locked(_Step step) =>
      _isEdit &&
      _verified &&
      switch (step) {
        _Step.category => _category != null,
        _Step.subType => _subType != null,
        _Step.body => _body != null,
        _Step.fuel => _fuel != null,
        _ => false,
      };

  @override
  void initState() {
    super.initState();
    if (widget.vehicle case final vehicle?) _prefill(vehicle);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final provider = context.read<VehicleProvider>();
      provider.clearRcVerification();
      final classes = provider.loadVehicleClasses();
      provider.loadTypes();
      // So a number the driver already added is refused.
      if (provider.vehicles.isEmpty) provider.loadVehicles();
      final kyc = context.read<KycProvider?>();
      if (kyc != null && !kyc.hasExistingKyc) kyc.refreshKycStatus();
      final id = _vehicleId;
      if (id == null) return;
      // The API's copy of the vehicle replaces the list's.
      setState(() => _loadingVehicle = true);
      final results = await Future.wait([provider.loadVehicle(id), classes]);
      if (!mounted) return;
      setState(() {
        _loadingVehicle = false;
        _prefill((results.first as Map<String, dynamic>?) ?? widget.vehicle!);
      });
    });
  }

  String _text(dynamic value) => value?.toString().trim() ?? '';

  static const _vehicleDetailKeys = [
    'vehicle',
    'details',
    'vehicleDetails',
    'vehicle_details',
    'rc',
    'rcDetails',
    'rc_details',
    'registrationCertificate',
    'verification',
    'rcVerification',
  ];

  List<Map<String, dynamic>> _vehicleSources(Map<String, dynamic> vehicle) {
    final sources = <Map<String, dynamic>>[vehicle];
    for (
      var index = 0;
      index < sources.length && sources.length < 16;
      index++
    ) {
      for (final key in _vehicleDetailKeys) {
        final nested = sources[index][key];
        if (nested is Map) sources.add(Map<String, dynamic>.from(nested));
      }
    }
    return sources;
  }

  String _apiText(dynamic value) {
    if (value is Map) {
      return _text(
        value['code'] ?? value['name'] ?? value['label'] ?? value['value'],
      );
    }
    return _text(value);
  }

  String _firstVehicleValue(
    List<Map<String, dynamic>> sources,
    List<String> keys,
  ) {
    for (final source in sources) {
      for (final key in keys) {
        final value = _apiText(source[key]);
        if (value.isNotEmpty && value.toLowerCase() != 'null') return value;
      }
    }
    return '';
  }

  bool _savedRcIsVerified(List<Map<String, dynamic>> sources) {
    var hasRcState = false;
    var verified = false;
    for (final source in sources) {
      for (final key in const ['rcVerified', 'isRcVerified']) {
        final value = source[key]?.toString().trim().toLowerCase();
        if (value == 'true' || value == 'false') {
          hasRcState = true;
          if (value == 'true') verified = true;
          if (value == 'false') return false;
        }
      }
      for (final key in const [
        'rcVerificationStatus',
        'rcStatus',
        'rc_status',
        'verificationStatus',
        'status',
      ]) {
        final value = _apiText(source[key]).toLowerCase();
        if (value.isEmpty) continue;
        const accepted = {
          'verified',
          'approved',
          'active',
          'success',
          'completed',
        };
        const rejected = {'rejected', 'failed', 'declined', 'invalid'};
        if (accepted.contains(value)) {
          hasRcState = true;
          verified = true;
        } else if (rejected.contains(value)) {
          return false;
        }
      }
    }
    // Some API versions report vehicle approval without a separate RC flag.
    return hasRcState ? verified : _verified;
  }

  /// Fills the fields from a saved vehicle: number, type, model, body, fuel.
  void _prefill(Map<String, dynamic> vehicle) {
    final sources = _vehicleSources(vehicle);
    final number = _firstVehicleValue(sources, const [
      'registrationNumber',
      'registration_number',
      'vehicleNumber',
      'vehicle_number',
    ]);
    _registration.text = number;
    _savedNumber = VehicleValidators.normalizeRegistration(number);
    _verified = VehicleStatus.of(vehicle) == VehicleStatus.verified;
    _savedVehicle = vehicle;
    _savedRcVerified = _savedRcIsVerified(sources);
    // The driver accepted the undertaking when adding the vehicle.
    _undertaking = true;
    final provider = context.read<VehicleProvider>();
    final code = _firstVehicleValue(sources, const [
      'vehicleClass',
      'vehicle_class',
      'vehicleTypeCode',
      'vehicle_type_code',
    ]);
    final subTypeKey = _firstVehicleValue(sources, const [
      'vehicleSubType',
      'vehicle_sub_type',
      'subType',
      'sub_type',
    ]);
    final typeText =
        '${provider.vehicleClassName(code)} $code $subTypeKey '
        '${_firstVehicleValue(sources, const ['vehicleType', 'vehicle_type', 'type'])} '
        '${_firstVehicleValue(sources, const ['model', 'makerModel', 'maker_model', 'vehicleName'])}';
    _subType = AddVehicleTree.subTypeFor(key: subTypeKey, typeText: typeText);
    _category =
        _subType?.category ??
        AddVehicleTree.categoryFromApi(
          _firstVehicleValue(sources, const [
            'vehicleCategory',
            'vehicle_category',
            'category',
          ]),
        ) ??
        AddVehicleTree.categoryFromRc(typeText);
    final fuel = AddVehicleTree.fuelFrom(
      _firstVehicleValue(sources, const ['fuelType', 'fuel_type', 'fuel']),
    );
    // A fuel this model doesn't run on is picked again.
    _fuel = fuel != null && (_subType?.fuels.contains(fuel) ?? true)
        ? fuel
        : null;
    _body = (_subType?.needsBodyType ?? true)
        ? AddVehicleTree.bodyFrom(
            _firstVehicleValue(sources, const [
              'bodyType',
              'body_type',
              'body',
            ]),
          )
        : null;
  }

  @override
  void dispose() {
    _registration.dispose();
    super.dispose();
  }

  List<_Step> get _steps => [
    _Step.number,
    _Step.rc,
    _Step.category,
    _Step.subType,
    if (_subType?.needsBodyType ?? _category != VehicleCategory.twoWheeler)
      _Step.body,
    _Step.fuel,
    _Step.review,
  ];

  String get _number =>
      VehicleValidators.normalizeRegistration(_registration.text);

  /// What is wrong with the typed number plate (a translation key), or null.
  String? get _numberError {
    final format = VehicleValidators.registrationNumber(_registration.text);
    if (format != null) {
      // An empty field asks for a plate in the same words.
      return format == 'required_field_message'
          ? 'invalid_registration_number'
          : format;
    }
    final taken =
        context.read<VehicleProvider?>()?.vehicles.any(
          (vehicle) =>
              vehicle['id']?.toString() != _vehicleId &&
              VehicleValidators.normalizeRegistration(
                    '${vehicle['registrationNumber'] ?? ''}',
                  ) ==
                  _number,
        ) ??
        false;
    return taken ? 'vehicle_already_registered' : null;
  }

  /// Why Continue can't go on yet (a translation key), or null.
  String? get _blocker => _blockerFor(_step);

  /// Edit Vehicle: the first field, in page order, that isn't ready.
  String? get _editBlocker =>
      _steps.map(_blockerFor).where((key) => key != null).firstOrNull;

  String? _blockerFor(_Step step) => switch (step) {
    _Step.number => _numberError,
    _Step.rc =>
      _rcChecking
          ? 'please_wait'
          // Editing: the saved number was checked when it was added.
          : _rcVerified == true ||
                _rcPhoto != null ||
                _rcAlreadyVerified ||
                (_isEdit && _number == _savedNumber)
          ? null
          : 'add_vehicle_rc_photo_required',
    _Step.category => _category == null ? 'add_vehicle_pick_type' : null,
    _Step.subType => _subType == null ? 'add_vehicle_pick_sub_type' : null,
    _Step.body => _body == null ? 'add_vehicle_pick_body' : null,
    _Step.fuel => _fuel == null ? 'add_vehicle_pick_fuel' : null,
    _Step.review => _undertaking ? null : 'add_vehicle_accept_undertaking',
  };

  void _go(_Step step) => setState(() {
    _step = step;
    _showError = false;
  });

  Future<void> _continue() async {
    final blocker = _blocker;
    if (blocker != null) {
      setState(() => _showError = true);
      // The number and RC photo show their error below the field.
      if (_step != _Step.number && _step != _Step.rc) _toast(blocker.tr());
      return;
    }
    if (_step == _Step.review) return _submit();
    final steps = _steps;
    final next = steps[steps.indexOf(_step) + 1];
    _go(next);
    if (next == _Step.rc) await _verifyRc();
  }

  void _back() {
    final steps = _steps;
    final index = steps.indexOf(_step);
    if (index <= 0) {
      // canPop is false (so back never skips steps): leave explicitly,
      // unless this is the only page (sign-up), where there is nowhere to go.
      final navigator = Navigator.of(context);
      if (navigator.canPop()) navigator.pop();
      return;
    }
    _go(steps[index - 1]);
  }

  /// Step 2: the RC lookup; on success the type, fuel and body are filled
  /// in where the RC is clear, on failure the RC photo is asked for.
  Future<void> _verifyRc() async {
    final provider = context.read<VehicleProvider>();
    setState(() {
      _rcChecking = true;
      _rcVerified = null;
    });
    final rc = await provider.verifyRc(_number);
    if (!mounted) return;
    setState(() {
      _rcChecking = false;
      _rcVerified = rc != null && rc.verified;
      if (rc == null) return;
      _category ??= AddVehicleTree.categoryFromRc(rc.vehicleClass);
      final subType = AddVehicleTree.subTypeFromRc(rc.vehicleClass);
      if (_subType == null &&
          subType != null &&
          (_category == null || subType.category == _category)) {
        _subType = subType;
        _category = subType.category;
      }
      _fuel ??= AddVehicleTree.fuelFrom(rc.fuelType);
      _body ??= AddVehicleTree.bodyFrom(rc.bodyType);
    });
  }

  /// The RC's fuel when it isn't one this sub-type allows (step 6 check).
  VehicleFuel? get _rcFuelMismatch {
    final rcFuel = AddVehicleTree.fuelFrom(
      context.read<VehicleProvider>().rcVerification?.fuelType,
    );
    final subType = _subType;
    if (rcFuel == null || subType == null) return null;
    return subType.fuels.contains(rcFuel) ? null : rcFuel;
  }

  /// POST /vehicles fields. The API rejects vehicleClass, capacityKg,
  /// licenseType and complianceUndertaking ("should not exist").
  Map<String, String> _fields(VehicleProvider provider) {
    final subType = _subType!;
    final fuel = _fuel!;
    return {
      'vehicleCategory': AddVehicleTree.apiCategory(subType.category),
      'vehicleSubType': subType.key,
      'registrationNumber': _number,
      'fuelType': AddVehicleTree.backendName(
        fuel,
        provider.fuelTypes.map(provider.typeName),
        AddVehicleTree.fuelLabel(fuel).tr(),
        AddVehicleTree.fuelFrom,
      ),
      if (subType.needsBodyType && _body != null)
        'bodyType': AddVehicleTree.backendName(
          _body!,
          provider.bodyTypes.map(provider.typeName),
          AddVehicleTree.bodyLabel(_body!).tr(),
          AddVehicleTree.bodyFrom,
        ),
    };
  }

  Future<void> _submit() async {
    final provider = context.read<VehicleProvider>();
    final fields = _fields(provider);
    final files = {
      if (_rcPhoto != null) 'registrationCardFile': _rcPhoto!.path,
    };
    final ok = _isEdit
        ? await provider.updateVehicle(
            vehicleId: _vehicleId!,
            fields: fields,
            files: files,
          )
        : await provider.addVehicle(fields: fields, files: files);
    if (!mounted) return;
    if (!ok) {
      _toast(provider.errorMessage ?? 'network_error'.tr());
      return;
    }
    if (_isEdit) {
      _toast('vehicle_updated'.tr(), success: true);
      Navigator.pop(context, true);
      return;
    }
    setState(() => _submitted = true);
  }

  /// Edit Vehicle's Submit: every field is checked at once.
  Future<void> _saveEdit() async {
    final blocker = _editBlocker;
    if (blocker != null) {
      setState(() => _showError = true);
      _toast(blocker.tr(args: ['registration_number'.tr()]));
      return;
    }
    await _submit();
  }

  void _done() {
    if (widget.onboarding) {
      AppNavigator.pushReplacement(context, Routes.onboardingBusinessDetails);
      return;
    }
    Navigator.pop(context, true);
  }

  void _toast(String message, {bool success = false}) =>
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: success
                ? Colors.green.shade700
                : Colors.red.shade700,
            content: AppLocalizedText(message),
          ),
        );

  @override
  Widget build(BuildContext context) {
    if (_submitted) {
      return _Confirmation(
        status: VehicleStatus.of(context.read<VehicleProvider>().addedVehicle),
        onDone: _done,
      );
    }
    final provider = context.watch<VehicleProvider>();
    if (_isEdit) return _buildEdit(provider);
    final steps = _steps;
    final index = steps.indexOf(_step);
    // Every back (app bar, phone button, gesture) steps back one step; only
    // step 1 leaves the screen.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: colorbackground,
        appBar: CommonAppBar(
          title: 'add_vehicle',
          subtitle: 'add_vehicle_step'.tr(
            namedArgs: {'step': '${index + 1}', 'total': '${steps.length}'},
          ),
          onBack: _back,
        ),
        body: Column(
          children: [
            VehicleStepBar(
              key: const ValueKey('add-vehicle-progress'),
              step: index + 1,
              total: steps.length,
            ),
            Expanded(
              child: ListView(
                key: ValueKey('add-vehicle-step-${_step.name}'),
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                children: _content(provider),
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
            child: Row(
              children: [
                if (index > 0) ...[
                  Expanded(
                    child: OutlinedButton(
                      key: const ValueKey('add-vehicle-back'),
                      onPressed: provider.isSubmitting ? null : _back,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        side: BorderSide(color: colorsecondary),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: AppLocalizedText('back'.tr()),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    key: const ValueKey('add-vehicle-continue'),
                    onPressed: provider.isSubmitting || _rcChecking
                        ? null
                        : _continue,
                    style: FilledButton.styleFrom(
                      backgroundColor: colorsecondary,
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: provider.isSubmitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : AppLocalizedText(
                            (_step == _Step.review ? 'submit' : 'continue')
                                .tr(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Edit Vehicle: every Add Vehicle field on one page, no steps.
  Widget _buildEdit(VehicleProvider provider) => Scaffold(
    backgroundColor: colorbackground,
    appBar: const CommonAppBar(
      title: 'edit_vehicle',
      subtitle: 'manage_vehicle_details',
    ),
    body: _loadingVehicle && _registration.text.isEmpty
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            key: const ValueKey('edit-vehicle-page'),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            children: [
              if (_loadingVehicle)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: LinearProgressIndicator(minHeight: 2),
                ),
              // The model needs a type, the fuels a model.
              for (final step in _steps) ...[
                if (step == _Step.category && _locked(step)) ...[
                  VehicleFlowNote(
                    key: const ValueKey('edit-vehicle-type-locked'),
                    icon: Icons.verified_rounded,
                    color: colorStatusGreen,
                    text: 'edit_vehicle_type_locked'.tr(),
                  ),
                  const SizedBox(height: 14),
                ],
                if (step != _Step.review &&
                    !(step == _Step.subType && _category == null) &&
                    !(step == _Step.fuel && _subType == null)) ...[
                  ..._contentFor(step, provider),
                  const SizedBox(height: 22),
                ],
              ],
              _undertakingTile(),
            ],
          ),
    bottomNavigationBar: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
        child: _primaryButton(
          key: const ValueKey('edit-vehicle-submit'),
          label: 'submit',
          provider: provider,
          onPressed: _saveEdit,
        ),
      ),
    ),
  );

  Widget _primaryButton({
    required Key key,
    required String label,
    required VehicleProvider provider,
    required VoidCallback onPressed,
  }) => FilledButton(
    key: key,
    onPressed: provider.isSubmitting || _rcChecking || _loadingVehicle
        ? null
        : onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: colorsecondary,
      minimumSize: const Size.fromHeight(48),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    child: provider.isSubmitting
        ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
        : AppLocalizedText(
            label.tr(),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
  );

  Widget _undertakingTile() => CheckboxListTile(
    key: const ValueKey('add-vehicle-undertaking'),
    value: _undertaking,
    onChanged: (value) => setState(() => _undertaking = value ?? false),
    controlAffinity: ListTileControlAffinity.leading,
    contentPadding: EdgeInsets.zero,
    title: AppLocalizedText(
      'add_vehicle_undertaking_title'.tr(),
      style: TextStyle(
        fontSize: Fonts.sizeBold,
        fontWeight: FontWeight.w700,
        color: colorregulartext,
      ),
    ),
    subtitle: AppLocalizedText(
      'add_vehicle_undertaking_body'.tr(),
      style: TextStyle(
        fontSize: Fonts.sizeRegular,
        color: _showError && !_undertaking
            ? themed(0xFFC62828)
            : colorRegularSubText,
      ),
    ),
  );

  List<Widget> _content(VehicleProvider provider) =>
      _contentFor(_step, provider);

  /// Edit Vehicle's RC section: verify on demand; an unchanged number needs
  /// nothing, a new one needs a verified RC or its photo.
  List<Widget> _editRcContent(VehicleProvider provider) => [
    VehicleFlowTitle('add_vehicle_rc_title', 'add_vehicle_rc_hint'),
    // Already verified: show it, no upload and no Verify RC button.
    if (_rcAlreadyVerified)
      _RcVerifiedCard(number: _number, provider: provider, saved: _savedVehicle)
    else if (_rcChecking)
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      )
    else if (_rcVerified == true)
      _RcVerifiedCard(number: _number, provider: provider)
    else ...[
      if (_rcVerified == false) ...[
        VehicleFlowNote(
          key: const ValueKey('add-vehicle-rc-manual'),
          icon: Icons.schedule_rounded,
          color: colorStatusAmber,
          text: 'add_vehicle_rc_manual'.tr(),
        ),
        const SizedBox(height: 14),
      ],
      KycUploadField(
        label: 'registration_card_image',
        fileName: _rcPhoto?.name ?? 'select_image'.tr(),
        onSelected: (file) => setState(() => _rcPhoto = file),
        errorText: _showError && _blockerFor(_Step.rc) != null
            ? 'add_vehicle_rc_photo_required'.tr()
            : null,
      ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerRight,
        child: OutlinedButton.icon(
          key: const ValueKey('edit-vehicle-verify-rc'),
          onPressed:
              VehicleValidators.registrationNumber(_registration.text) == null
              ? _verifyRc
              : null,
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: colorsecondary),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
            ),
          ),
          icon: const Icon(Icons.verified_outlined, size: 18),
          label: AppLocalizedText('verify_rc'.tr()),
        ),
      ),
    ],
  ];

  List<Widget> _contentFor(
    _Step step,
    VehicleProvider provider,
  ) => switch (step) {
    _Step.rc when _isEdit => _editRcContent(provider),
    _Step.number => [
      VehicleFlowTitle('add_vehicle_number_title', 'add_vehicle_number_hint'),
      VehiclePlatePreview(number: _number),
      KycTextField(
        label: 'registration_number',
        controller: _registration,
        hintText: 'GJ01AB1234',
        textCapitalization: TextCapitalization.characters,
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 ]')),
          LengthLimitingTextInputFormatter(13),
          UpperCaseTextFormatter(),
        ],
        onChanged: (_) => setState(() {
          // A new number needs a new RC check.
          _rcVerified = null;
          _rcPhoto = null;
        }),
        errorText: _showError ? _numberError?.tr() : null,
      ),
    ],
    _Step.rc => [
      VehicleFlowTitle('add_vehicle_rc_title', 'add_vehicle_rc_hint'),
      if (_rcChecking)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (_rcVerified == true)
        _RcVerifiedCard(number: _number, provider: provider)
      else ...[
        VehicleFlowNote(
          key: const ValueKey('add-vehicle-rc-manual'),
          icon: Icons.schedule_rounded,
          color: colorStatusAmber,
          text: 'add_vehicle_rc_manual'.tr(),
        ),
        const SizedBox(height: 14),
        KycUploadField(
          label: 'registration_card_image',
          fileName: _rcPhoto?.name ?? 'select_image'.tr(),
          onSelected: (file) => setState(() => _rcPhoto = file),
          errorText: _showError && _rcPhoto == null
              ? 'add_vehicle_rc_photo_required'.tr()
              : null,
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: _verifyRc,
          icon: const Icon(Icons.refresh_rounded),
          label: AppLocalizedText('add_vehicle_rc_retry'.tr()),
        ),
      ],
    ],
    _Step.category => [
      VehicleFlowTitle('add_vehicle_type_title', 'add_vehicle_type_hint'),
      for (final category in VehicleCategory.values)
        VehicleOptionCard(
          key: ValueKey('add-vehicle-cat-${category.name}'),
          icon: switch (category) {
            VehicleCategory.twoWheeler => Icons.two_wheeler_rounded,
            VehicleCategory.threeWheeler => Icons.electric_rickshaw_rounded,
            VehicleCategory.truck => Icons.local_shipping_rounded,
          },
          image: switch (category) {
            VehicleCategory.twoWheeler => CommonImages.bike,
            VehicleCategory.threeWheeler => CommonImages.threeWheeler,
            VehicleCategory.truck => CommonImages.truck,
          },
          label: AddVehicleTree.categoryLabel(category).tr(),
          selected: _category == category,
          onTap: _locked(_Step.category)
              ? null
              : () => setState(() {
                  if (_category != category) {
                    _subType = null;
                    _body = null;
                  }
                  _category = category;
                }),
        ),
    ],
    _Step.subType => [
      VehicleFlowTitle(
        'add_vehicle_sub_type_title',
        'add_vehicle_sub_type_hint',
      ),
      for (final subType in AddVehicleTree.of(_category!))
        VehicleOptionCard(
          key: ValueKey('add-vehicle-sub-${subType.key}'),
          image: switch (subType.category) {
            VehicleCategory.twoWheeler =>
              subType.key == 'scooter'
                  ? CommonImages.scooter
                  : CommonImages.bike,
            VehicleCategory.threeWheeler => CommonImages.threeWheeler,
            VehicleCategory.truck => CommonImages.truck,
          },
          icon: switch (subType.category) {
            VehicleCategory.twoWheeler => Icons.two_wheeler_rounded,
            VehicleCategory.threeWheeler => Icons.electric_rickshaw_rounded,
            VehicleCategory.truck => Icons.local_shipping_rounded,
          },
          label: subType.labelKey.tr(),
          selected: _subType == subType,
          onTap: _locked(_Step.subType)
              ? null
              : () => setState(() {
                  _subType = subType;
                  // Not offered for this sub-type: pick again.
                  if (_fuel != null && !subType.fuels.contains(_fuel)) {
                    _fuel = null;
                  }
                  if (!subType.needsBodyType) _body = null;
                }),
        ),
    ],
    _Step.body => [
      VehicleFlowTitle('add_vehicle_body_title', 'add_vehicle_body_hint'),
      for (final body in VehicleBody.values)
        VehicleOptionCard(
          key: ValueKey('add-vehicle-body-${body.name}'),
          icon: body == VehicleBody.open
              ? Icons.view_agenda_outlined
              : Icons.inventory_2_outlined,
          label: AddVehicleTree.bodyLabel(body).tr(),
          selected: _body == body,
          onTap: _locked(_Step.body)
              ? null
              : () => setState(() => _body = body),
        ),
    ],
    _Step.fuel => [
      VehicleFlowTitle('add_vehicle_fuel_title', 'add_vehicle_fuel_hint'),
      // Cross-check with the RC: its fuel isn't one this type runs on.
      if (_rcFuelMismatch case final rcFuel?) ...[
        VehicleFlowNote(
          key: const ValueKey('add-vehicle-fuel-mismatch'),
          icon: Icons.warning_amber_rounded,
          color: themed(0xFFC62828),
          text: 'add_vehicle_fuel_mismatch'.tr(
            args: [
              AddVehicleTree.fuelLabel(rcFuel).tr(),
              _subType!.labelKey.tr(),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
      for (final fuel in _subType!.fuels)
        VehicleOptionCard(
          key: ValueKey('add-vehicle-fuel-${fuel.name}'),
          icon: fuel == VehicleFuel.electric
              ? Icons.electric_bolt_rounded
              : Icons.local_gas_station_outlined,
          label: AddVehicleTree.fuelLabel(fuel).tr(),
          selected: _fuel == fuel,
          onTap: _locked(_Step.fuel)
              ? null
              : () => setState(() => _fuel = fuel),
        ),
    ],
    _Step.review => [
      VehicleFlowTitle('add_vehicle_review_title', 'add_vehicle_review_hint'),
      _Summary(
        rows: [
          ('registration_number', _number, _Step.number),
          (
            'add_vehicle_rc',
            (_rcVerified == true
                    ? 'add_vehicle_rc_verified'
                    : 'add_vehicle_rc_manual_short')
                .tr(),
            _Step.rc,
          ),
          (
            'add_vehicle_type',
            AddVehicleTree.categoryLabel(_category!).tr(),
            _Step.category,
          ),
          ('add_vehicle_sub_type', _subType!.labelKey.tr(), _Step.subType),
          if (_subType!.needsBodyType)
            (
              'add_vehicle_body',
              AddVehicleTree.bodyLabel(_body!).tr(),
              _Step.body,
            ),
          (
            'add_vehicle_fuel',
            AddVehicleTree.fuelLabel(_fuel!).tr(),
            _Step.fuel,
          ),
        ],
        onEdit: _go,
      ),
      const SizedBox(height: 16),
      _undertakingTile(),
    ],
  };
}

class _RcVerifiedCard extends StatelessWidget {
  const _RcVerifiedCard({
    required this.number,
    required this.provider,
    this.saved,
  });
  final String number;
  final VehicleProvider provider;

  /// Edit Vehicle: the saved vehicle, when its RC was verified before.
  final Map<String, dynamic>? saved;

  static String? _value(Map<String, dynamic>? data, List<String> keys) {
    for (final key in keys) {
      final value = data?[key]?.toString().trim() ?? '';
      if (value.isNotEmpty) return value;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final rc = provider.rcVerification;
    final savedRc = saved?['rc'] is Map
        ? Map<String, dynamic>.from(saved!['rc'] as Map)
        : saved?['rcDetails'] is Map
        ? Map<String, dynamic>.from(saved!['rcDetails'] as Map)
        : null;
    String? from(List<String> keys) =>
        _value(savedRc, keys) ?? _value(saved, keys);
    final model =
        rc?.makerModel ??
        from(['makerModel', 'maker_model', 'model', 'vehicleModel']);
    final savedClass = from(['vehicleClass', 'vehicleClassDescription']);
    final vehicleClass =
        rc?.vehicleClass ??
        (savedClass == null ? null : provider.vehicleClassName(savedClass));
    final fuel = rc?.fuelType ?? from(['fuelType', 'fuel']);
    final rows = [
      ('registration_number', number),
      if (model != null) ('add_vehicle_rc_model', model),
      if (vehicleClass != null) ('add_vehicle_rc_class', vehicleClass),
      if (fuel != null) ('add_vehicle_fuel', fuel),
    ];
    return Column(
      key: const ValueKey('add-vehicle-rc-verified'),
      children: [
        const SizedBox(height: 8),
        Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(
            color: colorStatusGreen.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.verified_rounded,
            size: 48,
            color: colorStatusGreen,
          ),
        ),
        const SizedBox(height: 12),
        AppLocalizedText(
          'add_vehicle_rc_verified'.tr(),
          style: TextStyle(
            fontFamily: Fonts.satoshiBold,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: colorregulartext,
          ),
        ),
        const SizedBox(height: 4),
        AppLocalizedText(
          'add_vehicle_rc_autofill'.tr(),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: Fonts.sizeRegular,
            color: colorRegularSubText,
          ),
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: colorSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colorAppBarButtonBorder),
          ),
          child: Column(
            children: [
              for (final (i, (label, value)) in rows.indexed) ...[
                if (i > 0) Divider(height: 1, color: colorAppBarButtonBorder),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: Row(
                    children: [
                      Expanded(
                        child: AppLocalizedText(
                          label.tr(),
                          style: TextStyle(
                            fontSize: Fonts.sizeRegular,
                            color: colorRegularSubText,
                          ),
                        ),
                      ),
                      Flexible(
                        child: AppLocalizedText(
                          value,
                          translate: false,
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontSize: Fonts.sizeRegular + 1,
                            fontWeight: FontWeight.w700,
                            color: colorregulartext,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Step 7: what will be submitted, each row editable.
class _Summary extends StatelessWidget {
  const _Summary({required this.rows, required this.onEdit});

  final List<(String, String, _Step)> rows;
  final ValueChanged<_Step> onEdit;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('add-vehicle-summary'),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: colorAppBarButtonBorder),
    ),
    child: Column(
      children: [
        for (final (i, (label, value, step)) in rows.indexed) ...[
          if (i > 0) Divider(height: 1, color: colorAppBarButtonBorder),
          InkWell(
            onTap: () => onEdit(step),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Row(
                children: [
                  Expanded(
                    child: AppLocalizedText(
                      label.tr(),
                      style: TextStyle(
                        fontSize: Fonts.sizeRegular + 0.5,
                        color: colorRegularSubText,
                      ),
                    ),
                  ),
                  AppLocalizedText(
                    value,
                    translate: false,
                    style: TextStyle(
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w700,
                      color: colorregulartext,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.edit_outlined, size: 16, color: colorsecondary),
                ],
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

/// Step 8: submitted; the text follows the vehicle's status in the API's
/// reply — verified, pending (until checked) or rejected.
class _Confirmation extends StatelessWidget {
  const _Confirmation({required this.status, required this.onDone});
  final VehicleStatus status;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const ValueKey('add-vehicle-confirmation'),
    backgroundColor: colorbackground,
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Spacer(),
            Icon(
              status == VehicleStatus.rejected
                  ? Icons.error_rounded
                  : Icons.check_circle_rounded,
              size: 72,
              color: status == VehicleStatus.rejected
                  ? status.color
                  : colorStatusGreen,
            ),
            const SizedBox(height: 14),
            AppLocalizedText(
              switch (status) {
                VehicleStatus.verified => 'add_vehicle_verified_title',
                VehicleStatus.pending => 'add_vehicle_submitted_title',
                VehicleStatus.rejected => 'add_vehicle_rejected_title',
              }.tr(),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: Fonts.satoshiBold,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: colorregulartext,
              ),
            ),
            const SizedBox(height: 6),
            AppLocalizedText(
              switch (status) {
                VehicleStatus.verified => 'add_vehicle_verified_body',
                VehicleStatus.pending => 'add_vehicle_submitted_body',
                VehicleStatus.rejected => 'add_vehicle_rejected_body',
              }.tr(),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: Fonts.sizeBold,
                color: colorRegularSubText,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              key: ValueKey('add-vehicle-${status.name}'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: status.color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(5),
              ),
              child: AppLocalizedText(
                'add_vehicle_${status.name}'.tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeRegular + 0.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                  color: status.color,
                ),
              ),
            ),
            const Spacer(),
            FilledButton(
              key: const ValueKey('add-vehicle-done'),
              onPressed: onDone,
              style: FilledButton.styleFrom(
                backgroundColor: colorsecondary,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    DesignMetrics.buttonRadius,
                  ),
                ),
              ),
              child: AppLocalizedText(
                'add_vehicle_done'.tr(),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
