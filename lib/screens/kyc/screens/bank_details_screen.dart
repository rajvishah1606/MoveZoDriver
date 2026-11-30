import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/routes/app_navigator.dart';
import '../../../core/routes/app_pages.dart';
import '../provider/bank_details_provider.dart';
import '../widgets/kyc_form_components.dart';
import '../widgets/payout_account_fields.dart';

class BankDetailsScreen extends StatefulWidget {
  const BankDetailsScreen({super.key});

  @override
  State<BankDetailsScreen> createState() => _BankDetailsScreenState();
}

class _BankDetailsScreenState extends State<BankDetailsScreen> {
  /// Inline field errors appear after the first Next attempt.
  bool _showValidation = false;

  @override
  void initState() {
    super.initState();
    // A UPI ID's registered phone is the login phone.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<BankDetailsProvider>().loadLoginPhone(),
    );
  }

  void _error(BuildContext context, String message) =>
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: AppLocalizedText(message),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.red.shade700,
          ),
        );

  Future<void> _submit(
    BuildContext context,
    BankDetailsProvider provider,
  ) async {
    setState(() => _showValidation = true);
    if (provider.firstError case (final key, final label)?) {
      _error(context, key.tr(args: [label.tr()]));
      return;
    }
    final success = await provider.submit();
    if (!context.mounted) return;
    if (!success) {
      _error(context, provider.errorMessage ?? 'network_error'.tr());
      return;
    }
    provider.resetForm();
    AppNavigator.pushReplacement(context, Routes.vehicleDetails);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<BankDetailsProvider>();
    return KycFormPage(
      title: 'bank_details',
      subtitle: 'bank_details_subtitle',
      showLogo: false,
      isLoading: provider.isLoading,
      onBack: provider.resetForm,
      onSkip: () {
        provider.resetForm();
        AppNavigator.pushAndRemoveUntil(context, Routes.driverHome);
      },
      onNext: () => _submit(context, provider),
      children: [
        // Bank / UPI tabs, same design as the KYC tabs.
        KycMethodTabs(
          key: const ValueKey('payout-method-tabs'),
          selectedIndex: provider.method.index,
          labels: ['bank_details'.tr(), 'upi_details'.tr()],
          icons: const [Icons.account_balance_outlined, Icons.qr_code_rounded],
          onChanged: (index) {
            if (provider.isLoading) return;
            provider.setMethod(PayoutMethod.values[index]);
          },
        ),
        const SizedBox(height: 15),
        PayoutAccountFields(
          provider: provider,
          showValidation: _showValidation,
          onChanged: () => setState(() {}),
        ),
      ],
    );
  }
}
