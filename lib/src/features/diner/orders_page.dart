import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../domain/order.dart';
import '../../domain/repositories.dart';
import '../../state/session.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';

class OrdersPage extends StatelessWidget {
  const OrdersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final user = context.watch<Session>().user;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.orders)),
      body: AsyncView<List<Order>>(
        key: ValueKey(user?.id),
        load: () async => user == null
            ? const []
            : await context.read<DinerRepository>().myOrders(),
        builder: (context, orders, reload) => orders.isEmpty
            ? EmptyView(
                message: l10n.noOrders,
                action: FilledButton(
                  onPressed: () => context.push('/scan'),
                  child: Text(l10n.scanAction),
                ),
              )
            : RefreshIndicator(
                onRefresh: reload,
                child: PageBody(
                  children: [
                    for (final order in orders)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          order.restaurantName,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        subtitle: Text(
                          '${l10n.orderStatus(order.status)}\n'
                          '${DateFormat.yMMMd().add_Hm().format(order.createdAt)}',
                        ),
                        trailing: Text(
                          context.money(order.totalMinor, order.currency),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        onTap: () async {
                          await context.push<void>('/orders/${order.id}');
                          await reload();
                        },
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}
