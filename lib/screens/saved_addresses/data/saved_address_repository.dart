import '../models/saved_address.dart';

/// Saved-address data source. [SampleSavedAddressRepository] holds sample
/// data until the backend contract for driver addresses is defined; swap in
/// an API implementation in `SavedAddressesProvider` when it is.
abstract class SavedAddressRepository {
  Future<List<SavedAddress>> addresses();

  /// Saves [address]; the repository assigns its id.
  Future<SavedAddress> add(SavedAddress address);
  Future<void> delete(String id);
  Future<void> setDefault(String id);
}

/// In-memory sample addresses. NOT real data.
class SampleSavedAddressRepository implements SavedAddressRepository {
  SampleSavedAddressRepository();

  final List<SavedAddress> _items = [
    const SavedAddress(
      id: 'sample-home',
      label: 'Home',
      line1: 'A501 Shivalik Shilp',
      line2: 'Iskcon Temple',
      city: 'Ahmedabad',
      state: 'Gujarat',
      pincode: '380015',
      isDefault: true,
    ),
    const SavedAddress(
      id: 'sample-office',
      label: 'Office',
      line1: 'Movezo Logistics Pvt. Ltd.',
      city: 'Ahmedabad',
      state: 'Gujarat',
      pincode: '380054',
    ),
    const SavedAddress(
      id: 'sample-warehouse',
      label: 'Warehouse',
      line1: 'Nr. GIDC, Vatva',
      city: 'Ahmedabad',
      state: 'Gujarat',
      pincode: '382445',
    ),
  ];
  var _nextId = 0;

  @override
  Future<List<SavedAddress>> addresses() async => List.of(_items);

  @override
  Future<SavedAddress> add(SavedAddress address) async {
    final saved = SavedAddress(
      id: 'sample-new-${_nextId++}',
      label: address.label,
      line1: address.line1,
      line2: address.line2,
      city: address.city,
      state: address.state,
      pincode: address.pincode,
      isDefault: address.isDefault || _items.isEmpty,
    );
    if (saved.isDefault) _clearDefault();
    _items.add(saved);
    return saved;
  }

  @override
  Future<void> delete(String id) async {
    final removed = _items.where((a) => a.id == id).firstOrNull;
    _items.removeWhere((a) => a.id == id);
    // Keep one default while any address remains.
    if (removed != null && removed.isDefault && _items.isNotEmpty) {
      _items[0] = _items[0].copyWith(isDefault: true);
    }
  }

  @override
  Future<void> setDefault(String id) async {
    _clearDefault();
    final index = _items.indexWhere((a) => a.id == id);
    if (index >= 0) _items[index] = _items[index].copyWith(isDefault: true);
  }

  void _clearDefault() {
    for (var i = 0; i < _items.length; i++) {
      if (_items[i].isDefault) _items[i] = _items[i].copyWith(isDefault: false);
    }
  }
}
