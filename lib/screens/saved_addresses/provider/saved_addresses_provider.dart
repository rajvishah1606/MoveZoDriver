import 'package:flutter/foundation.dart';

import '../data/saved_address_repository.dart';
import '../models/saved_address.dart';
import '../../../core/services/shared_preferences.dart';

class SavedAddressesProvider extends ChangeNotifier {
  SavedAddressesProvider({SavedAddressRepository? repository})
    : _repository = repository ?? SampleSavedAddressRepository() {
    AppPreferences.sessionEnded.addListener(_reset);
  }

  SavedAddressRepository _repository;

  /// Forgets the signed-out account, so the next one starts empty.
  void _reset() {
    // The sample data holds this account's edits in memory.
    if (_repository is SampleSavedAddressRepository) {
      _repository = SampleSavedAddressRepository();
    }
    _addresses = const [];
    _loaded = false;
    _isLoading = false;
    _isSaving = false;
    _error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    AppPreferences.sessionEnded.removeListener(_reset);
    super.dispose();
  }

  List<SavedAddress> _addresses = const [];
  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;

  List<SavedAddress> get addresses => _addresses;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;

  /// A translation key, or null.
  String? get error => _error;

  /// Count for the Profile row; null until first loaded.
  int? get count => _loaded ? _addresses.length : null;
  bool _loaded = false;

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _addresses = await _repository.addresses();
      _loaded = true;
    } catch (_) {
      _error = 'network_error';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> add(SavedAddress address) =>
      _run(() => _repository.add(address));

  Future<bool> delete(String id) => _run(() => _repository.delete(id));

  Future<bool> setDefault(String id) => _run(() => _repository.setDefault(id));

  Future<bool> _run(Future<void> Function() action) async {
    _isSaving = true;
    _error = null;
    notifyListeners();
    try {
      await action();
      _addresses = await _repository.addresses();
      _loaded = true;
      return true;
    } catch (_) {
      _error = 'network_error';
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }
}
