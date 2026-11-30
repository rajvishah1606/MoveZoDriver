import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../driver/provider/driver_socket_provider.dart';
import '../screens/shifting_driver_screen.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';

class ShiftingJobsSection extends StatelessWidget {
  const ShiftingJobsSection({super.key});
  @override
  Widget build(BuildContext context) {
    final provider = context.watch<DriverSocketProvider>().shifting;
    final items = [...provider.jobs, ...provider.offers];
    if (items.isEmpty && provider.errorMessage == null) {
      return const SizedBox.shrink();
    }
    return Column(
      children: [
        for (final item in items)
          Card(
            child: ListTile(
              title: AppLocalizedText(item.title),
              subtitle: AppLocalizedText(
                '${item.details.pickupAddress}\n${item.details.dropAddress}',
                translate: false,
              ),
              trailing: const AppIcon(CommonImages.Arrow_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ShiftingDriverScreen(initial: item),
                ),
              ),
            ),
          ),
        if (provider.errorMessage != null)
          TextButton(
            onPressed: provider.isRefreshing ? null : provider.refresh,
            child: AppLocalizedText('${provider.errorMessage} — Retry'),
          ),
      ],
    );
  }
}
