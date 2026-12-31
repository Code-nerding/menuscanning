import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../domain/cart.dart';
import '../../domain/enums.dart';
import '../../domain/repositories.dart';
import '../../domain/restaurant.dart';
import '../../state/cart.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import '../../widgets/ticket.dart';
import 'dish_sheet.dart';

class CartPage extends StatelessWidget {
  const CartPage({super.key});

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<Cart>();
    final restaurant = cart.restaurant;
    if (cart.count == 0 || restaurant == null) {
      return Scaffold(
        appBar: AppBar(title: Text(context.l10n.yourOrder)),
        body: EmptyView(message: context.l10n.emptyCart),
      );
    }
    return Theme(
      data: buildTheme(brand: colorFromHex(restaurant.brandColor)),
      child: _CartView(cart: cart, restaurant: restaurant),
    );
  }
}

class _CartView extends StatefulWidget {
  const _CartView({required this.cart, required this.restaurant});

  final Cart cart;
  final Restaurant restaurant;

  @override
  State<_CartView> createState() => _CartViewState();
}

class _CartViewState extends State<_CartView> {
  static const _tipPercents = [0, 5, 10, 15];

  final _note = TextEditingController();
  var _tipPercent = 0;
  var _usePoints = false;
  var _paymentMethod = PaymentMethod.cash;
  var _points = 0;

  @override
  void initState() {
    super.initState();
    _loadPoints();
  }

  Future<void> _loadPoints() async {
    try {
      final points = await context.read<DinerRepository>().pointsAt(
        widget.restaurant.id,
      );
      if (mounted) setState(() => _points = points);
    } catch (_) {
      // Without a balance the option to redeem simply is not offered.
    }
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit(CartTotals totals) async {
    final router = GoRouter.of(context);
    String? orderId;
    await attempt(context, () async {
      orderId = await widget.cart.submit(
        paymentMethod: _paymentMethod,
        tipMinor: totals.tip,
        redeemPoints: totals.discount,
        note: _note.text.trim(),
      );
    });
    // The router is held directly: emptying the cart replaces this widget.
    if (orderId != null) router.pushReplacement('/orders/$orderId');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final cart = widget.cart;
    final restaurant = widget.restaurant;
    String money(int minor) => context.money(minor, restaurant.currency);
    final totals = CartTotals.of(
      cart.lines,
      restaurant,
      redeemPoints: _usePoints ? _points : 0,
      tip: (cart.subtotalMinor * _tipPercent / 100).round(),
    );
    final usablePoints = _points.clamp(0, cart.subtotalMinor);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.yourOrder),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Text(l10n.tableLabel(cart.table?.tableLabel ?? '')),
          ),
        ],
      ),
      body: PageBody(
        children: [
          for (final line in cart.lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          line.dish.nameIn(context.language),
                          style: text.titleMedium,
                        ),
                        if (line.options.isNotEmpty)
                          Text(line.options.map((o) => o.name).join(', ')),
                        if (line.note.isNotEmpty) Text('“${line.note}”'),
                        Text(money(line.totalMinor)),
                      ],
                    ),
                  ),
                  QuantityStepper(
                    quantity: line.quantity,
                    onChanged: (value) => cart.setQuantity(line, value),
                  ),
                ],
              ),
            ),
          SectionTitle(l10n.tip),
          Wrap(
            spacing: 8,
            children: [
              for (final percent in _tipPercents)
                ChoiceChip(
                  label: Text(percent == 0 ? l10n.noTip : '$percent%'),
                  selected: _tipPercent == percent,
                  onSelected: (_) => setState(() => _tipPercent = percent),
                ),
            ],
          ),
          if (usablePoints > 0)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.usePoints(usablePoints)),
              subtitle: Text(l10n.usePointsHint(money(usablePoints))),
              value: _usePoints,
              onChanged: (value) => setState(() => _usePoints = value),
            ),
          SectionTitle(l10n.payWith),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final method in PaymentMethod.values)
                ChoiceChip(
                  label: Text(l10n.paymentMethod(method)),
                  selected: _paymentMethod == method,
                  onSelected: (_) => setState(() => _paymentMethod = method),
                ),
            ],
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _note,
            maxLength: 500,
            decoration: InputDecoration(labelText: l10n.noteForKitchen),
          ),
          const SizedBox(height: 16),
          Ticket(
            child: OrderTotals(
              currency: restaurant.currency,
              subtotal: totals.subtotal,
              discount: totals.discount,
              tax: totals.tax,
              tip: totals.tip,
              total: totals.total,
            ),
          ),
          const SizedBox(height: 16),
          ActionButton(
            label: l10n.placeOrder,
            onPressed: () => _submit(totals),
          ),
        ],
      ),
    );
  }
}
