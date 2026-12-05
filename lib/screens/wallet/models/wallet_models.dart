import 'package:flutter/material.dart';

/// Kinds of wallet activity; each has its own tab, icon and colour.
enum WalletTransactionType {
  referral,
  shipment,
  cashCollection,
  points,
  withdrawal,
  dues,
}

/// What a ledger entry was, for its title, subtitle and status.
enum WalletEntryKind {
  cashTrip,
  digitalTrip,
  withdrawalRequest,
  withdrawalPaid,
  withdrawalFailed,
  duesPayment,

  /// Dues lowered without the driver paying anything in, e.g. a fee set off
  /// against the wallet balance.
  duesAdjustment,
}

/// One wallet entry. [amount] is in rupees; [isPoints] amounts are points
/// (shown without ₹).
/// DA-10: the driver's earning mode for a trip.
enum EarningMode {
  /// Commission on every trip.
  a,

  /// A daily plan instead of commission.
  b;

  String get label => this == a ? 'Mode A' : 'Mode B';

  /// From the server: "A" / "commission" or "B" / "plan" / "subscription".
  static EarningMode? parse(Object? value) {
    final text = value?.toString().trim().toLowerCase() ?? '';
    if (text.isEmpty) return null;
    final key = text.replaceAll(RegExp('[^a-z]'), '').replaceFirst('mode', '');
    if (key == 'a' || key.contains('commission')) return a;
    if (key == 'b' || key.contains('plan') || key.contains('subscription')) {
      return b;
    }
    return null;
  }
}

/// DA-10: "Commission saved vs Mode A" this week: what Mode A would have
/// charged on the Mode B trips, less the plan cost of those days. Null
/// unless Mode B came out ahead.
num? commissionSavedThisWeek(
  List<WalletTransaction> transactions, {
  DateTime? now,
}) {
  final today = DateUtils.dateOnly(now ?? DateTime.now());
  final weekStart = today.subtract(Duration(days: today.weekday - 1));
  num wouldHavePaid = 0;
  final planCostByDay = <DateTime, num>{};
  for (final t in transactions) {
    if (t.earningMode != EarningMode.b) continue;
    final day = DateUtils.dateOnly(t.at);
    if (day.isBefore(weekStart) || day.isAfter(today)) continue;
    wouldHavePaid += t.modeACommission ?? 0;
    if (t.planCost case final cost?) planCostByDay[day] = cost;
  }
  final saved =
      wouldHavePaid - planCostByDay.values.fold<num>(0, (a, b) => a + b);
  return saved > 0 ? saved : null;
}

/// DA-10: the Mode B plan cost of the day [transactions] belong to.
num? planCostOfDay(List<WalletTransaction> transactions) {
  for (final t in transactions) {
    if (t.earningMode == EarningMode.b && t.planCost != null) {
      return t.planCost;
    }
  }
  return null;
}

class WalletTransaction {
  const WalletTransaction({
    required this.id,
    required this.type,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.at,
    this.isPoints = false,
    this.status = 'Delivered',
    this.shipmentId,
    this.counterparty,
    this.references = const {},
    this.earningMode,
    this.planCost,
    this.modeACommission,
    this.kind,
    this.platformDueDelta = 0,
    this.amountIsDue = false,
    this.reference,
    this.paidByUpi = false,
  });

  /// Null when the server's entry type isn't one of these: the row then
  /// shows [type]'s title and [subtitle].
  final WalletEntryKind? kind;

  /// How the entry changed the platform dues, in rupees: positive added
  /// dues, negative paid them off.
  final num platformDueDelta;

  /// [amount] shows the dues change, the entry having moved no balance.
  final bool amountIsDue;

  /// Short trip, request or payment number for the subtitle.
  final String? reference;

  /// A dues payment the server says was made by UPI.
  final bool paidByUpi;

  /// DA-10: how the trip was charged: Mode A (commission per trip) or
  /// Mode B (daily plan, no commission). Null when the server doesn't say.
  final EarningMode? earningMode;

  /// DA-10: the Mode B plan cost of that day, in rupees.
  final num? planCost;

  /// DA-10: the commission Mode A would have charged on this trip, in
  /// rupees (for "Commission saved vs Mode A").
  final num? modeACommission;

  final String id;
  final WalletTransactionType type;
  final String title;
  final String subtitle;

  /// Positive for credits, negative for debits.
  final num amount;
  final DateTime at;
  final bool isPoints;
  final String status;
  final String? shipmentId;

  /// The other side of a shipment transaction (driver/customer and route).
  final WalletParty? counterparty;

  /// Financial references from the server (payment, order, trip IDs…),
  /// shown on the details screen as label → value.
  final Map<String, String> references;

  bool get isCredit => amount >= 0;
}

class WalletParty {
  const WalletParty({
    required this.name,
    required this.vehicle,
    required this.orderId,
    required this.from,
    required this.to,
    required this.when,
    this.rating,
    this.trips,
    this.status = 'Finished',
  });
  final String name;
  final String vehicle;
  final String orderId;
  final String from;
  final String to;
  final String when;
  final double? rating;
  final int? trips;
  final String status;
}

class WalletSummary {
  const WalletSummary({
    required this.availableBalance,
    required this.points,
    required this.pointsValue,
    required this.referralEarnings,
    required this.outstanding,
    required this.negativeLimit,
    required this.freeShipmentsLeft,
    required this.minWithdrawal,
    required this.recent,
    this.schedule,
    this.payoutOptions = const [],
  });

  /// The payout schedule the driver picked; null before choosing.
  final PayoutSchedule? schedule;

  /// Same-day and weekly payout, each with its eligibility.
  final List<PayoutOption> payoutOptions;

  final num availableBalance;

  /// What to show as the balance: the server keeps the balance at zero while
  /// money is owed, which would hide the dues, so then it is shown negative.
  num get netBalance => availableBalance <= 0 && outstanding > 0
      ? -outstanding
      : availableBalance;

  /// The account is frozen once the balance reaches minus this much.
  static const freezeLimit = 100;

  /// Frozen: the dues must be paid before the driver can go online.
  bool get isFrozen => netBalance <= -freezeLimit;
  final int points;

  /// Rupee value of [points].
  final num pointsValue;
  final num referralEarnings;

  /// Amount owed from cash-collected shipments (positive number).
  final num outstanding;

  /// Most the wallet may go negative.
  final num negativeLimit;

  /// Shipments left in the "no charges" offer; 0 hides the banner.
  final int freeShipmentsLeft;
  final num minWithdrawal;
  final List<WalletTransaction> recent;
}

/// One shipment's part of the outstanding dues.
class DueItem {
  const DueItem({
    required this.party,
    required this.fare,
    required this.commissionLabel,
    required this.commission,
  });
  final WalletParty party;
  final num fare;
  final String commissionLabel;
  final num commission;
}

/// A saved payout account (bank or UPI) a withdrawal can go to.
class PayoutDestination {
  const PayoutDestination({
    required this.name,
    required this.masked,
    this.id,
    this.isUpi = false,
    this.isPrimary = false,
  });
  final String name;
  final String masked;

  /// The account's id, sent with the withdrawal when known.
  final String? id;
  final bool isUpi;

  /// Weekly settlement's account; selected first on Withdraw Money.
  final bool isPrimary;
}

enum PaymentMethodKind { upi, card, netBanking }

/// Result of a withdrawal or dues payment.
class WalletActionResult {
  const WalletActionResult({
    required this.success,
    required this.amount,
    this.pending = false,
  });
  final bool success;
  final num amount;

  /// Dues payment: Razorpay took it but the server hasn't confirmed it as
  /// captured yet (e.g. only authorized). Not shown as paid.
  final bool pending;
}

/// When settled earnings are paid out to the bank.
enum PayoutSchedule {
  sameDay('SAME_DAY'),
  weekly('WEEKLY');

  const PayoutSchedule(this.apiValue);

  /// The value the API uses ("SAME_DAY" / "WEEKLY").
  final String apiValue;

  static PayoutSchedule? parse(Object? value) {
    final key = value?.toString().toUpperCase().replaceAll(
      RegExp('[^A-Z]'),
      '',
    );
    return switch (key) {
      'SAMEDAY' => sameDay,
      'WEEKLY' => weekly,
      _ => null,
    };
  }
}

/// One payout schedule and whether the driver can use it now.
class PayoutOption {
  const PayoutOption({
    required this.schedule,
    required this.eligible,
    this.reasons = const [],
    this.minAmount,
    this.fee,
    this.nextCutoff,
  });

  final PayoutSchedule schedule;
  final bool eligible;

  /// Server reason codes when not eligible (e.g. "KYC_NOT_VERIFIED").
  final List<String> reasons;

  /// Rupees.
  final num? minAmount;
  final num? fee;
  final DateTime? nextCutoff;
}

/// A payout to the driver's bank (settlement), with its bank reference.
class WalletSettlement {
  const WalletSettlement({
    required this.id,
    required this.amount,
    required this.status,
    this.at,
    this.utr,
    this.method,
  });

  final String id;

  /// Rupees.
  final num amount;

  /// scheduled, processing, paid, failed, reversed or on_hold.
  final String status;
  final DateTime? at;

  /// Bank reference (UTR) once paid.
  final String? utr;
  final String? method;
}
