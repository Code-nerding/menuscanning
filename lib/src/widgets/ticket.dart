import 'package:flutter/material.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../domain/order.dart';

/// A kitchen ticket: paper with a torn lower edge. Everything that is an order
/// looks like this, on the diner's phone and on the kitchen's screen.
class Ticket extends StatelessWidget {
  const Ticket({super.key, required this.child, this.highlighted = false});

  final Widget child;

  /// Marks tickets that need someone's attention.
  final bool highlighted;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _TicketPainter(
      fill: highlighted ? const Color(0xFFFFF0E3) : Palette.mist,
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16 + _TicketPainter.tooth),
      child: child,
    ),
  );
}

class _TicketPainter extends CustomPainter {
  const _TicketPainter({required this.fill});

  static const tooth = 7.0;

  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    final count = (size.width / (tooth * 2)).round().clamp(1, 1000);
    final step = size.width / count;
    final path = Path()
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height - tooth);
    for (var i = count; i > 0; i--) {
      path
        ..lineTo((i - 0.5) * step, size.height)
        ..lineTo((i - 1) * step, size.height - tooth);
    }
    canvas.drawPath(path..close(), Paint()..color = fill);
  }

  @override
  bool shouldRepaint(_TicketPainter old) => old.fill != fill;
}

/// A label on the left and an amount on the right.
class AmountRow extends StatelessWidget {
  const AmountRow(this.label, this.amount, {super.key, this.isTotal = false});

  final String label;
  final String amount;
  final bool isTotal;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final style = isTotal ? text.titleLarge : text.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(amount, style: style),
        ],
      ),
    );
  }
}

class OrderItemsList extends StatelessWidget {
  const OrderItemsList({super.key, required this.items});

  final List<OrderItem> items;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        for (final item in items)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 32,
                child: Text('${item.quantity}×', style: text.titleMedium),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.name, style: text.titleMedium),
                    if (item.options.isNotEmpty) Text(item.options.join(', ')),
                    if (item.note.isNotEmpty)
                      Text(
                        '“${item.note}”',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                  ],
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class OrderTotals extends StatelessWidget {
  const OrderTotals({
    super.key,
    required this.currency,
    required this.subtotal,
    required this.discount,
    required this.tax,
    required this.tip,
    required this.total,
  });

  OrderTotals.ofOrder(Order order, {super.key})
    : currency = order.currency,
      subtotal = order.subtotalMinor,
      discount = order.discountMinor,
      tax = order.taxMinor,
      tip = order.tipMinor,
      total = order.totalMinor;

  final String currency;
  final int subtotal;
  final int discount;
  final int tax;
  final int tip;
  final int total;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    String money(int minor) => context.money(minor, currency);
    final taxIsIncluded = total == subtotal - discount + tip;
    return Column(
      children: [
        AmountRow(l10n.subtotal, money(subtotal)),
        if (discount > 0) AmountRow(l10n.pointsDiscount, money(-discount)),
        if (tax > 0 && !taxIsIncluded) AmountRow(l10n.tax, money(tax)),
        if (tip > 0) AmountRow(l10n.tip, money(tip)),
        const SizedBox(height: 4),
        AmountRow(l10n.total, money(total), isTotal: true),
        if (tax > 0 && taxIsIncluded) AmountRow(l10n.taxIncluded, money(tax)),
      ],
    );
  }
}
