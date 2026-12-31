import 'dart:math';

import 'menu.dart';
import 'restaurant.dart';

class CartLine {
  const CartLine({
    required this.dish,
    required this.optionIds,
    required this.quantity,
    this.note = '',
  });

  final Dish dish;
  final Set<String> optionIds;
  final int quantity;
  final String note;

  List<DishOption> get options => [
    for (final group in dish.optionGroups)
      for (final option in group.options)
        if (optionIds.contains(option.id)) option,
  ];

  int get unitPriceMinor =>
      options.fold(dish.priceMinor, (sum, option) => sum + option.priceMinor);

  int get totalMinor => unitPriceMinor * quantity;

  bool get isValid => dish.optionGroups.every((group) {
    final picked = group.options.where((o) => optionIds.contains(o.id)).length;
    return picked >= group.min && picked <= group.max;
  });

  /// Whether adding [other] should raise this line's quantity instead.
  bool matches(CartLine other) =>
      dish.id == other.dish.id &&
      note == other.note &&
      optionIds.length == other.optionIds.length &&
      optionIds.containsAll(other.optionIds);

  CartLine withQuantity(int quantity) => CartLine(
    dish: dish,
    optionIds: optionIds,
    quantity: quantity,
    note: note,
  );

  Json toOrderJson() => {
    'dish_id': dish.id,
    'quantity': quantity,
    'option_ids': optionIds.toList(),
    'note': note,
  };
}

/// What the diner will be asked to pay.
///
/// Must agree with `app_private.place_order`, which recomputes everything from
/// database prices; the two are covered by matching tests.
class CartTotals {
  const CartTotals({
    required this.subtotal,
    required this.discount,
    required this.tax,
    required this.tip,
    required this.total,
  });

  factory CartTotals.of(
    Iterable<CartLine> lines,
    Restaurant restaurant, {
    int redeemPoints = 0,
    int tip = 0,
  }) {
    final subtotal = lines.fold(0, (sum, line) => sum + line.totalMinor);
    final discount = min(redeemPoints, subtotal);
    final taxable = subtotal - discount;
    final rate = restaurant.taxRateBp;
    final base = restaurant.pricesIncludeTax ? 10000 + rate : 10000;
    // Rounds half up in integers, as Postgres does for numeric values.
    final tax = (taxable * rate * 2 + base) ~/ (base * 2);
    return CartTotals(
      subtotal: subtotal,
      discount: discount,
      tax: tax,
      tip: tip,
      total: taxable + tip + (restaurant.pricesIncludeTax ? 0 : tax),
    );
  }

  final int subtotal;
  final int discount;
  final int tax;
  final int tip;
  final int total;
}
