import 'enums.dart';
import 'restaurant.dart';

class OrderItem {
  const OrderItem({
    required this.dishId,
    required this.name,
    required this.options,
    required this.unitPriceMinor,
    required this.quantity,
    this.note = '',
  });

  factory OrderItem.fromJson(Json json) => OrderItem(
    dishId: json['dish_id'] as String?,
    name: json['name'] as String,
    options: [
      for (final option in json['options'] as List)
        (option as Json)['name'] as String,
    ],
    unitPriceMinor: json['unit_price_minor'] as int,
    quantity: json['quantity'] as int,
    note: json['note'] as String,
  );

  /// Null once the dish has been deleted from the menu.
  final String? dishId;
  final String name;
  final List<String> options;
  final int unitPriceMinor;
  final int quantity;
  final String note;
}

class Order {
  const Order({
    required this.id,
    required this.restaurantId,
    required this.restaurantName,
    required this.number,
    required this.tableLabel,
    required this.status,
    required this.paymentStatus,
    required this.paymentMethod,
    required this.currency,
    required this.subtotalMinor,
    required this.discountMinor,
    required this.taxMinor,
    required this.tipMinor,
    required this.totalMinor,
    required this.note,
    required this.createdAt,
    required this.items,
  });

  factory Order.fromJson(Json json) => Order(
    id: json['id'] as String,
    restaurantId: json['restaurant_id'] as String,
    restaurantName: (json['restaurants'] as Json?)?['name'] as String? ?? '',
    number: json['number'] as int,
    tableLabel: json['table_label'] as String,
    status: enumByWire(OrderStatus.values, json['status'] as String),
    paymentStatus: enumByWire(
      PaymentStatus.values,
      json['payment_status'] as String,
    ),
    paymentMethod: enumByWire(
      PaymentMethod.values,
      json['payment_method'] as String,
    ),
    currency: json['currency'] as String,
    subtotalMinor: json['subtotal_minor'] as int,
    discountMinor: json['discount_minor'] as int,
    taxMinor: json['tax_minor'] as int,
    tipMinor: json['tip_minor'] as int,
    totalMinor: json['total_minor'] as int,
    note: json['note'] as String,
    createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
    items: [
      for (final item in json['order_items'] as List)
        OrderItem.fromJson(item as Json),
    ],
  );

  final String id;
  final String restaurantId;
  final String restaurantName;
  final int number;
  final String tableLabel;
  final OrderStatus status;
  final PaymentStatus paymentStatus;
  final PaymentMethod paymentMethod;
  final String currency;
  final int subtotalMinor;
  final int discountMinor;
  final int taxMinor;
  final int tipMinor;
  final int totalMinor;
  final String note;
  final DateTime createdAt;
  final List<OrderItem> items;

  bool get isPayable =>
      paymentStatus == PaymentStatus.pending &&
      status != OrderStatus.cancelled &&
      status != OrderStatus.refunded;

  Order copyWith({
    OrderStatus? status,
    PaymentStatus? paymentStatus,
    PaymentMethod? paymentMethod,
  }) => Order(
    id: id,
    restaurantId: restaurantId,
    restaurantName: restaurantName,
    number: number,
    tableLabel: tableLabel,
    status: status ?? this.status,
    paymentStatus: paymentStatus ?? this.paymentStatus,
    paymentMethod: paymentMethod ?? this.paymentMethod,
    currency: currency,
    subtotalMinor: subtotalMinor,
    discountMinor: discountMinor,
    taxMinor: taxMinor,
    tipMinor: tipMinor,
    totalMinor: totalMinor,
    note: note,
    createdAt: createdAt,
    items: items,
  );
}
