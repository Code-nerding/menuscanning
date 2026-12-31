import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../domain/enums.dart';
import '../../domain/order.dart';
import '../../domain/repositories.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import '../../widgets/ticket.dart';

/// Follows one order live, then invites reviews once it is served.
class OrderPage extends StatelessWidget {
  const OrderPage({super.key, required this.orderId});

  final String orderId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final diner = context.read<DinerRepository>();
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.yourOrder),
        // Opened from a link or after a reload there is nothing to go back to.
        leading: context.canPop()
            ? null
            : IconButton(
                tooltip: l10n.home,
                icon: const Icon(Icons.close_rounded),
                onPressed: () => context.go('/'),
              ),
      ),
      body: LiveView<Order>(
        key: ValueKey(orderId),
        watch: () => diner.watchOrder(orderId),
        builder: (context, order) => PageBody(
          children: [
            Text(
              l10n.orderNumber(order.number),
              style: Theme.of(context).textTheme.displaySmall,
            ),
            Text(
              '${order.restaurantName}, ${l10n.tableLabel(order.tableLabel)}',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 24),
            OrderProgress(status: order.status),
            const SizedBox(height: 24),
            Ticket(
              child: Column(
                children: [
                  OrderItemsList(items: order.items),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Divider(),
                  ),
                  OrderTotals.ofOrder(order),
                  if (order.paymentStatus != PaymentStatus.refunded &&
                      order.status != OrderStatus.cancelled)
                    AmountRow(
                      l10n.paymentMethod(order.paymentMethod),
                      order.paymentStatus == PaymentStatus.completed
                          ? l10n.paid
                          : l10n.notPaid,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (order.status == OrderStatus.pending)
              ActionButton(
                label: l10n.cancelOrder,
                outlined: true,
                onPressed: () async {
                  final isSure = await confirm(
                    context,
                    question: l10n.cancelOrderQuestion,
                    action: l10n.cancelOrder,
                    dismiss: l10n.keepOrder,
                  );
                  if (isSure && context.mounted) {
                    await attempt(context, () => diner.cancelOrder(orderId));
                  }
                },
              ),
            if (order.status == OrderStatus.served)
              for (final MapEntry(key: dishId, value: name) in {
                for (final item in order.items) ?item.dishId: item.name,
              }.entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.rateDish(name)),
                  trailing: const Icon(Icons.star_outline_rounded),
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => _ReviewDialog(
                      orderId: orderId,
                      dishId: dishId,
                      dishName: name,
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

/// The steps from sending to serving; a genuine sequence, so shown as one.
class OrderProgress extends StatelessWidget {
  const OrderProgress({super.key, required this.status});

  static const _steps = [
    OrderStatus.pending,
    OrderStatus.confirmed,
    OrderStatus.preparing,
    OrderStatus.ready,
    OrderStatus.served,
  ];

  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final current = _steps.indexOf(status);
    if (current < 0) {
      return Text(l10n.orderStatus(status), style: text.headlineSmall);
    }
    return Semantics(
      liveRegion: true,
      label: l10n.orderStatus(status),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          for (final (index, step) in _steps.indexed)
            Row(
              spacing: 12,
              children: [
                AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 300),
                  width: index == current ? 40 : 20,
                  height: 8,
                  color: index < current
                      ? Palette.leaf
                      : index == current
                      ? Palette.orange
                      : Palette.line,
                ),
                Expanded(
                  child: Text(
                    l10n.orderStatus(step),
                    style: index == current
                        ? text.headlineSmall
                        : text.bodyLarge!.copyWith(
                            color: index < current ? null : Palette.muted,
                          ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _ReviewDialog extends StatefulWidget {
  const _ReviewDialog({
    required this.orderId,
    required this.dishId,
    required this.dishName,
  });

  final String orderId;
  final String dishId;
  final String dishName;

  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  final _comment = TextEditingController();
  var _rating = 0;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final sent = await attempt(
      context,
      () => context.read<DinerRepository>().submitReview(
        orderId: widget.orderId,
        dishId: widget.dishId,
        rating: _rating,
        comment: _comment.text.trim(),
      ),
      success: context.l10n.reviewSent,
    );
    if (sent && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.rateDish(widget.dishName)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: [
          FittedBox(
            child: Stars(
              rating: _rating,
              onChanged: (value) => setState(() => _rating = value),
            ),
          ),
          TextField(
            controller: _comment,
            maxLength: 1000,
            maxLines: 3,
            decoration: InputDecoration(labelText: l10n.comment),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        ActionButton(
          label: l10n.sendReview,
          onPressed: _rating == 0 ? null : _send,
        ),
      ],
    );
  }
}
