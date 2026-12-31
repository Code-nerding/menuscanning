import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../domain/cart.dart';
import '../domain/enums.dart';
import '../domain/repositories.dart';
import '../domain/restaurant.dart';

/// The order being put together at one table.
class Cart extends ChangeNotifier {
  Cart(this._diner, this._auth);

  final DinerRepository _diner;
  final AuthRepository _auth;

  TableSession? _table;
  Restaurant? _restaurant;
  var _lines = <CartLine>[];
  var _clientRef = const Uuid().v4();

  TableSession? get table => _table;
  Restaurant? get restaurant => _restaurant;
  List<CartLine> get lines => List.unmodifiable(_lines);
  int get count => _lines.fold(0, (sum, line) => sum + line.quantity);
  int get subtotalMinor => _lines.fold(0, (sum, line) => sum + line.totalMinor);

  /// Sits the diner at a table. Moving to another restaurant empties the cart;
  /// changing tables within one keeps it.
  void sitAt(TableSession table) {
    if (_table?.restaurantId != table.restaurantId) _reset();
    _table = table;
    notifyListeners();
  }

  void add(CartLine line, Restaurant restaurant) {
    _restaurant = restaurant;
    final index = _lines.indexWhere((existing) => existing.matches(line));
    if (index < 0) {
      _lines = [..._lines, line];
    } else {
      final quantity = _lines[index].quantity + line.quantity;
      _lines[index] = line.withQuantity(quantity.clamp(1, 50));
    }
    _changed();
  }

  void setQuantity(CartLine line, int quantity) {
    final index = _lines.indexOf(line);
    if (index < 0) return;
    if (quantity <= 0) {
      _lines.removeAt(index);
    } else {
      _lines[index] = line.withQuantity(quantity.clamp(1, 50));
    }
    _changed();
  }

  /// Sends the order and returns its id. After a failure the same attempt can
  /// be repeated safely: the reference only changes when the cart does.
  Future<String> submit({
    required PaymentMethod paymentMethod,
    required int tipMinor,
    required int redeemPoints,
    required String note,
  }) async {
    await _auth.ensureSession();
    final orderId = await _diner.placeOrder(
      tableToken: _table!.token,
      lines: _lines,
      paymentMethod: paymentMethod,
      tipMinor: tipMinor,
      redeemPoints: redeemPoints,
      note: note,
      clientRef: _clientRef,
    );
    _reset();
    notifyListeners();
    return orderId;
  }

  void _reset() {
    _lines = [];
    _clientRef = const Uuid().v4();
  }

  void _changed() {
    _clientRef = const Uuid().v4();
    notifyListeners();
  }
}
