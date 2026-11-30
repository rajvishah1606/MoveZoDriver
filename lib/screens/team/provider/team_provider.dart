import 'package:flutter/foundation.dart';

import '../data/team_repository.dart';
import '../models/team_member.dart';
import '../../../core/services/shared_preferences.dart';

class TeamProvider extends ChangeNotifier {
  TeamProvider({TeamRepository? repository})
    : _repository = repository ?? SampleTeamRepository() {
    AppPreferences.sessionEnded.addListener(_reset);
  }

  TeamRepository _repository;

  /// Forgets the signed-out account, so the next one starts empty.
  void _reset() {
    // The sample data holds this account's edits in memory.
    if (_repository is SampleTeamRepository) {
      _repository = SampleTeamRepository();
    }
    _members = const [];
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

  List<TeamMember> _members = const [];
  bool _loaded = false;
  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;

  List<TeamMember> get members => _members;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;

  /// A translation key, or null.
  String? get error => _error;

  /// Count for the Profile row; null until first loaded.
  int? get count => _loaded ? _members.length : null;

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _members = await _repository.members();
      _loaded = true;
    } catch (_) {
      _error = 'network_error';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> invite({
    required String name,
    required String phone,
    required TeamMemberRole role,
  }) => _run(() => _repository.invite(name: name, phone: phone, role: role));

  Future<bool> remove(String id) => _run(() => _repository.remove(id));

  Future<bool> _run(Future<void> Function() action) async {
    _isSaving = true;
    _error = null;
    notifyListeners();
    try {
      await action();
      _members = await _repository.members();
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
