import 'package:flutter/foundation.dart';

import '../data/referral_repository.dart';

class ReferralProvider extends ChangeNotifier {
  ReferralProvider({ReferralRepository? repository})
    : _repository = repository ?? ReferralRepository();
  final ReferralRepository _repository;

  ReferralSummary _summary = const ReferralSummary();
  bool _isLoading = false;
  String? _error;

  ReferralSummary get summary => _summary;
  bool get isLoading => _isLoading;
  String? get error => _error;

  /// [profileCode]: the profile's `referralCode`, used when the referral
  /// API doesn't send one.
  Future<void> load({String profileCode = ''}) async {
    _isLoading = true;
    _error = null;
    _summary = _summary.withCode(profileCode);
    notifyListeners();
    try {
      _summary = (await _repository.summary()).withCode(profileCode);
    } catch (_) {
      _error = 'refer_load_failed';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
