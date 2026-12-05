import '../models/wallet_models.dart';

/// Wallet data source: [ApiWalletRepository] (the driver wallet API), or
/// [SampleWalletRepository] for design previews.
abstract class WalletRepository {
  Future<WalletSummary> summary();

  /// All transactions, newest first; [type] filters to one tab.
  Future<List<WalletTransaction>> transactions({WalletTransactionType? type});
  Future<List<DueItem>> dues();
  Future<List<PayoutDestination>> payoutAccounts();
  Future<WalletActionResult> withdraw(num amount, PayoutDestination to);

  /// [contact] and [email] (the driver's own) are filled into Checkout.
  Future<WalletActionResult> payDues(
    num amount,
    PaymentMethodKind method, {
    String? contact,
    String? email,
  });

  /// Saves the payout schedule; returns each schedule's eligibility.
  Future<List<PayoutOption>> setPayoutSchedule(PayoutSchedule schedule);

  /// Payouts to the bank, newest first.
  Future<List<WalletSettlement>> settlements();

  /// Reports a problem, optionally about one transaction or settlement.
  Future<void> reportIssue({
    required String message,
    String? transactionId,
    String? settlementId,
  });
}

/// Sample data matching the Figma designs. NOT real balances: shown until
/// the backend provides wallet endpoints.
class SampleWalletRepository implements WalletRepository {
  const SampleWalletRepository();

  /// DA-05: every sample card is its own trip (customer, route, order), so
  /// no two cards look the same.
  static const _trips = [
    (
      'Mahesh Y.',
      'Pickup Truck • Up to 1500 kg',
      'ORD-458921',
      'Ahmedabad Warehouse',
      'Mumbai Delivery Hub',
      4.8,
      240,
    ),
    (
      'Priya S.',
      'Tata Ace • Up to 750 kg',
      'ORD-459310',
      'Navrangpura',
      'Satellite',
      4.6,
      58,
    ),
    (
      'Rakesh P.',
      'Eicher 14ft • Up to 4000 kg',
      'ORD-459877',
      'Sanand GIDC',
      'Vadodara Port Road',
      4.9,
      312,
    ),
    (
      'Ayesha K.',
      '3-Wheeler • Up to 500 kg',
      'ORD-460142',
      'Maninagar',
      'Vastrapur',
      4.4,
      17,
    ),
    (
      'Harshad M.',
      'Pickup 8ft • Up to 1250 kg',
      'ORD-460508',
      'Naroda',
      'Gandhinagar Sector 21',
      4.7,
      96,
    ),
    (
      'Neha T.',
      'Bike • Up to 20 kg',
      'ORD-460733',
      'Bodakdev',
      'Thaltej',
      4.5,
      33,
    ),
  ];

  static WalletParty _party(int i, String when) {
    final (name, vehicle, orderId, from, to, rating, trips) =
        _trips[i % _trips.length];
    return WalletParty(
      name: name,
      vehicle: vehicle,
      orderId: orderId,
      from: from,
      to: to,
      when: when,
      rating: rating,
      trips: trips,
    );
  }

  /// One day of activity; [seed] picks different trips for each day.
  static List<WalletTransaction> _day(DateTime day, int seed) {
    final base = (seed - 1) * 3;
    final referral = _party(base, 'Today • 10:30 AM');
    final shipment = _party(base + 1, 'Today • 02:15 PM');
    final dues = _party(base + 2, 'Today • 04:00 PM');
    return [
      WalletTransaction(
        id: 'TXN1621278196$seed',
        type: WalletTransactionType.referral,
        title: 'Referral Bonus',
        subtitle: '${referral.name} • 1st shipment',
        amount: 50,
        isPoints: true,
        at: day.add(const Duration(hours: 10, minutes: 30)),
        shipmentId: referral.orderId,
        counterparty: referral,
      ),
      WalletTransaction(
        id: 'TXN1621278197$seed',
        type: WalletTransactionType.shipment,
        title: 'Shipment Payment',
        subtitle: shipment.orderId,
        amount: 880 + seed * 115,
        at: day.add(const Duration(hours: 14, minutes: 15)),
        shipmentId: shipment.orderId,
        counterparty: shipment,
      ),
      WalletTransaction(
        id: 'TXN1621278198$seed',
        type: WalletTransactionType.cashCollection,
        title: 'Cash Collection (Dues)',
        subtitle: dues.orderId,
        amount: -(640 + seed * 90),
        at: day.add(const Duration(hours: 15, minutes: 5)),
        shipmentId: dues.orderId,
        counterparty: dues,
      ),
      WalletTransaction(
        id: 'TXN1621278199$seed',
        type: WalletTransactionType.points,
        title: 'Points Redeemed',
        subtitle: '${seed * 500} points = ₹${seed * 50}',
        amount: seed * 50,
        isPoints: true,
        at: day.add(const Duration(hours: 15, minutes: 40)),
      ),
      WalletTransaction(
        id: 'TXN1621278200$seed',
        type: WalletTransactionType.withdrawal,
        title: 'Withdrawal',
        subtitle: 'To Bank Account • XXXX 4123',
        amount: -(500 * seed),
        at: day.add(const Duration(hours: 17, minutes: 10)),
      ),
      WalletTransaction(
        id: 'TXN1621278201$seed',
        type: WalletTransactionType.dues,
        title: 'Dues Settled',
        subtitle: 'Movezo Commission (10%) • ${dues.orderId}',
        amount: -(64 + seed * 9),
        at: day.add(const Duration(hours: 18)),
        shipmentId: dues.orderId,
        counterparty: dues,
      ),
    ];
  }

  static List<WalletTransaction> get _all =>
      [..._day(DateTime(2026, 10, 15), 1), ..._day(DateTime(2026, 10, 14), 2)]
        ..sort((a, b) => b.at.compareTo(a.at));

  @override
  Future<WalletSummary> summary() async => WalletSummary(
    availableBalance: 1420,
    points: 2500,
    pointsValue: 250,
    referralEarnings: 100,
    outstanding: 80,
    negativeLimit: 250,
    freeShipmentsLeft: 15,
    minWithdrawal: 250,
    recent: _all.take(5).toList(),
  );

  @override
  Future<List<WalletTransaction>> transactions({
    WalletTransactionType? type,
  }) async => type == null ? _all : _all.where((t) => t.type == type).toList();

  @override
  Future<List<DueItem>> dues() async => [
    for (var i = 0; i < 3; i++)
      DueItem(
        party: _party(i, 'Today • 0${i + 1}:30 PM'),
        fare: 250 + i * 135,
        commissionLabel: 'Movezo Commission (10%)',
        commission: 25 + i * 13.5,
      ),
  ];

  @override
  Future<List<PayoutDestination>> payoutAccounts() async => const [
    PayoutDestination(name: 'HDFC Bank', masked: 'XXXX 4123'),
  ];

  @override
  Future<WalletActionResult> withdraw(num amount, PayoutDestination to) async =>
      WalletActionResult(success: true, amount: amount);

  @override
  Future<WalletActionResult> payDues(
    num amount,
    PaymentMethodKind method, {
    String? contact,
    String? email,
  }) async => WalletActionResult(success: true, amount: amount);

  @override
  Future<List<PayoutOption>> setPayoutSchedule(PayoutSchedule schedule) async =>
      const [
        PayoutOption(schedule: PayoutSchedule.sameDay, eligible: true),
        PayoutOption(schedule: PayoutSchedule.weekly, eligible: true),
      ];

  @override
  Future<List<WalletSettlement>> settlements() async => [
    WalletSettlement(
      id: 'PAYOUT-1',
      amount: 500,
      status: 'paid',
      at: DateTime(2026, 10, 15, 14, 15),
      utr: 'HDFC0001234567',
    ),
  ];

  @override
  Future<void> reportIssue({
    required String message,
    String? transactionId,
    String? settlementId,
  }) async {}
}
