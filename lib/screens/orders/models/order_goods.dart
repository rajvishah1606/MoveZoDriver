import 'package:easy_localization/easy_localization.dart';

import '../../trip_module/models/trip_offer_data.dart';

/// Everything the booking says about the goods, as (label key, value) rows in
/// display order. Only what the server sent is listed.
List<(String, String)> orderGoodsRows(TripOfferData offer) {
  Map<String, dynamic> map(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : const {};
  final goods = map(offer.shipment['goods'] ?? offer.raw['goods']);
  final sources = [goods, offer.shipment, offer.raw];

  /// The first of [keys] sent, on the goods, the shipment or the booking.
  /// [goodsOnly] keys are too general to read from the whole booking.
  String read(List<String> keys, {List<String> goodsOnly = const []}) {
    for (final (index, source) in sources.indexed) {
      for (final key in [...keys, if (index == 0) ...goodsOnly]) {
        final text = _text(source[key]);
        if (text.isNotEmpty) return text;
      }
    }
    return '';
  }

  final fragileItems = read(const ['fragileItems', 'fragileItemList']);
  var fragile = read(const [
    'isFragile',
    'fragile',
    'hasFragileItems',
    'containsFragile',
  ]);
  // A list of fragile items says so by itself.
  if (fragile.isEmpty && fragileItems.isNotEmpty) {
    fragile = 'order_yes'.tr();
  }
  final type = offer.goodsType;
  final weight = offer.weight;

  return [
    ('order_goods_type', type == '—' ? '' : type),
    (
      'order_goods_category',
      read(const ['goodsCategory'], goodsOnly: const ['category']),
    ),
    (
      'order_goods_description',
      read(const ['goodsDescription'], goodsOnly: const ['description']),
    ),
    (
      'order_goods_items',
      read(const ['goodsItems'], goodsOnly: const ['items']),
    ),
    (
      'order_goods_quantity',
      read(
        const ['quantity', 'packageCount', 'numberOfPackages', 'noOfPackages'],
        goodsOnly: const ['count'],
      ),
    ),
    ('order_goods_weight', weight == '—' ? '' : weight),
    ('order_goods_dimensions', read(const ['dimensions'])),
    ('order_goods_fragile', fragile),
    ('order_goods_fragile_items', fragileItems),
    ('order_goods_value', read(const ['declaredValue', 'goodsValue'])),
    (
      'order_goods_handling',
      read(const ['handlingInstructions', 'specialInstructions']),
    ),
    (
      'order_goods_loaders',
      offer.loaderCount > 0 ? '${offer.loaderCount}' : '',
    ),
  ].where((row) => row.$2.isNotEmpty && row.$2 != '—').toList();
}

/// A value as text: yes / no for a flag, one line per entry of a list, and
/// "name × quantity" for an item.
String _text(dynamic value) {
  if (value == null) return '';
  if (value is bool) return (value ? 'order_yes' : 'order_no').tr();
  if (value is List) {
    return value.map(_text).where((text) => text.isNotEmpty).join('\n');
  }
  if (value is Map) {
    final name = _text(value['name'] ?? value['title'] ?? value['type']);
    if (name.isNotEmpty) {
      final quantity = _text(value['quantity'] ?? value['qty']);
      return quantity.isEmpty ? name : '$name × $quantity';
    }
    final size = [
      value['length'],
      value['width'],
      value['height'],
    ].map(_text).where((text) => text.isNotEmpty).join(' × ');
    final unit = _text(value['unit']);
    return size.isEmpty || unit.isEmpty ? size : '$size $unit';
  }
  return value.toString().trim();
}
