import 'package:flutter/foundation.dart';

import '../../../core/services/api_service.dart';
import '../data/api_wallet_repository.dart';
import '../data/dues_checkout.dart';
import '../data/wallet_repository.dart';
import '../models/wallet_models.dart';
import '../../../core/services/shared_preferences.dart';

class WalletProvider extends ChangeNotifier {
  WalletProvider({WalletRepository? repository})
    : _repository = repository ?? ApiWalletRepository() {
    AppPreferences.sessionEnded.addListener(_reset);
  }

  /// Forgets the signed-out account, so the next one starts empty.
  void _reset() {
    _summary = null;
    _transactions = const [];
    _dues = const [];
    _payoutAccounts = const [];
    _settlements = const [];
    _isSavingSchedule = false;
    _isLoading = false;
    _isSubmitting = false;
    _error = null;
    _actionError = null;
    notifyListeners();
  }

  @override
  void dispose() {
    AppPreferences.sessionEnded.removeListener(_reset);
    super.dispose();
  }

  final WalletRepository _repository;

  WalletSummary? _summary;
  List<WalletTransaction> _transactions = const [];
  List<DueItem> _dues = const [];
  List<PayoutDestination> _payoutAccounts = const [];
  List<WalletSettlement> _settlements = const [];
  bool _isSavingSchedule = false;
  bool _isLoading = false;
  bool _isSubmitting = false;
  String? _error;

  WalletSummary? get summary => _summary;
  List<WalletTransaction> get transactions => _transactions;
  List<DueItem> get dues => _dues;
  List<PayoutDestination> get payoutAccounts => _payoutAccounts;
  List<WalletSettlement> get settlements => _settlements;
  bool get isSavingSchedule => _isSavingSchedule;
  bool get isLoading => _isLoading;
  bool get isSubmitting => _isSubmitting;
  String? get error => _error;

  Future<void> _load(Future<void> Function() work) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    final session = AppPreferences.sessionEnded.value;
    try {
      await work();
    } catch (_) {
      _error = 'wallet_load_failed';
    } finally {
      _isLoading = false;
      // Logged out while loading: drop what just arrived.
      session != AppPreferences.sessionEnded.value
          ? _reset()
          : notifyListeners();
    }
  }

  Future<void> loadSummary() =>
      _load(() async => _summary = await _repository.summary());

  Future<void> loadTransactions({WalletTransactionType? type}) => _load(
    () async => _transactions = await _repository.transactions(type: type),
  );

  Future<void> loadDues() => _load(() async {
    _summary ??= await _repository.summary();
    _dues = await _repository.dues();
  });

  /// For Withdraw Money: the latest balance with the accounts.
  Future<void> loadPayoutAccounts() => _load(() async {
    _summary = await _repository.summary();
    _payoutAccounts = await _repository.payoutAccounts();
  });

  Future<void> loadSettlements() =>
      _load(() async => _settlements = await _repository.settlements());

  /// Error key (or server message) from the last failed action.
  String? _actionError;
  String? get actionError => _actionError;

  Future<WalletActionResult> _submit(
    Future<WalletActionResult> Function() work,
  ) async {
    _isSubmitting = true;
    _actionError = null;
    notifyListeners();
    try {
      return await work();
    } on DuesPaymentCancelled {
      _actionError = 'wallet_payment_cancelled';
      return const WalletActionResult(success: false, amount: 0);
    } on DuesPaymentFailed catch (error) {
      _actionError = error.message ?? 'wallet_payment_failed';
      return const WalletActionResult(success: false, amount: 0);
    } on ApiException catch (error) {
      _actionError = error.message.isEmpty ? null : error.message;
      return const WalletActionResult(success: false, amount: 0);
    } catch (_) {
      return const WalletActionResult(success: false, amount: 0);
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }

  /// Saves the payout schedule; on success the summary shows it with the
  /// returned eligibility.
  Future<bool> setPayoutSchedule(PayoutSchedule schedule) async {
    _isSavingSchedule = true;
    _actionError = null;
    notifyListeners();
    try {
      final options = await _repository.setPayoutSchedule(schedule);
      final summary = _summary;
      if (summary != null) {
        _summary = WalletSummary(
          availableBalance: summary.availableBalance,
          points: summary.points,
          pointsValue: summary.pointsValue,
          referralEarnings: summary.referralEarnings,
          outstanding: summary.outstanding,
          negativeLimit: summary.negativeLimit,
          freeShipmentsLeft: summary.freeShipmentsLeft,
          minWithdrawal:
              options
                  .where((option) => option.schedule == schedule)
                  .firstOrNull
                  ?.minAmount ??
              summary.minWithdrawal,
          recent: summary.recent,
          schedule: schedule,
          payoutOptions: options.isEmpty ? summary.payoutOptions : options,
        );
      }
      return true;
    } on ApiException catch (error) {
      _actionError = error.message;
      return false;
    } catch (_) {
      _actionError = 'wallet_schedule_failed';
      return false;
    } finally {
      _isSavingSchedule = false;
      notifyListeners();
    }
  }

  /// Sends an issue report; false (with [actionError]) if it failed.
  Future<bool> reportIssue({
    required String message,
    String? transactionId,
    String? settlementId,
  }) async {
    _isSubmitting = true;
    _actionError = null;
    notifyListeners();
    try {
      await _repository.reportIssue(
        message: message,
        transactionId: transactionId,
        settlementId: settlementId,
      );
      return true;
    } on ApiException catch (error) {
      _actionError = error.message;
      return false;
    } catch (_) {
      _actionError = 'wallet_issue_failed';
      return false;
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }

  Future<WalletActionResult> withdraw(num amount, PayoutDestination to) =>
      _submit(() => _repository.withdraw(amount, to));

  Future<WalletActionResult> payDues(
    num amount,
    PaymentMethodKind method, {
    String? contact,
    String? email,
  }) => _submit(
    () => _repository.payDues(amount, method, contact: contact, email: email),
  );
}
