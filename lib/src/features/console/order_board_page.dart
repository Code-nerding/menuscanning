import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../domain/enums.dart';
import '../../domain/order.dart';
import '../../domain/organization.dart';
import '../../domain/repositories.dart';
import '../../domain/restaurant.dart';
import '../../state/workspace.dart';
import '../../widgets/async_view.dart';
import '../../widgets/ticket.dart';

enum _Filter {
  open('Open'),
  unpaid('To pay'),
  done('Done');

  const _Filter(this.label);
  final String label;

  bool includes(Order order) => switch (this) {
    open => order.status.isOpen,
    unpaid => order.status == OrderStatus.served && order.isPayable,
    done => !order.status.isOpen && !order.isPayable,
  };
}

/// The kitchen's live wall of tickets.
class OrderBoardPage extends StatefulWidget {
  const OrderBoardPage({
    super.key,
    required this.organization,
    required this.restaurant,
  });

  final Organization organization;
  final Restaurant restaurant;

  @override
  State<OrderBoardPage> createState() => _OrderBoardPageState();
}

class _OrderBoardPageState extends State<OrderBoardPage> {
  var _filter = _Filter.open;

  @override
  Widget build(BuildContext context) => LiveView<List<Order>>(
    watch: () =>
        context.read<ConsoleRepository>().watchOrders(widget.restaurant.id),
    builder: (context, orders) {
      final shown = orders.where(_filter.includes).toList();
      // Work the queue oldest first; look back newest first.
      final sorted = _filter == _Filter.done ? shown : shown.reversed.toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 8,
              children: [
                for (final filter in _Filter.values)
                  ChoiceChip(
                    label: Text(
                      '${filter.label} '
                      '(${orders.where(filter.includes).length})',
                    ),
                    selected: _filter == filter,
                    onSelected: (_) => setState(() => _filter = filter),
                  ),
              ],
            ),
          ),
          Expanded(
            child: sorted.isEmpty
                ? EmptyView(
                    message: switch (_filter) {
                      _Filter.open =>
                        'No open orders. New ones appear here by themselves.',
                      _Filter.unpaid => 'Every served order is paid.',
                      _Filter.done => 'Finished orders from the last day.',
                    },
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                    child: Wrap(
                      spacing: 16,
                      runSpacing: 16,
                      children: [
                        for (final order in sorted)
                          SizedBox(
                            key: ValueKey(order.id),
                            width: 320,
                            child: _OrderTicket(
                              order: order,
                              canRefund: widget.organization.canManage,
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      );
    },
  );
}

class _OrderTicket extends StatelessWidget {
  const _OrderTicket({required this.order, required this.canRefund});

  final Order order;
  final bool canRefund;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final console = context.read<ConsoleRepository>();
    final minutes = DateTime.now().difference(order.createdAt).inMinutes;
    final isPaid = order.paymentStatus == PaymentStatus.completed;

    Future<void> advance(OrderStatus status) =>
        attempt(context, () => console.setOrderStatus(order.id, status));

    Future<void> stop(OrderStatus status) async {
      final verb = status == OrderStatus.refunded ? 'Refund' : 'Cancel';
      final money = context.money(order.totalMinor, order.currency);
      final isSure = await confirm(
        context,
        question: isPaid
            ? '$verb order ${order.number}? Give $money back to the diner; '
                  'the app only records it.'
            : '$verb order ${order.number}?',
        action: '$verb order',
        dismiss: 'Keep order',
      );
      if (isSure && context.mounted) await advance(status);
    }

    return Ticket(
      highlighted: order.status == OrderStatus.pending,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Table ${order.tableLabel}',
                  style: text.headlineMedium,
                ),
              ),
              PopupMenuButton<VoidCallback>(
                tooltip: 'More for order ${order.number}',
                onSelected: (action) => action(),
                itemBuilder: (context) => [
                  if (order.isPayable)
                    for (final method in PaymentMethod.values)
                      PopupMenuItem(
                        value: () => attempt(
                          context,
                          () => console.recordPayment(order.id, method),
                          success: 'Payment recorded',
                        ),
                        child: Text(
                          'Paid: ${context.l10n.paymentMethod(method)}',
                        ),
                      ),
                  // Undoing a paid order gives money back: managers only.
                  if (order.status.canBecome(OrderStatus.cancelled) &&
                      (!isPaid || canRefund))
                    PopupMenuItem(
                      value: () => stop(OrderStatus.cancelled),
                      child: const Text('Cancel order'),
                    ),
                  if (order.status.canBecome(OrderStatus.refunded) && canRefund)
                    PopupMenuItem(
                      value: () => stop(OrderStatus.refunded),
                      child: const Text('Refund order'),
                    ),
                ],
              ),
            ],
          ),
          Text(
            'Order ${order.number}, '
            '${minutes < 60 ? '$minutes min' : '${minutes ~/ 60} h'} ago',
          ),
          Text(
            _statusLabels[order.status]!,
            style: text.titleMedium!.copyWith(
              color: order.status == OrderStatus.cancelled
                  ? Palette.danger
                  : null,
            ),
          ),
          const SizedBox(height: 12),
          OrderItemsList(items: order.items),
          if (order.note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('“${order.note}”', style: text.titleSmall),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(),
          ),
          AmountRow(switch (order.paymentStatus) {
            PaymentStatus.completed => 'Paid',
            PaymentStatus.refunded => 'Refunded',
            PaymentStatus.pending =>
              'To pay, ${context.l10n.paymentMethod(order.paymentMethod).toLowerCase()}',
          }, context.money(order.totalMinor, order.currency)),
          if (order.status.next case final next?) ...[
            const SizedBox(height: 12),
            ActionButton(
              key: ValueKey(next),
              label: _actionLabels[next]!,
              onPressed: () => advance(next),
            ),
          ] else if (order.isPayable) ...[
            const SizedBox(height: 12),
            ActionButton(
              label:
                  'Paid by ${context.l10n.paymentMethod(order.paymentMethod).toLowerCase()}',
              onPressed: () => attempt(
                context,
                () => console.recordPayment(order.id, order.paymentMethod),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static const _statusLabels = {
    OrderStatus.pending: 'New',
    OrderStatus.confirmed: 'Accepted',
    OrderStatus.preparing: 'Preparing',
    OrderStatus.ready: 'Ready to serve',
    OrderStatus.served: 'Served',
    OrderStatus.cancelled: 'Cancelled',
    OrderStatus.refunded: 'Refunded',
  };

  static const _actionLabels = {
    OrderStatus.confirmed: 'Accept',
    OrderStatus.preparing: 'Start preparing',
    OrderStatus.ready: 'Mark ready',
    OrderStatus.served: 'Mark served',
  };
}
