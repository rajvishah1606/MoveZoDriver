import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/constants/common_images.dart';
import '../../../core/constants/design_metrics.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/responsive_body.dart';
import '../models/saved_address.dart';
import '../provider/saved_addresses_provider.dart';
import '../widgets/address_form_sheet.dart';

class SavedAddressesScreen extends StatefulWidget {
  const SavedAddressesScreen({super.key});

  @override
  State<SavedAddressesScreen> createState() => _SavedAddressesScreenState();
}

class _SavedAddressesScreenState extends State<SavedAddressesScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<SavedAddressesProvider>().load(),
    );
  }

  void _toast(String message, {bool success = true}) {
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

  Future<void> _add() async {
    final provider = context.read<SavedAddressesProvider>();
    final address = await showAddressFormSheet(context);
    if (address == null || !mounted) return;
    final ok = await provider.add(address);
    if (!mounted) return;
    _toast(
      ok
          ? 'address_added_success'.tr()
          : (provider.error ?? 'network_error').tr(),
      success: ok,
    );
  }

  Future<void> _delete(SavedAddress address) async {
    final provider = context.read<SavedAddressesProvider>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: AppLocalizedText('delete_address'.tr()),
        content: AppLocalizedText('delete_address_confirmation'.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: AppLocalizedText('cancel'.tr()),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
              ),
            ),
            child: AppLocalizedText('delete'.tr()),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ok = await provider.delete(address.id);
    if (!mounted) return;
    _toast(
      ok ? 'address_deleted'.tr() : (provider.error ?? 'network_error').tr(),
      success: ok,
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SavedAddressesProvider>();
    return Scaffold(
      backgroundColor: colorbackground,
      appBar: const CommonAppBar(
        title: 'saved_addresses',
        subtitle: 'addresses_subtitle',
      ),
      body: ResponsiveBody(
        child: RefreshIndicator(
          onRefresh: provider.load,
          child: provider.isLoading && provider.addresses.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(25, 20, 25, 96),
                  children: [
                    if (provider.addresses.isEmpty)
                      _EmptyState(
                        message: (provider.error ?? 'no_saved_addresses').tr(),
                      )
                    else
                      for (final address in provider.addresses)
                        _AddressCard(
                          address: address,
                          onDelete: () => _delete(address),
                          onMakeDefault: address.isDefault
                              ? null
                              : () => provider.setDefault(address.id),
                        ),
                  ],
                ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: provider.isSaving ? null : _add,
        backgroundColor: colorsecondary,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
        ),
        icon: const Icon(Icons.add),
        label: AppLocalizedText('add_address'.tr()),
      ),
    );
  }
}

class _AddressCard extends StatelessWidget {
  const _AddressCard({
    required this.address,
    required this.onDelete,
    required this.onMakeDefault,
  });

  final SavedAddress address;
  final VoidCallback onDelete;
  final VoidCallback? onMakeDefault;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: themed(0xFFE7E7E7)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: iconSurface, shape: BoxShape.circle),
          child: Image.asset(CommonImages.Map_Point),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AppLocalizedText(
                    address.label,
                    translate: false,
                    style: TextStyle(
                      fontFamily: Fonts.satoshiBold,
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w700,
                      color: colorregulartext,
                    ),
                  ),
                  if (address.isDefault) const _Pill('default_address'),
                ],
              ),
              const SizedBox(height: 3),
              AppLocalizedText(
                address.fullAddress,
                translate: false,
                style: TextStyle(
                  fontFamily: Fonts.satoshiRegular,
                  fontSize: Fonts.sizeRegular,
                  color: colorRegularSubText,
                ),
              ),
              if (onMakeDefault != null)
                TextButton(
                  onPressed: onMakeDefault,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: AppLocalizedText('set_as_default_address'.tr()),
                ),
            ],
          ),
        ),
        IconButton(
          onPressed: onDelete,
          tooltip: 'delete'.tr(),
          icon: const Icon(Icons.delete_outline_rounded, size: 20),
          color: Colors.red.shade600,
        ),
      ],
    ),
  );
}

class _Pill extends StatelessWidget {
  const _Pill(this.labelKey);
  final String labelKey;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: colorsecondary.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(4),
    ),
    child: AppLocalizedText(
      labelKey.tr(),
      style: TextStyle(
        fontFamily: Fonts.satoshiBold,
        fontSize: 10,
        color: colorsecondary,
      ),
    ),
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 64),
    child: Column(
      children: [
        Image.asset(CommonImages.Map_Point, width: 40, height: 40),
        const SizedBox(height: 12),
        AppLocalizedText(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: Fonts.satoshiRegular,
            fontSize: Fonts.sizeRegular,
            color: colorRegularSubText,
          ),
        ),
      ],
    ),
  );
}
