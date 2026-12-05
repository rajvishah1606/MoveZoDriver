import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../provider/vehicle_provider.dart';
import '../add_vehicle_tree.dart';
import '../vehicle_expiry.dart';
import '../vehicle_status.dart';
import 'add_vehicle_screen.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';
import '../../../core/widgets/movezo_dialog.dart';

class VehicleListScreen extends StatefulWidget {
  const VehicleListScreen({super.key});

  @override
  State<VehicleListScreen> createState() => _VehicleListScreenState();
}

class _VehicleListScreenState extends State<VehicleListScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<VehicleProvider>();
      provider.loadVehicles();
      // For the vehicle type names shown instead of their codes.
      if (provider.vehicleClasses.isEmpty) provider.loadVehicleClasses();
    });
  }

  Future<void> _open([Map<String, dynamic>? vehicle]) async {
    final changed = await Navigator.push<bool>(
      context,
      // Adding: the step-by-step Add Vehicle flow; editing: the same
      // fields on one page, filled from the API.
      MaterialPageRoute(builder: (_) => AddVehicleScreen(vehicle: vehicle)),
    );
    if (changed == true && mounted) {
      context.read<VehicleProvider>().loadVehicles();
    }
  }

  Future<void> _chooseVehicleToEdit(List<Map<String, dynamic>> vehicles) async {
    if (vehicles.isEmpty) {
      _message('no_vehicles'.tr(), false);
      return;
    }
    final provider = context.read<VehicleProvider>();
    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: vehicles.map((vehicle) {
            final registration =
                vehicle['registrationNumber']?.toString().trim() ?? '';
            final vehicleClass = provider.vehicleClassName(
              vehicle['vehicleClass']?.toString().trim() ?? '',
            );
            return ListTile(
              title: AppLocalizedText(
                registration.isEmpty ? vehicleClass : registration,
              ),
              subtitle: vehicleClass.isEmpty
                  ? null
                  : AppLocalizedText(vehicleClass),
              trailing: const AppIcon(CommonImages.pen),
              onTap: () => Navigator.pop(sheetContext, vehicle),
            );
          }).toList(),
        ),
      ),
    );
    if (selected != null && mounted) await _open(selected);
  }

  Future<void> _delete(Map<String, dynamic> vehicle) async {
    final id = vehicle['id']?.toString();
    if (id == null) return;
    final confirmed = await showMovezoDialog<bool>(
      context,
      title: 'delete_vehicle'.tr(),
      message: 'delete_vehicle_confirmation'.tr(),
      actions: [
        MovezoDialogAction(label: 'cancel'.tr(), value: false),
        MovezoDialogAction(label: 'delete'.tr(), value: true, primary: true),
      ],
    );
    if (confirmed != true || !mounted) return;
    final provider = context.read<VehicleProvider>();
    final success = await provider.deleteVehicle(id);
    if (!mounted) return;
    _message(
      success
          ? 'vehicle_deleted'.tr()
          : provider.errorMessage ?? 'network_error'.tr(),
      success,
    );
    if (success) provider.loadVehicles();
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
  Widget build(BuildContext context) {
    final provider = context.watch<VehicleProvider>();
    return Scaffold(
      backgroundColor: colorbackground,
      appBar: CommonAppBar(
        title: 'vehicle_list',
        subtitle: 'manage_vehicle_details',
        actionIcon: Icons.edit_outlined,
        onActionTap: () => _chooseVehicleToEdit(provider.vehicles),
      ),
      body: RefreshIndicator(
        onRefresh: provider.loadVehicles,
        child: provider.isLoading && provider.vehicles.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(25, 20, 25, 32),
                children: [
                  if (provider.expiring.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: themed(0xFFFFF4DB),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: AppLocalizedText(
                        'vehicle_documents_expiring'.tr(
                          args: [provider.expiring.length.toString()],
                        ),
                      ),
                    ),
                  if (provider.errorMessage != null &&
                      provider.vehicles.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: AppLocalizedText(
                        provider.errorMessage!,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                  if (provider.vehicles.isEmpty)
                    _EmptyVehicles(onAdd: () => _open())
                  else
                    ...provider.vehicles.map(
                      (vehicle) => _VehicleCard(
                        vehicle: vehicle,
                        onView: () => _open(vehicle),
                        onDelete: () => _delete(vehicle),
                      ),
                    ),
                ],
              ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(),
        backgroundColor: colorsecondary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: AppLocalizedText('add_vehicle'.tr()),
      ),
    );
  }
}

class _VehicleCard extends StatelessWidget {
  const _VehicleCard({
    required this.vehicle,
    required this.onView,
    required this.onDelete,
  });
  final Map<String, dynamic> vehicle;
  final VoidCallback onView;
  final VoidCallback onDelete;

  String _value(String key, [String fallback = '—']) {
    final value = vehicle[key]?.toString().trim() ?? '';
    return value.isEmpty ? fallback : value;
  }

  /// The model's name (e.g. Scooter), else the vehicle type's name, or the
  /// saved class capitalised when the vehicle types don't list it.
  String _classLabel(BuildContext context) {
    final subType = _value('vehicleSubType', '');
    for (final type in AddVehicleTree.subTypes) {
      if (type.key == subType) return type.labelKey.tr();
    }
    final code = _value('vehicleClass', '');
    if (code.isEmpty) {
      final category = AddVehicleTree.categoryFromApi(
        _value('vehicleCategory', ''),
      );
      if (category != null) return AddVehicleTree.categoryLabel(category).tr();
    }
    final name = context.watch<VehicleProvider>().vehicleClassName(code);
    if (name != code || code.isEmpty) return name;
    return code[0].toUpperCase() + code.substring(1);
  }

  /// 2 Wheeler, Three Wheeler or Truck: saved, from the model, or read
  /// from the vehicle type's name.
  VehicleCategory? _category(BuildContext context) {
    if (AddVehicleTree.categoryFromApi(_value('vehicleCategory', ''))
        case final category?) {
      return category;
    }
    final subType = _value('vehicleSubType', '');
    for (final type in AddVehicleTree.subTypes) {
      if (type.key == subType) return type.category;
    }
    final code = _value('vehicleClass', '');
    final name = context.read<VehicleProvider>().vehicleClassName(code);
    return AddVehicleTree.subTypeFor(typeText: '$name $code')?.category ??
        AddVehicleTree.categoryFromRc('$name $code');
  }

  /// "petrol" → "Petrol" (translated), else as saved. An EV model (its
  /// class, sub-type or [title]) is electric, whatever fuel the record
  /// carries.
  String _fuelLabel(String title) {
    final model =
        '$title ${_value('vehicleClass', '')} ${_value('vehicleSubType', '')}'
            .toLowerCase();
    final electric = RegExp(
      r'(^|[\s_-])(ev|electric)([\s_-]|$)',
    ).hasMatch(model);
    final fuel = electric
        ? VehicleFuel.electric
        : AddVehicleTree.fuelFrom(_value('fuelType', ''));
    return fuel == null
        ? _value('fuelType')
        : AddVehicleTree.fuelLabel(fuel).tr();
  }

  /// Whether this 2 wheeler is a bike (not a scooter): saved sub-type, else
  /// read from the model's name.
  bool _isBike(BuildContext context) {
    final subType = _value('vehicleSubType', '');
    if (subType.isNotEmpty) return subType == 'bike';
    final code = _value('vehicleClass', '');
    final name = context.read<VehicleProvider>().vehicleClassName(code);
    return AddVehicleTree.subTypeFor(typeText: '$name $code')?.key == 'bike';
  }

  /// The vehicle's photo: a bike or scooter for 2 wheelers, the truck
  /// otherwise.
  Widget _image(VehicleCategory? category, {bool bike = false}) =>
      category == null
      ? Center(
          child: AppIcon(
            CommonImages.tabler_truck,
            color: themed(0xFF1648FF),
            size: 34,
          ),
        )
      : Image.asset(
          category == VehicleCategory.twoWheeler
              ? (bike ? CommonImages.bike : CommonImages.scooter)
              : CommonImages.truck,
          key: ValueKey('vehicle-image-${bike ? 'bike' : category.name}'),
          fit: BoxFit.contain,
          // No bike photo shipped yet: show the scooter rather than a gap.
          errorBuilder: (_, _, _) =>
              Image.asset(CommonImages.scooter, fit: BoxFit.contain),
        );

  @override
  Widget build(BuildContext context) {
    final category = _category(context);
    final title = _classLabel(context);
    final type = category == null
        ? null
        : AddVehicleTree.categoryLabel(category).tr();
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: colorSurface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: themed(0xFFE7E7E7)),
      ),
      child: InkWell(
        onTap: onView,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 72,
                height: 56,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: themed(0xFFE7E7E7)),
                ),
                clipBehavior: Clip.antiAlias,
                child: _image(category, bike: _isBike(context)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppLocalizedText(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: Fonts.sizeBold,
                        color: colorregulartext,
                      ),
                    ),
                    const SizedBox(height: 4),
                    AppLocalizedText(
                      _value('registrationNumber'),
                      style: TextStyle(
                        fontSize: Fonts.sizeRegular,
                        color: colorregulartext,
                      ),
                    ),
                    AppLocalizedText(
                      // Vehicle type and fuel, e.g. "2 Wheeler · Petrol".
                      [
                        if (type != null && type != title) type,
                        _fuelLabel(title),
                      ].join(' · '),
                      style: TextStyle(
                        fontSize: Fonts.sizeRegular,
                        color: colorregulartext,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        // Verified only when every status says so.
                        VehicleStatusChip(VehicleStatus.of(vehicle)),
                        // Expiry rule: 30 / 7 / 1-day warning, inactive when
                        // expired (review is already the status above).
                        if (VehicleExpiry.of(vehicle) case final expiry
                            when expiry.state == VehicleExpiryState.expired ||
                                expiry.state == VehicleExpiryState.expiring)
                          VehicleExpiryChip(expiry),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (value) =>
                    value == 'delete' ? onDelete() : onView(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'view',
                    child: AppLocalizedText('view_edit'.tr()),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: AppLocalizedText(
                      'delete'.tr(),
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyVehicles extends StatelessWidget {
  const _EmptyVehicles({required this.onAdd});
  final VoidCallback onAdd;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.only(top: 100),
      child: Column(
        children: [
          AppIcon(
            CommonImages.tabler_truck,
            size: 64,
            color: themed(0xFF9A9A9A),
          ),
          const SizedBox(height: 12),
          AppLocalizedText('no_vehicles'.tr()),
          TextButton(
            onPressed: onAdd,
            child: AppLocalizedText('add_vehicle'.tr()),
          ),
        ],
      ),
    ),
  );
}
