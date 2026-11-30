/// Picks the vehicle class (type) for a verified RC: the RC's class
/// (two-wheeler, three-wheeler, car, goods) and its fuel, so a petrol
/// scooter becomes "Bike Petrol", never "Bike EV".
abstract final class VehicleClassMatcher {
  static String _matchKey(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// The dropdown item that [value] names, if any.
  static String? _matchItem(String? value, Iterable<String> items) {
    if (value == null) return null;
    final key = _matchKey(value);
    for (final item in items) {
      if (_matchKey(item) == key) return item;
    }
    return null;
  }

  /// RC classes (Surepass `vehicle_category_description` / `vehicle_category`,
  /// e.g. "Motor Cycle/Scooter(2WN)", "Motor Car(LMV)", "Goods Carrier(LGV)")
  /// and the words a vehicle type of that kind has in its name. Goods comes
  /// first, so a "Goods Carrier" is never taken for a car.
  static const _rcClassGroups = [
    (
      ['goods', 'lgv', 'mgv', 'hgv', 'truck', 'tractor', 'trailer', 'tipper'],
      ['goods', 'truck', 'tempo', 'carrier', 'pickup', 'loader', 'lorry'],
    ),
    (
      ['3w', 'threewheeler', 'erickshaw', 'erik', 'autorickshaw'],
      ['threewheeler', '3wheeler', '3w', 'auto', 'rickshaw', 'erickshaw'],
    ),
    (
      ['cycle', 'scooter', 'moped', '2w', 'twowheeler'],
      [
        'bike',
        'twowheeler',
        '2wheeler',
        'scooter',
        'motorcycle',
        '2w',
        'moped',
        'ebike',
        'escooter',
      ],
    ),
    (
      ['motorcar', 'lmv', '4w', 'fourwheeler', 'jeep'],
      ['car', 'fourwheeler', '4wheeler', '4w', 'sedan', 'hatchback', 'suv'],
    ),
  ];

  /// Lower-case words of [value] ("Bike - EV" → bike, ev).
  static List<String> _words(String value) => value
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((word) => word.isNotEmpty)
      .toList();

  /// [item] has [word]: as a whole word, or (5+ letters) inside it, so
  /// "car" is not found in "Carrier" but "scooter" is in "E-Scooter".
  static bool _hasWord(String item, String word) =>
      _words(item).contains(word) ||
      (word.length >= 5 && _matchKey(item).contains(word));

  /// Fuels named in [value]: petrol, diesel, cng, lpg, electric. The RC's
  /// "PETROL/CNG" gives both; "ELECTRIC(BOV)" or a type's "EV" gives
  /// electric.
  static Set<String> _fuels(String value) {
    final words = _words(value);
    final key = _matchKey(value);
    return {
      for (final fuel in const ['petrol', 'diesel', 'cng', 'lpg'])
        if (words.contains(fuel) || key.contains(fuel)) fuel,
      if (words.any(
            const {
              // "E-Bike", "E Rickshaw".
              'e',
              'ev',
              'electric',
              'battery',
              'bov',
              'ebike',
              'escooter',
              'erickshaw',
              'eloader',
            }.contains,
          ) ||
          key.contains('electric'))
        'electric',
    };
  }

  /// The vehicle class item for the RC's class: an exact match, else the
  /// best item of the same kind (two-wheeler, three-wheeler, car, goods)
  /// for the RC's [fuel]: one naming that fuel first, then one naming no
  /// fuel; never one for another fuel (a petrol scooter is not "Bike EV").
  /// Null when nothing fits, so the driver picks.
  static String? match(String? value, List<String> items, {String? fuel}) {
    final exact = _matchItem(value, items);
    if (exact != null || value == null) return exact;
    final key = _matchKey(value);
    final rcFuels = fuel == null ? const <String>{} : _fuels(fuel);
    for (final (rcWords, itemWords) in _rcClassGroups) {
      if (!rcWords.any(key.contains)) continue;
      String? best;
      var bestScore = -1;
      for (final item in items) {
        if (!itemWords.any((word) => _hasWord(item, word))) continue;
        final itemFuels = _fuels(item);
        final int score;
        if (itemFuels.isEmpty) {
          score = 1;
        } else if (rcFuels.isEmpty) {
          // The RC doesn't say: a fuel-specific type is a guess.
          score = 0;
        } else if (itemFuels.intersection(rcFuels).isNotEmpty) {
          score = 2;
        } else {
          continue; // Another fuel.
        }
        if (score > bestScore) {
          best = item;
          bestScore = score;
        }
      }
      return best;
    }
    return null;
  }
}
