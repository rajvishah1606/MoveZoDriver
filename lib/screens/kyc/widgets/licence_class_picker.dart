import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../../core/widgets/movezo_surface_card.dart';
import '../../vehicle/provider/vehicle_provider.dart';
import '../provider/kyc_provider.dart';

/// The classes printed on the driver's licence (KYC `drivingLicenceTypes`,
/// e.g. LMV-TR, MGV), picked as chips. Several can be picked; a vehicle's
/// licence type must be one of them.
class LicenceClassPicker extends StatefulWidget {
  const LicenceClassPicker({super.key, this.errorText, this.onChanged});

  /// Shown under the chips (already translated).
  final String? errorText;
  final VoidCallback? onChanged;

  @override
  State<LicenceClassPicker> createState() => _LicenceClassPickerState();
}

class _LicenceClassPickerState extends State<LicenceClassPicker> {
  @override
  void initState() {
    super.initState();
    // The vehicle types' licence types are offered too.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final vehicles = context.read<VehicleProvider?>();
      if (vehicles != null &&
          vehicles.vehicleClasses.isEmpty &&
          !vehicles.isLoadingVehicleClasses) {
        vehicles.loadVehicleClasses();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final kyc = context.watch<KycProvider>();
    final vehicles = context.watch<VehicleProvider?>();
    final selected = kyc.selectedLicenceTypes;
    return Column(
      key: const ValueKey('licence-class-picker'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppLocalizedText(
          'licence_classes'.tr(),
          style: TextStyle(
            fontSize: Fonts.sizeRegular + 1,
            fontWeight: FontWeight.w600,
            color: colorregulartext,
          ),
        ),
        const SizedBox(height: 4),
        AppLocalizedText(
          'licence_classes_hint'.tr(),
          style: TextStyle(
            fontSize: Fonts.sizeRegular,
            color: colorRegularSubText,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final type in kyc.licenceClassChoices(
              vehicles?.allLicenseTypes ?? const [],
            ))
              FilterChip(
                key: ValueKey('licence-class-$type'),
                label: Text(type),
                selected: selected.contains(type),
                selectedColor: colorsecondary.withValues(alpha: 0.18),
                checkmarkColor: colorsecondary,
                onSelected: (_) {
                  kyc.toggleLicenceType(type);
                  widget.onChanged?.call();
                },
              ),
          ],
        ),
        if (widget.errorText != null) ...[
          const SizedBox(height: 6),
          AppLocalizedText(
            widget.errorText!,
            style: TextStyle(fontSize: Fonts.sizeRegular, color: error),
          ),
        ],
      ],
    );
  }
}

/// The licence classes saved on a verified licence, with Edit. Saving new
/// classes resets the licence verification on the server, so the licence
/// is verified again straight after ([KycProvider.updateLicenceTypes]).
class LicenceClassesCard extends StatelessWidget {
  const LicenceClassesCard({super.key, this.onChanged});

  /// After the classes were saved (verified again or not).
  final VoidCallback? onChanged;

  Future<void> _edit(BuildContext context) async {
    final kyc = context.read<KycProvider>();
    kyc.resetLicenceTypes();
    final result = await showModalBottomSheet<String?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colorSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => ChangeNotifierProvider.value(
        value: kyc,
        child: const _EditLicenceClassesSheet(),
      ),
    );
    // Cancelled: back to what is saved.
    if (result == null) {
      kyc.resetLicenceTypes();
      return;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: AppLocalizedText(
            result.isEmpty
                ? 'licence_classes_saved'.tr()
                : '${'licence_classes_reverify_failed'.tr()} ${result.tr()}',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final kyc = context.watch<KycProvider>();
    final saved = kyc.savedLicenceTypes;
    return MovezoSurfaceCard(
      key: const ValueKey('licence-classes-card'),
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.badge_outlined, size: 20, color: colorsecondary),
              const SizedBox(width: 8),
              Expanded(
                child: AppLocalizedText(
                  'licence_classes'.tr(),
                  style: TextStyle(
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
              ),
              TextButton(
                key: const ValueKey('licence-classes-edit'),
                onPressed: kyc.isLoading ? null : () => _edit(context),
                child: AppLocalizedText('edit'.tr()),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (saved.isEmpty)
            AppLocalizedText(
              'licence_classes_missing'.tr(),
              style: TextStyle(
                fontSize: Fonts.sizeRegular,
                color: Colors.orange.shade800,
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final type in saved)
                  Chip(label: Text(type), visualDensity: VisualDensity.compact),
              ],
            ),
        ],
      ),
    );
  }
}

/// Pops '' when saved and verified again, an error (translation key or
/// message) when saved but not verified, or null when cancelled.
class _EditLicenceClassesSheet extends StatefulWidget {
  const _EditLicenceClassesSheet();

  @override
  State<_EditLicenceClassesSheet> createState() =>
      _EditLicenceClassesSheetState();
}

class _EditLicenceClassesSheetState extends State<_EditLicenceClassesSheet> {
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    final kyc = context.read<KycProvider>();
    if (kyc.drivingLicenceTypesErrorKey case final error?) {
      setState(() => _error = error);
      return;
    }
    if (!kyc.licenceTypesChanged) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await kyc.updateLicenceTypes();
    if (!mounted) return;
    Navigator.pop(context, result ?? '');
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LicenceClassPicker(
            errorText: _error?.tr(),
            onChanged: () => setState(() => _error = null),
          ),
          const SizedBox(height: 12),
          AppLocalizedText(
            'licence_classes_reverify_note'.tr(),
            style: TextStyle(
              fontSize: Fonts.sizeRegular,
              color: Colors.orange.shade800,
            ),
          ),
          const SizedBox(height: 16),
          MovezoPrimaryButton(
            key: const ValueKey('licence-classes-save'),
            label: 'save_changes'.tr(),
            loading: _saving,
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    ),
  );
}
