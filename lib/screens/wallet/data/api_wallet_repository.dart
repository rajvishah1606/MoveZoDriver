import 'dart:math';

import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../models/wallet_models.dart';
import 'dues_checkout.dart';
import 'wallet_repository.dart';

/// The driver wallet API (movezo-driver-wallet-implementation.pdf).
///
/// Amounts arrive in INR paise and are shown in rupees. The handoff lists
/// the routes but not their response shapes, so each value is read from the
/// documented field (e.g. `balanceDeltaAmount`) or a likely alias.
class ApiWalletRepository implements WalletRepository {
  ApiWalletRepository({ApiService? apiService, DuesCheckout? checkout})
    : _api = apiService ?? ApiService(),
      _checkout = checkout ?? const RazorpayDuesCheckout();

  final ApiService _api;
  final DuesCheckout _checkout;
  static const _uuid = Uuid();
  final _random = Random();

  // ---- Reading responses -------------------------------------------------

  static dynamic _payload(dynamic response) {
    if (response is! Map || response['status'] == false) {
      throw ApiException(statusCode: 0, message: 'wallet_load_failed');
    }
    return response['data'] ?? response;
  }

  static Map<String, dynamic> _map(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : const {};

  /// The first list in [data] under [keys], or [data] itself if a list.
  static List<Map<String, dynamic>> _list(dynamic data, List<String> keys) {
    dynamic list = data;
    if (data is Map) {
      list = keys
          .map((key) => data[key])
          .firstWhere((value) => value is List, orElse: () => const []);
    }
    return list is List
        ? list.whereType<Map>().map(Map<String, dynamic>.from).toList()
        : const [];
  }

  static Object? _first(Map data, List<String> keys) {
    for (final key in keys) {
      final value = data[key];
      if (value != null && value.toString().trim().isNotEmpty) return value;
    }
    return null;
  }

  static String _text(Map data, List<String> keys) =>
      _first(data, keys)?.toString().trim() ?? '';

  /// A pickup or drop address of a ledger entry, flat (`pickupAddress`) or
  /// nested (`pickup: {address}`, also under `reference` / `trip`); empty when
  /// the server sends none.
  static String _address(Map<String, dynamic> entry, String stop) {
    for (final source in [
      entry,
      _map(entry['reference'] ?? entry['references']),
      _map(entry['trip']),
      _map(entry['load']),
    ]) {
      final flat = _text(source, ['${stop}Address', '${stop}_address']);
      if (flat.isNotEmpty) return flat;
      final nested = source['${stop}Location'] ?? source[stop];
      if (nested is String && nested.trim().isNotEmpty) return nested.trim();
      if (nested is Map) {
        final text = _text(nested, ['address', 'formattedAddress', 'name']);
        if (text.isNotEmpty) return text;
      }
    }
    return '';
  }

  /// Paise (a number, numeric string, or {paise|amount}) as an integer.
  static int _paise(Object? value) {
    if (value is Map) value = value['paise'] ?? value['amount'];
    if (value is num) return value.round();
    return num.tryParse(value?.toString() ?? '')?.round() ?? 0;
  }

  /// The first of [keys] present, in rupees (from paise); null if none.
  static num? _rupees(Map data, List<String> keys) {
    final value = _first(data, keys);
    return value == null ? null : _paise(value) / 100;
  }

  static DateTime? _date(Map data, List<String> keys) =>
      DateTime.tryParse(_text(data, keys))?.toLocal();

  String _requestId(String prefix) =>
      '${prefix}_${DateFormat('yyyyMMdd').format(DateTime.now())}_'
      '${DateTime.now().millisecondsSinceEpoch}_${_random.nextInt(1 << 32)}';

  // ---- Overview -----------------------------------------------------------

  @override
  Future<WalletSummary> summary() async {
    final data = _map(
      _payload(await _api.get(ApiEndpoints.wallet, requiresAuth: true)),
    );
    final wallet = _map(data['wallet']).isEmpty ? data : _map(data['wallet']);
    final options = _payoutOptions(data);
    final schedule = PayoutSchedule.parse(
      _first(data, ['payoutSchedule', 'schedule', 'currentSchedule']) is Map
          ? _map(
              _first(data, ['payoutSchedule', 'schedule', 'currentSchedule']),
            )['kind']
          : _first(data, ['payoutSchedule', 'schedule', 'currentSchedule']),
    );
    final current = options
        .where((option) => option.schedule == schedule)
        .firstOrNull;
    final recent = await _transactions(limit: 5);
    final balance =
        _rupees(wallet, [
          'balanceAmount',
          'availableBalanceAmount',
          'withdrawableBalanceAmount',
          'balancePaise',
          'balance',
          'availableBalance',
        ]) ??
        0;
    final dues =
        _rupees(wallet, [
          'outstandingDues',
          'platformDueAmount',
          'dueAmount',
          'outstandingDueAmount',
          'duesAmount',
          'platformDuePaise',
          'due',
          'dues',
        ]) ??
        0;
    return WalletSummary(
      availableBalance: balance,
      // Points, referrals and the free-shipment offer aren't in the wallet
      // API; zero hides them.
      points: 0,
      pointsValue: 0,
      referralEarnings: 0,
      // A minus balance is money owed too, so it can be paid.
      outstanding: dues > 0
          ? dues
          : balance < 0
          ? -balance
          : 0,
      negativeLimit:
          _rupees(wallet, ['dueLimitAmount', 'maxDueAmount', 'dueLimit']) ?? 0,
      freeShipmentsLeft: 0,
      minWithdrawal: current?.minAmount ?? 100,
      recent: recent,
      schedule: schedule,
      payoutOptions: options,
    );
  }

  /// Same-day and weekly eligibility, from `eligibility` keyed by schedule
  /// or a list of options with a `kind`.
  static List<PayoutOption> _payoutOptions(Map data) {
    final source = _first(data, [
      'eligibility',
      'payoutEligibility',
      'scheduleOptions',
      'schedules',
    ]);
    final entries = <(PayoutSchedule, Map)>[];
    if (source is Map) {
      for (final MapEntry(:key, :value) in source.entries) {
        final schedule = PayoutSchedule.parse(key);
        if (schedule != null && value is Map) entries.add((schedule, value));
      }
    } else if (source is List) {
      for (final item in source.whereType<Map>()) {
        final schedule = PayoutSchedule.parse(item['kind'] ?? item['schedule']);
        if (schedule != null) entries.add((schedule, item));
      }
    }
    return [
      for (final (schedule, item) in entries)
        PayoutOption(
          schedule: schedule,
          eligible: item['eligible'] == true || item['isEligible'] == true,
          reasons: [
            for (final reason
                in (_first(item, [
                          'reasons',
                          'reasonCodes',
                          'ineligibleReasons',
                        ])
                        as List? ??
                    const []))
              reason is Map
                  ? (reason['code'] ?? reason['message']).toString()
                  : reason.toString(),
          ],
          minAmount: _rupees(item, [
            'minAmount',
            'minimumAmount',
            'minAmountPaise',
            'minimum',
          ]),
          fee: _rupees(item, ['fee', 'feeAmount', 'feePaise']),
          nextCutoff: _date(item, ['nextCutoff', 'nextCutoffAt', 'cutoffAt']),
        ),
    ]..sort((a, b) => a.schedule.index.compareTo(b.schedule.index));
  }

  @override
  Future<List<PayoutOption>> setPayoutSchedule(PayoutSchedule schedule) async {
    final data = _map(
      _payload(
        await _api.put(ApiEndpoints.walletPayoutSchedule, {
          'kind': schedule.apiValue,
        }, requiresAuth: true),
      ),
    );
    return _payoutOptions(data);
  }

  // ---- Transactions -------------------------------------------------------

  @override
  Future<List<WalletTransaction>> transactions({
    WalletTransactionType? type,
  }) async {
    final all = await _transactions(limit: 100);
    if (type == null) return all;
    return [
      for (final t in all)
        // Cash trips are shipments too.
        if (t.type == type ||
            (type == WalletTransactionType.shipment &&
                t.type == WalletTransactionType.cashCollection))
          t,
    ];
  }

  Future<List<WalletTransaction>> _transactions({required int limit}) async {
    final data = _payload(
      await _api.get(
        '${ApiEndpoints.walletTransactions}?limit=$limit',
        requiresAuth: true,
      ),
    );
    return _list(data, [
      'items',
      'transactions',
      'entries',
      'results',
    ]).map(_transaction).toList();
  }

  /// The ledger entry kinds the app has icons and tabs for.
  static WalletTransactionType _type(String kind, int balance, int due) {
    final key = kind.toLowerCase();
    if (key.contains('withdraw') || key.contains('payout')) {
      return WalletTransactionType.withdrawal;
    }
    if (key.contains('referral')) return WalletTransactionType.referral;
    if (key.contains('point')) return WalletTransactionType.points;
    if (key.contains('due')) return WalletTransactionType.dues;
    if (key.contains('cash')) return WalletTransactionType.cashCollection;
    // A trip that only added dues was paid in cash.
    if (balance == 0 && due > 0) return WalletTransactionType.cashCollection;
    return WalletTransactionType.shipment;
  }

  /// The entry's balance change, in paise.
  static int _balanceDelta(Map entry) =>
      _paise(_first(entry, ['amount', 'balanceDeltaAmount']));

  /// The entry's platform dues change, in paise.
  static int _dueDelta(Map entry) =>
      _paise(_first(entry, ['platformDueDelta', 'platformDueDeltaAmount']));

  /// What the entry was, from the server's [type] ("cash_settlement",
  /// "digital_settlement", "withdrawal_requested"…).
  static WalletEntryKind? _kind(
    String type,
    String status,
    int due, {
    required bool paidIn,
  }) {
    final key = type.toLowerCase();
    if (key.contains('withdraw') || key.contains('payout')) {
      final outcome = '$key ${status.toLowerCase()}';
      if (RegExp('fail|reject|revers|cancel').hasMatch(outcome)) {
        return WalletEntryKind.withdrawalFailed;
      }
      return RegExp('success|complete|paid|processed|settled').hasMatch(outcome)
          ? WalletEntryKind.withdrawalPaid
          : WalletEntryKind.withdrawalRequest;
    }
    // Paying dues lowers them, but so does a set-off: only money that came
    // in from the driver is a payment.
    if (key.contains('due') && due < 0) {
      return paidIn
          ? WalletEntryKind.duesPayment
          : WalletEntryKind.duesAdjustment;
    }
    if (key.contains('cash')) return WalletEntryKind.cashTrip;
    if (key.contains('digital')) return WalletEntryKind.digitalTrip;
    return null;
  }

  /// The last six characters of a long server id.
  static String _shortId(String id) =>
      id.length <= 6 ? id : id.substring(id.length - 6);

  /// Whether the driver paid money in: the entry names a payment (or an
  /// online method) and takes nothing out of the wallet balance.
  static bool _paidIn(Map<String, dynamic> entry, int balance) {
    if (balance < 0) return false;
    final references = _map(entry['reference'] ?? entry['references']);
    if (_first(references, ['razorpayPaymentId', 'paymentId']) != null) {
      return true;
    }
    return const {
      'upi',
      'card',
      'netbanking',
      'online',
      'razorpay',
    }.contains(_text(entry, ['method', 'paymentMethod']).toLowerCase());
  }

  static WalletTransaction _transaction(Map<String, dynamic> entry) {
    final balance = _balanceDelta(entry);
    final due = _dueDelta(entry);
    final kind = _text(entry, [
      'entryType',
      'type',
      'kind',
      'category',
      'eventType',
    ]);
    final references = _map(entry['reference'] ?? entry['references']);
    var trip = _text(entry, ['tripId', 'loadId', 'shipmentId', 'orderId']);
    if (trip.isEmpty) trip = _text(references, ['tripId', 'loadId']);
    final id = _text(entry, ['id', 'entryId', 'eventKey']);
    final entryKind = _kind(
      kind,
      _text(entry, ['status']),
      due,
      paidIn: _paidIn(entry, balance),
    );
    final reference = switch (entryKind) {
      null => '',
      WalletEntryKind.cashTrip || WalletEntryKind.digitalTrip => trip,
      WalletEntryKind.duesPayment || WalletEntryKind.duesAdjustment => _shortId(
        _first(references, [
              'razorpayPaymentId',
              'paymentId',
              'requestId',
            ])?.toString() ??
            id,
      ),
      _ => _shortId(_first(references, ['requestId'])?.toString() ?? id),
    };
    final method = _text(entry, ['method', 'paymentMethod']).toLowerCase();
    return WalletTransaction(
      id: id,
      kind: entryKind,
      platformDueDelta: due / 100,
      amountIsDue: balance == 0 && due != 0,
      reference: reference.isEmpty ? null : reference,
      paidByUpi: method == 'upi',
      type: switch (entryKind) {
        WalletEntryKind.cashTrip => WalletTransactionType.cashCollection,
        WalletEntryKind.digitalTrip => WalletTransactionType.shipment,
        WalletEntryKind.duesPayment ||
        WalletEntryKind.duesAdjustment => WalletTransactionType.dues,
        null => _type(kind, balance, due),
        _ => WalletTransactionType.withdrawal,
      },
      title: _text(entry, ['title', 'description', 'narration']).isNotEmpty
          ? _text(entry, ['title', 'description', 'narration'])
          : kind,
      subtitle: _text(entry, ['description', 'narration', 'note']).isNotEmpty
          ? _text(entry, ['description', 'narration', 'note'])
          : trip,
      // From the driver's side: money into the wallet is a credit; dues
      // (owed or paid off) go out.
      // A dues payment is money the driver paid in, shown as credited.
      amount: entryKind == WalletEntryKind.duesPayment
          ? (balance != 0 ? balance : due).abs() / 100
          : (balance != 0 ? balance : -due.abs()) / 100,
      at:
          _date(entry, ['timestamp', 'createdAt', 'occurredAt', 'postedAt']) ??
          DateTime.now(),
      status: _text(entry, ['status']).isNotEmpty
          ? _text(entry, ['status'])
          : 'completed',
      shipmentId: trip.isEmpty ? null : trip,
      // DA-10: Mode A / B, the day's plan cost and what Mode A would have
      // charged (amounts in paise, like the rest of the ledger).
      earningMode: EarningMode.parse(
        _text(entry, [
          'earningMode',
          'pricingMode',
          'commissionMode',
          'planMode',
        ]),
      ),
      planCost: _rupees(entry, [
        'planCostAmount',
        'planCost',
        'dailyPlanCostAmount',
      ]),
      modeACommission: _rupees(entry, [
        'modeACommissionAmount',
        'modeACommission',
        'commissionIfModeAAmount',
      ]),
      references: {
        for (final MapEntry(:key, :value) in references.entries)
          // The trip is shown as the shipment ID.
          if (key != 'tripId' && value != null && value.toString().isNotEmpty)
            key: value.toString(),
      },
    );
  }

  @override
  Future<List<DueItem>> dues() async {
    // Ledger entries that added platform dues (cash trips, fees).
    final data = _payload(
      await _api.get(
        '${ApiEndpoints.walletTransactions}?limit=100',
        requiresAuth: true,
      ),
    );
    final entries = [
      for (final entry in _list(data, [
        'items',
        'transactions',
        'entries',
        'results',
      ]))
        (entry, _transaction(entry)),
    ]..sort((a, b) => a.$2.at.compareTo(b.$2.at));
    // Later payments and withdrawals clear the oldest dues first.
    final unpaid = <(Map<String, dynamic>, WalletTransaction, int)>[];
    for (final (entry, t) in entries) {
      var change = _dueDelta(entry);
      if (change > 0) unpaid.add((entry, t, change));
      while (change < 0 && unpaid.isNotEmpty) {
        final (oldEntry, oldest, owed) = unpaid.first;
        if (owed > -change) {
          unpaid[0] = (oldEntry, oldest, owed + change);
          change = 0;
        } else {
          unpaid.removeAt(0);
          change += owed;
        }
      }
    }
    return [
      for (final (entry, t, owed) in unpaid.reversed)
        DueItem(
          party: WalletParty(
            name: t.title.isEmpty
                ? t.title
                : t.title[0].toUpperCase() + t.title.substring(1),
            vehicle: '',
            orderId: t.shipmentId ?? t.id,
            from: _address(entry, 'pickup'),
            to: _address(entry, 'drop'),
            when: DateFormat('dd MMM yyyy, hh:mm a').format(t.at),
          ),
          fare: _rupees(entry, ['fareAmount', 'tripFareAmount']) ?? 0,
          commissionLabel: t.subtitle,
          commission: owed / 100,
        ),
    ];
  }

  // ---- Payout account and withdrawal --------------------------------------

  @override
  Future<List<PayoutDestination>> payoutAccounts() async {
    try {
      final payload = _payload(
        await _api.get(ApiEndpoints.payoutAccount, requiresAuth: true),
      );
      // Several accounts (a list, or `accounts` / `items`), or just one.
      final list = payload is List
          ? payload
          : payload is Map && payload['accounts'] is List
          ? payload['accounts'] as List
          : payload is Map && payload['items'] is List
          ? payload['items'] as List
          : payload is Map && payload['account'] is Map
          ? [payload['account']]
          : payload is Map && payload['payoutAccount'] is Map
          ? [payload['payoutAccount']]
          : [payload];
      final accounts = [
        for (final item in list)
          if (_map(item) case final account when account.isNotEmpty)
            _destination(account),
      ];
      // The primary first; with none marked, the first one is primary.
      if (accounts.isNotEmpty && !accounts.any((a) => a.isPrimary)) {
        final first = accounts.first;
        accounts[0] = PayoutDestination(
          name: first.name,
          masked: first.masked,
          id: first.id,
          isUpi: first.isUpi,
          isPrimary: true,
        );
      }
      accounts.sort((a, b) => (b.isPrimary ? 1 : 0) - (a.isPrimary ? 1 : 0));
      return accounts;
    } on ApiException catch (error) {
      if (error.statusCode == 404) return const [];
      rethrow;
    }
  }

  PayoutDestination _destination(Map<String, dynamic> account) {
    final upi = _text(account, ['upiId']);
    final isUpi =
        _text(account, ['method']).toLowerCase() == 'upi' ||
        (upi.isNotEmpty && _text(account, ['ifsc']).isEmpty);
    final id = _text(account, ['id', '_id', 'accountId']);
    return PayoutDestination(
      name: isUpi
          ? 'UPI'
          : _text(account, ['bankName', 'bank']).isNotEmpty
          ? _text(account, ['bankName', 'bank'])
          : 'Bank account',
      masked: isUpi
          ? upi
          : _maskedAccount(
              _text(account, [
                'maskedAccountNumber',
                'bankAccountNumberMasked',
                'bankAccountNumber',
              ]),
            ),
      id: id.isEmpty ? null : id,
      isUpi: isUpi,
      isPrimary: account['isPrimary'] == true || account['primary'] == true,
    );
  }

  /// "XXXX 4123", as in the design.
  static String _maskedAccount(String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    return digits.length < 4
        ? value
        : 'XXXX ${digits.substring(digits.length - 4)}';
  }

  @override
  Future<WalletActionResult> withdraw(num amount, PayoutDestination to) async {
    _payload(
      await _api.post(ApiEndpoints.walletWithdrawals, {
        'amount': (amount * 100).round(),
        'requestId': _requestId('withdrawal'),
        // TODO(backend): send the chosen account (`to.id`) once the
        // withdrawals API accepts it; an unknown field is rejected today.
      }, requiresAuth: true),
    );
    return WalletActionResult(success: true, amount: amount);
  }

  // ---- Dues payment (Razorpay) --------------------------------------------

  /// Creates the server's order for the current dues (the server sets the
  /// amount), collects it with Razorpay Checkout and verifies it. Throws
  /// [DuesPaymentCancelled] when the driver closes Checkout.
  @override
  Future<WalletActionResult> payDues(
    num amount,
    PaymentMethodKind method, {
    String? contact,
    String? email,
  }) async {
    final intent = _map(
      _payload(
        await _api.post(ApiEndpoints.walletDuesPayIntent, {
          'requestId': _uuid.v4(),
        }, requiresAuth: true),
      ),
    );
    final order = _map(intent['order']).isEmpty
        ? intent
        : {...intent, ..._map(intent['order'])};
    final orderId = _text(order, [
      'razorpayOrderId',
      'razorpay_order_id',
      'orderId',
      'providerOrderId',
      'id',
    ]);
    final keyId = _text(order, ['keyId', 'key_id', 'razorpayKeyId', 'key']);
    final amountPaise = _paise(
      _first(order, ['amount', 'amountPaise', 'amountDue']),
    );
    if (orderId.isEmpty || keyId.isEmpty || amountPaise <= 0) {
      throw const DuesPaymentFailed('wallet_dues_order_invalid');
    }
    final payment = await _checkout.pay(
      DuesOrder(
        orderId: orderId,
        amountPaise: amountPaise,
        keyId: keyId,
        currency: _text(order, ['currency']).isEmpty
            ? 'INR'
            : _text(order, ['currency']),
      ),
      contact: contact,
      email: email,
    );
    final verified = _map(
      _payload(
        await _api.post(ApiEndpoints.walletDuesVerify, {
          'razorpay_order_id': payment.orderId,
          'razorpay_payment_id': payment.paymentId,
          'razorpay_signature': payment.signature,
        }, requiresAuth: true),
      ),
    );
    // Paid only when the server says captured; otherwise it is still
    // processing (the wallet shows the current dues once it settles).
    final captured =
        verified['captured'] == true ||
        _text(verified, ['status', 'paymentStatus']).toLowerCase() ==
            'captured';
    return WalletActionResult(
      success: true,
      amount: amountPaise / 100,
      pending: !captured,
    );
  }

  // ---- Settlements and issues ---------------------------------------------

  @override
  Future<List<WalletSettlement>> settlements() async {
    final data = _payload(
      await _api.get(ApiEndpoints.walletSettlements, requiresAuth: true),
    );
    return [
      for (final item in _list(data, [
        'items',
        'settlements',
        'payouts',
        'results',
      ]))
        WalletSettlement(
          id: _text(item, ['id', 'payoutId']),
          amount:
              _rupees(item, [
                'amount',
                'amountPaise',
                'payoutAmount',
                'netAmount',
              ]) ??
              0,
          status: _text(item, ['status']).toLowerCase(),
          at: _date(item, [
            'paidAt',
            'processedAt',
            'scheduledAt',
            'createdAt',
          ]),
          utr: _text(item, ['utr', 'bankReference', 'referenceNumber']).isEmpty
              ? null
              : _text(item, ['utr', 'bankReference', 'referenceNumber']),
          method: _text(item, ['method', 'mode']).isEmpty
              ? null
              : _text(item, ['method', 'mode']),
        ),
    ];
  }

  @override
  Future<void> reportIssue({
    required String message,
    String? transactionId,
    String? settlementId,
  }) async {
    _payload(
      await _api.post(ApiEndpoints.walletIssues, {
        'issueType': transactionId != null
            ? 'transaction'
            : settlementId != null
            ? 'settlement'
            : 'general',
        'transactionId': ?transactionId,
        'settlementId': ?settlementId,
        'message': message,
      }, requiresAuth: true),
    );
  }
}
