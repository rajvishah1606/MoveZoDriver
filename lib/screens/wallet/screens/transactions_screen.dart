import 'package:movezodriver/core/constants/launch_scope.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' as intl;
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../models/wallet_models.dart';
import '../provider/wallet_provider.dart';
import '../widgets/wallet_components.dart';
import 'transaction_details_screen.dart';

/// All wallet activity, grouped by day, with one tab per type.
class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key, this.initialTab = 0});

  /// Index into [tabs].
  final int initialTab;

  static const tabs = <(String, WalletTransactionType?)>[
    ('wallet_tab_all', null),
    ('wallet_tab_shipments', WalletTransactionType.shipment),
    ('wallet_tab_referrals', WalletTransactionType.referral),
    ('wallet_tab_points', WalletTransactionType.points),
    // No withdrawals in Phase 1 (LaunchScope); later tabs keep their index.
    if (LaunchScope.withdrawals)
      ('wallet_tab_withdrawals', WalletTransactionType.withdrawal),
    ('wallet_tab_dues', WalletTransactionType.dues),
  ];

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  late int _tab = widget.initialTab.clamp(
    0,
    TransactionsScreen.tabs.length - 1,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  void _load() => context.read<WalletProvider>().loadTransactions(
    type: TransactionsScreen.tabs[_tab].$2,
  );

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<WalletProvider>();
    // Newest day first, keeping each day's own order.
    final days = <DateTime, List<WalletTransaction>>{};
    for (final t in provider.transactions) {
      days.putIfAbsent(DateUtils.dateOnly(t.at), () => []).add(t);
    }
    return Scaffold(
      backgroundColor: colorbackground,
      appBar: const CommonAppBar(
        title: 'wallet_transactions_title',
        subtitle: 'wallet_transactions_subtitle',
        actionIcon: Icons.filter_alt_outlined,
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(25, 16, 25, 0),
        child: WalletCard(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
          child: Column(
            children: [
              SizedBox(
                height: 30,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: TransactionsScreen.tabs.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 4),
                  itemBuilder: (context, i) {
                    final selected = i == _tab;
                    return InkWell(
                      onTap: () {
                        setState(() => _tab = i);
                        _load();
                      },
                      borderRadius: BorderRadius.circular(4),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: selected ? primaryGradient : null,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: AppLocalizedText(
                          TransactionsScreen.tabs[i].$1.tr(),
                          style: TextStyle(
                            fontSize: Fonts.sizeRegular - 1,
                            fontWeight: FontWeight.w600,
                            color: selected ? Colors.white : colorregulartext,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              Expanded(
                child: provider.isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : days.isEmpty
                    ? Center(
                        child: AppLocalizedText(
                          'wallet_no_transactions'.tr(),
                          style: TextStyle(color: colorRegularSubText),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(10, 10, 10, 24),
                        children: [
                          // DA-10: the week's saving when Mode B paid off.
                          if (commissionSavedThisWeek(provider.transactions)
                              case final saved?) ...[
                            const SizedBox(height: 4),
                            CommissionSavedCard(amount: saved),
                          ],
                          for (final entry in days.entries) ...[
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                  child: AppLocalizedText(
                                    intl.DateFormat(
                                      'd MMM yyyy',
                                    ).format(entry.key),
                                    translate: false,
                                    style: TextStyle(
                                      fontSize: Fonts.sizeRegular,
                                      fontWeight: FontWeight.w600,
                                      color: themed(0xFF6B7489),
                                    ),
                                  ),
                                ),
                                AppLocalizedText(
                                  'wallet_transaction_count'.tr(
                                    args: ['${entry.value.length}'],
                                  ),
                                  style: TextStyle(
                                    fontSize: Fonts.sizeRegular - 1.5,
                                    color: themed(0xFF6B7489),
                                  ),
                                ),
                              ],
                            ),
                            // DA-10: a Mode B day's plan cost, once.
                            if (planCostOfDay(entry.value) case final cost?)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: AppLocalizedText(
                                  'wallet_plan_cost'.tr(
                                    args: ['₹${formatRupees(cost)}'],
                                  ),
                                  key: ValueKey('plan-cost-${entry.key}'),
                                  translate: false,
                                  style: TextStyle(
                                    fontSize: Fonts.sizeRegular - 0.5,
                                    fontWeight: FontWeight.w600,
                                    color: colorStatusGreen,
                                  ),
                                ),
                              ),
                            for (final (i, t) in entry.value.indexed) ...[
                              if (i > 0)
                                Divider(height: 1, color: themed(0xFFEFEFEF)),
                              TransactionTile(
                                transaction: t,
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => TransactionDetailsScreen(
                                      transaction: t,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
